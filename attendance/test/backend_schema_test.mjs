// Runs the actual migration against an isolated PostgreSQL WASM database.
import assert from 'node:assert/strict';
import { copyFile, mkdtemp, readFile, readdir, rmdir, unlink, writeFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const require = createRequire(import.meta.url);
const { PGlite } = require(process.env.PGLITE_MODULE || '@electric-sql/pglite');
const db = new PGlite();
await db.exec(`
  create role anon; create role authenticated; create role service_role bypassrls;
  create schema auth; create schema storage;
  grant usage on schema public,auth,storage to anon,authenticated,service_role;
  create table auth.users(id uuid primary key, email text, email_confirmed_at timestamptz default now());
  create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true),'')::uuid $$;
  create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
  create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text,name text,metadata jsonb,created_at timestamptz default now());
  create function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name,'/') $$;
  alter table storage.objects enable row level security;
  grant select,insert,delete on storage.objects to authenticated;
  grant all on storage.objects to service_role;
  create schema realtime;
  grant usage on schema realtime to authenticated,anon;
  create table realtime.messages(topic text, extension text, event text, payload jsonb, private boolean);
  alter table realtime.messages enable row level security;
  grant select,insert on realtime.messages to authenticated,anon;
  create function realtime.topic() returns text language sql stable as $$ select current_setting('realtime.topic', true) $$;
  create function realtime.send(payload jsonb,event text,topic text,private boolean) returns void
    language sql as $$ insert into realtime.messages values ($3,'broadcast',$2,$1,$4) $$;
  revoke execute on function realtime.send(jsonb,text,text,boolean) from public;
`);
const migrations = (await readdir(new URL('../supabase/migrations/', import.meta.url))).filter((name) => name.endsWith('.sql')).sort();
const officeMigration = migrations.find((name) => name.endsWith('_multi_office.sql'));
for (const file of migrations.filter((name) => name < officeMigration)) {
  await db.exec(await readFile(new URL(`../supabase/migrations/${file}`, import.meta.url), 'utf8'));
}
const buckets = (await db.query('select id, public, file_size_limit, allowed_mime_types from storage.buckets order by id')).rows;
assert.deepEqual(buckets, [
  { id: 'attendance-evidence', public: false, file_size_limit: 2097152, allowed_mime_types: ['image/jpeg', 'image/png'] },
  { id: 'profile-media', public: false, file_size_limit: 2097152, allowed_mime_types: ['image/jpeg', 'image/png', 'image/gif', 'image/webp', 'image/bmp'] },
]);
const company = '10000000-0000-4000-8000-000000000001';
const otherCompany = '10000000-0000-4000-8000-000000000002';
const admin = '20000000-0000-4000-8000-000000000001';
const employee = '20000000-0000-4000-8000-000000000002';
const other = '20000000-0000-4000-8000-000000000003';
const request = '30000000-0000-4000-8000-000000000001';
const installation = '40000000-0000-4000-8000-000000000001';
await db.exec(`
  insert into public.organizations(id,name,window_mode) values ('${company}','Company A','always'),('${otherCompany}','Company B','always');
  insert into auth.users(id,email) values ('${admin}','admin@example.invalid'),('${employee}','employee@example.invalid'),('${other}','other@example.invalid');
  insert into public.memberships(user_id,organization_id,employee_code,role) values ('${admin}','${company}','ADMIN','admin'),('${employee}','${company}','EMP001','employee'),('${other}','${otherCompany}','EMP001','admin');
  insert into public.profiles(user_id,name) values ('${admin}','Admin'),('${employee}','Employee'),('${other}','Other');
  insert into storage.objects(bucket_id,name) values ('attendance-evidence','${company}/${employee}/${request}');
`);
// Seed real legacy evidence and a lease before the expansion, not an empty database.
const before = (await db.query(`select public.finalize_check_in('${employee}','${request}',now(),'Test device','${company}/${employee}/${request}',24.8,67.0,20,'${installation}','android') as value`)).rows[0].value;
await db.exec(`select public.claim_submission('${admin}','${request}')`);
for (const file of migrations.filter((name) => name >= officeMigration)) {
  await db.exec(await readFile(new URL(`../supabase/migrations/${file}`, import.meta.url), 'utf8'));
}
assert.deepEqual(
  (await db.query('select id, public, file_size_limit, allowed_mime_types from storage.buckets order by id')).rows,
  [
    { id: 'attendance-evidence', public: false, file_size_limit: 2097152, allowed_mime_types: ['image/jpeg', 'image/png'] },
    { id: 'office-logos', public: false, file_size_limit: 2097152, allowed_mime_types: ['image/jpeg', 'image/png'] },
    { id: 'profile-media', public: false, file_size_limit: 10485760, allowed_mime_types: ['image/jpeg', 'image/png', 'image/gif', 'image/webp', 'image/bmp'] },
  ],
  'only profile media gains the 10 MB GIF-banner ceiling; privacy, formats and other buckets are preserved',
);
assert.equal((await db.query('select id from public.check_ins')).rows[0].id, before.id);
assert.equal((await db.query('select count(*)::int as n from public.memberships')).rows[0].n, 3);
assert.equal((await db.query(`select created_by from public.organizations where id='${company}'`)).rows[0].created_by, null, 'migration must not invent owner privileges');
assert.equal(
  (await db.query("select count(*)::int as count from public.organization_subscriptions where plan_code = 'grandfathered' and status = 'active' and current_period_end is null")).rows[0].count,
  2,
  'both pre-migration offices receive non-expiring legacy subscriptions without changing ownership',
);
assert.equal((await db.query(`select organization_id from public.submission_attempts where user_id='${admin}'`)).rows[0].organization_id, company);
assert.equal((await db.query("select count(*)::int as n from storage.buckets where id='office-logos' and not public")).rows[0].n, 1);
/** Switches the isolated database's SQL role and simulated authenticated user. */
async function role(name, user) {
  await db.exec('reset role');
  await db.query(`select set_config('request.jwt.claim.sub',$1,false)`, [user || '']);
  await db.exec(`set role ${name}`);
}
/** Reads the scalar assertion value from a test query. */
async function value(sql) { return (await db.query(sql)).rows[0].value; }
async function denied(sql) { await assert.rejects(db.exec(sql)); }
const activity = (office) => `select * from public.office_check_in_activity('${office}')`;
const audit = (office) => `select * from public.office_admin_log('${office}') as event`;
await role('anon');
await denied(audit(company));
await role('authenticated', employee);
await denied(audit(company));
const media = (name, metadata) => `insert into storage.objects(bucket_id,name,metadata) values ('profile-media','${employee}/${name}','${JSON.stringify(metadata)}'::jsonb)`;
// Authorization probes roll back; their request length can include multipart overhead.
await db.exec(`begin; ${media('avatar-probe.png', { contentLength: 5243392, mimetype: 'image/png' })}; rollback;`);
await db.exec(`begin; ${media('banner-probe.gif', { contentLength: 10486272, mimetype: 'image/gif' })}; rollback;`);
await db.exec(media('avatar-limit.png', { size: 5242880, mimetype: 'image/png' }));
await db.exec(media('banner-limit.gif', { size: 10485760, mimetype: 'image/gif' }));
await denied(media('avatar-large.gif', { size: 5242881, mimetype: 'image/gif' }));
await denied(media('banner-large.png', { size: 5242881, mimetype: 'image/png' }));
await denied(media('banner-wrong-type.gif', { size: 5242881, mimetype: 'image/jpeg' }));
await denied(media('banner-too-large.gif', { size: 10485761, mimetype: 'image/gif' }));
await denied(media('avatar-conflicting.png', { size: 1, contentLength: 5242881, mimetype: 'image/png' }));
await denied(media('avatar-invalid.png', { size: -1, mimetype: 'image/png' }));
await denied(media('avatar-invalid.png', { size: 'invalid', mimetype: 'image/png' }));
await role('service_role');
// Storage completion writes bypass RLS; the measured-metadata guard must not.
await db.exec(`insert into storage.objects(bucket_id,name) values ('profile-media','${employee}/avatar-probe.png')`);
await denied(`update storage.objects set metadata='{"size":5242881,"mimetype":"image/png"}' where name='${employee}/avatar-probe.png'`);
await denied(`update storage.objects set name='${employee}/avatar-renamed.gif' where name='${employee}/banner-limit.gif'`);
await db.exec(`delete from storage.objects where bucket_id='profile-media' and name in ('${employee}/avatar-probe.png','${employee}/avatar-limit.png','${employee}/banner-limit.gif')`);
await role('anon');
await denied('select * from public.check_ins');
await denied('select public.current_employee()');
await denied(activity(company));

await role('service_role');
assert.equal(await value(`select public.claim_submission('${employee}','${request}') as value`), true);
assert.equal(await value(`select public.claim_submission('${employee}','${request}') as value`), false);
const finalize = `select public.finalize_check_in('${employee}','${request}',now(),'Test device','${company}/${employee}/${request}',24.8,67.0,20,'${installation}','android') as value`;
const record = await value(finalize);
assert.equal((await value(finalize)).id, record.id, 'same request is idempotent');
assert.equal(await value('select count(*)::int as value from public.check_ins'), 1);

const liveTopic = `office-check-ins:${company}:${admin}`;
await role('postgres');
await db.exec('begin');
const pendingPush = 'select * from attendance_internal.pending_admin_push';
await db.exec(`insert into attendance_internal.admin_push_devices(organization_id,user_id,provider,token)
  values ('${company}','${admin}','fcm','test-admin'), ('${company}','${employee}','fcm','test-employee')`);
const liveRecord = await value(`insert into public.check_ins(organization_id,user_id,employee_code,request_id,captured_at,company_day,device_model)
  values ('${company}','${employee}','EMP001',gen_random_uuid(),now(),current_date,'Sample') returning id as value`);
assert.deepEqual((await db.query(pendingPush)).rows.map(r => [r.token, r.check_in_id]), [['test-admin', liveRecord]]);
await db.exec('savepoint push_checks');
await db.exec(`insert into public.check_ins(organization_id,user_id,employee_code,request_id,captured_at,company_day,device_model)
  values ('${company}','${admin}','ADMIN',gen_random_uuid(),now(),current_date,'Sample')`);
assert.equal((await db.query(pendingPush)).rows.length, 1, 'no push for own check-in');
await db.exec("update attendance_internal.admin_push_outbox set expires_at = now() - interval '1 second'");
assert.equal((await db.query(pendingPush)).rows.length, 0, 'expired alerts cannot be sent');
await db.exec('rollback to push_checks');
await db.exec("delete from attendance_internal.admin_push_devices where token='test-admin'");
assert.equal((await db.query('select * from attendance_internal.admin_push_outbox')).rows.length, 0);
await db.exec('rollback to push_checks');
await role('authenticated', admin);
await denied(pendingPush);
await db.exec('rollback to push_checks');
await role('postgres');
assert.deepEqual((await db.query('select topic,event,payload,private from realtime.messages')).rows, [
  { topic: liveTopic, event: 'check_in_saved', payload: { check_in_id: liveRecord }, private: true },
], 'only the active office admin receives one private signal, with no evidence');
await db.query(`select set_config('realtime.topic',$1,false)`, [liveTopic]);
await role('authenticated', admin);
assert.equal(await value('select count(*)::int as value from realtime.messages'), 1);
await db.exec('savepoint denied_broadcast');
await denied(`insert into realtime.messages values ('${liveTopic}','broadcast','check_in_saved','{}',true)`);
await db.exec('rollback to denied_broadcast');
for (const viewer of [employee, other]) {
  await role('authenticated', viewer);
  assert.equal(await value('select count(*)::int as value from realtime.messages'), 0);
}
await role('anon');
assert.equal(await value('select count(*)::int as value from realtime.messages'), 0);

await role('postgres');
await db.exec(`update public.memberships set role='employee' where user_id='${admin}' and organization_id='${company}';
  insert into public.check_ins(organization_id,user_id,employee_code,request_id,captured_at,company_day,device_model)
  values ('${company}','${employee}','EMP001',gen_random_uuid(),now(),current_date,'Sample');`);
assert.equal(await value('select count(*)::int as value from realtime.messages'), 1, 'demoted admins receive no new events even on an old channel');
assert.equal((await db.query(pendingPush)).rows.length, 0, 'demotion blocks existing queued alerts');
await role('authenticated', admin);
assert.equal(await value('select count(*)::int as value from realtime.messages'), 0, 'demoted admins cannot subscribe again');
await db.exec('rollback');

await role('authenticated', employee);
assert.equal(await value('select count(*)::int as value from public.check_ins'), 1);
assert.equal(await value('select count(*)::int as value from public.attendance_evidence'), 0, 'employees cannot read GPS');
assert.equal(await value("select count(*)::int as value from storage.objects where bucket_id='attendance-evidence'"), 0, 'employees cannot read photo objects');
assert.equal(await value('select count(*)::int as value from public.profiles'), 1);
assert.equal((await value('select public.current_employee() as value')).id, 'EMP001');
assert.equal((await db.query('select * from public.company_employees()')).rows.length, 0);
await denied("update public.memberships set role='admin'");
await denied(`select public.set_employee_active('${employee}','ADMIN',false)`);
await denied("insert into public.check_ins(organization_id) values (gen_random_uuid())");
await denied("select public.save_attendance_policy('always',7,13)");
await denied(`select public.claim_submission('${employee}','${request}')`);
await db.exec("update public.profiles set name='Updated' where user_id=auth.uid()");
assert.equal((await value('select public.current_employee() as value')).name, 'Updated');
await denied(`update public.profiles set avatar_path='${admin}/avatar-stolen.jpg' where user_id=auth.uid()`);
await assert.rejects(db.exec(activity(company)), /office_admin_required/);

await role('authenticated', other);
assert.equal(await value('select count(*)::int as value from public.check_ins'), 0);
assert.equal(await value('select count(*)::int as value from public.attendance_evidence'), 0);
assert.equal(await value('select count(*)::int as value from public.organizations'), 1);

await role('authenticated', admin);
const initialActivity = (await db.query(activity(company))).rows;
assert.equal(initialActivity.length, 1, 'a retried submission appears once');
assert.equal(initialActivity[0].id, record.id);
assert.equal(initialActivity[0].employee_name, 'Updated');
assert.deepEqual(Object.keys(initialActivity[0]).sort(), [
  'employee_name', 'id', 'office_timezone', 'received_at',
], 'activity does not return device details or evidence');
await assert.rejects(db.exec(activity(otherCompany)), /office_admin_required/);

await role('postgres');
await db.exec(`begin;
  insert into public.check_ins(organization_id,user_id,employee_code,request_id,received_at,captured_at,company_day,device_model)
  select '${company}','${employee}','EMP001',gen_random_uuid(),now() + n * interval '1 minute',now(),current_date,'Sample'
  from generate_series(1,35) n;`);
const recentIds = (await db.query(`
  select id from public.check_ins where organization_id='${company}'
  order by received_at desc,id desc limit 30`)).rows.map((row) => row.id);
await role('authenticated', admin);
assert.deepEqual((await db.query(activity(company))).rows.map((row) => row.id),
  recentIds, 'activity is bounded and newest first');
await db.exec('rollback');

await role('authenticated', admin);
assert.equal(await value('select count(*)::int as value from public.check_ins'), 1);
assert.equal(await value('select count(*)::int as value from public.attendance_evidence'), 1);
await db.exec("select public.save_attendance_policy('period',7,13)");
await denied("select public.save_attendance_policy('period',13,7)");
await role('service_role');
await denied(`select public.set_employee_active('${admin}','ADMIN',false)`);
await db.exec(`select public.set_employee_active('${admin}','EMP001',false)`);
await role('authenticated', employee);
assert.equal(await value('select count(*)::int as value from public.check_ins'), 0, 'deactivation immediately restricts old JWTs');
assert.equal(await value('select public.current_employee() as value'), null);
await role('service_role');
await db.exec(`select public.set_employee_active('${admin}','EMP001',true)`);
await db.exec(`select public.set_employee_active('${admin}','EMP001',true)`);
await denied(audit(company));
await role('authenticated', admin);
await denied(audit(otherCompany));
await denied('select * from attendance_internal.office_admin_events');
await denied(`select public.set_employee_active('${admin}','${company}','EMP001',false)`);
const events = async () => (await db.query(audit(company))).rows.map(row => row.event);
const initialEvents = await events();
assert.deepEqual(initialEvents.map(e => [e.action, e.actor_code, e.target_code]), [
  ['access_restored', 'ADMIN', 'EMP001'],
  ['access_paused', 'ADMIN', 'EMP001'],
  ['window_changed', 'ADMIN', null],
]);
assert.deepEqual(Object.keys(initialEvents[0]).sort(),
  ['action', 'actor_code', 'occurred_at', 'office_timezone', 'target_code']);
await db.exec('begin');
for (let i = 0; i < 52; i++) {
  await db.exec(`select public.update_office_fields('${company}',p_name=>'Rename ${i}')`);
}
assert.equal((await events()).length, 50);
assert.equal((await events())[0].action, 'office_renamed');
await db.exec('rollback');
assert.deepEqual(await events(), initialEvents);
console.log('PASS: bounded, office-scoped audit with verified actors, no-ops and rollback');

await role('postgres');
const oldPhoto = `${company}/${employee}/orphan`;
await db.exec(`insert into storage.objects(bucket_id,name,created_at) values ('attendance-evidence','${oldPhoto}',now()-interval '2 days'); update public.attendance_evidence set expires_at=now()-interval '1 day';`);
await role('service_role');
const orphans = (await db.query('select * from public.orphaned_media()')).rows;
assert.equal(orphans.length, 1);
assert.equal(orphans[0].name, oldPhoto, 'cleanup never treats committed evidence as an orphan');
await role('authenticated', admin);
assert.equal(await value('select count(*)::int as value from public.attendance_evidence'), 0, 'expired evidence cannot be read before the cleanup job runs');
await role('authenticated', employee);
await denied("select public.create_office('Not authorized')");
await denied(`select public.switch_office('${otherCompany}')`);
await denied(`update public.user_office_preferences set active_organization_id='${otherCompany}'`);
await denied(`select public.accept_office_invitation('${request}')`);
await denied(`select public.set_office_role('${company}','${employee}','admin')`);

await role('postgres');
await db.exec(`insert into public.memberships(user_id,organization_id,employee_code,role) values ('${admin}','${otherCompany}','VISITING_ADMIN','employee')`);
await role('authenticated', admin);
assert.equal((await db.query('select * from public.my_offices()')).rows.length, 2);
assert.equal((await value(`select public.switch_office('${otherCompany}') as value`)).role, 'employee');
await denied(audit(company));
await denied(audit(otherCompany));
assert.equal(await value('select count(*)::int as value from public.check_ins'), 0, 'old office attendance is hidden after switching');
assert.equal(await value('select count(*)::int as value from public.attendance_evidence'), 0);
assert.equal((await db.query(`select * from public.company_employees('${otherCompany}')`)).rows.length, 0, 'an admin in A is not an admin in B');
await denied(`select public.save_attendance_policy('${company}','always',7,13)`);
await denied('select public.current_employee()');
await denied(`select public.set_employee_active('${admin}','${company}','EMP001',false)`);
await value(`select public.switch_office('${company}') as value`);
assert.equal(await value('select count(*)::int as value from public.check_ins'), 1);
assert.equal((await value(`select public.current_employee('${company}') as value`)).authUserId, admin);

const created = await value("select public.create_office('New office') as value");
assert.equal((await value(`select public.switch_office('${created}') as value`)).role, 'admin');
assert.equal((await value(`select public.current_employee('${created}') as value`)).id, 'ADMIN001');
await db.exec(`select public.update_office('${created}','Renamed office',null)`);
assert.equal(await value(`select name as value from public.organizations where id='${created}'`), 'Renamed office');
const officeCount = await value('select count(*)::int as value from public.organizations');
await denied("select public.create_office('')");
assert.equal(await value('select count(*)::int as value from public.organizations'), officeCount, 'failed creation is atomic');
await denied(`select public.update_office('${otherCompany}','Stolen office',null)`);
await denied(`select public.set_office_role('${created}','${admin}','employee')`);
await role('postgres');
// Legacy ownership is assigned deliberately by the project owner, never inferred.
await db.exec(`update public.organizations set created_by='${admin}' where id='${company}'`);
await role('authenticated', admin);
await value(`select public.switch_office('${company}') as value`);
await db.exec(`select public.set_office_role('${company}','${employee}','admin')`);
await assert.rejects(db.exec(`select public.set_office_role('${company}','${admin}','employee')`), /owner_cannot_demote/,
  'an owner cannot self-demote even with a second active admin');
await role('authenticated', employee);
await value(`select public.switch_office('${company}') as value`);
await denied(`select public.set_office_role('${company}','${admin}','employee')`);
await role('authenticated', admin);
await db.exec(`select public.set_office_role('${company}','${employee}','employee')`);
assert.deepEqual((await events()).slice(0, 2).map(e => e.action), ['role_revoked', 'role_granted']);
await role('authenticated', employee);
await denied(audit(company));
await role('service_role');
await denied(`select public.set_employee_active('${admin}','${created}','ADMIN001',false)`);

// Reissuing a pending invitation changes its responsible admin, but acceptance
// freezes that provenance even if another active admin retries completion.
await role('postgres');
const reissue = '50000000-0000-4000-8000-000000000099';
const reissuedUser = '20000000-0000-4000-8000-000000000098';
await db.exec(`
  update public.memberships set role='admin' where organization_id='${company}' and user_id='${employee}';
  insert into auth.users(id,email) values('${reissuedUser}','reissued@example.invalid');
  insert into public.memberships(user_id,organization_id,employee_code) values('${reissuedUser}','${otherCompany}','REISSUE_TEST');
  insert into public.employee_invitations(id,organization_id,email,employee_code,name,department,user_id,invited_by)
  values('${reissue}','${company}','reissued@example.invalid','REISSUE','Other','Ops','${reissuedUser}','${admin}');
`);
await role('service_role');
await db.exec(`select public.complete_employee_invitation('${employee}','${reissue}','${reissuedUser}')`);
await role('postgres');
assert.equal(await value(`select invited_by as value from public.employee_invitations where id='${reissue}'`), employee);
await db.exec(`update public.employee_invitations set accepted_at=now() where id='${reissue}'`);
await role('service_role');
await db.exec(`select public.complete_employee_invitation('${admin}','${reissue}','${reissuedUser}')`);
await role('postgres');
assert.equal(await value(`select invited_by as value from public.employee_invitations where id='${reissue}'`), employee,
  'an accepted invitation retains its original responsible admin');
await db.exec(`update public.memberships set role='employee' where organization_id='${company}' and user_id='${employee}'`);

// Existing users accept a second-office invitation without profile duplication.
const invitation = '50000000-0000-4000-8000-000000000001';
await db.exec(`insert into public.employee_invitations(id,organization_id,email,employee_code,name,department,user_id,invited_by)
  values('${invitation}','${company}','other@example.invalid','EMP002','Do not overwrite global name','Ops','${other}','${admin}')`);
await db.exec(`select public.complete_employee_invitation('${admin}','${invitation}','${other}')`);
assert.equal(await value(`select count(*)::int as value from public.memberships where user_id='${other}'`), 1, 'existing account requires acceptance');
await role('authenticated', employee);
assert.equal((await db.query('select * from public.my_office_invitations()')).rows.length, 0);
await denied(`select public.accept_office_invitation('${invitation}')`);
await role('authenticated', other);
assert.equal((await db.query('select * from public.my_office_invitations()')).rows.length, 1);
assert.equal(await value(`select public.accept_office_invitation('${invitation}') as value`), company);
await value(`select public.switch_office('${company}') as value`);
assert.equal((await value(`select public.current_employee('${company}') as value`)).name, 'Other');
assert.equal((await value(`select public.current_employee('${company}') as value`)).role, 'employee');
assert.equal(await value('select count(*)::int as value from public.check_ins'), 0, 'employees cannot see coworkers or other-office attendance');
assert.equal(await value('select count(*)::int as value from public.attendance_evidence'), 0);
await value(`select public.accept_office_invitation('${invitation}') as value`);
assert.equal((await db.query('select * from public.my_offices()')).rows.length, 2, 'acceptance retry is idempotent');
await role('service_role');
await db.exec(`select public.set_employee_active('${admin}','${company}','EMP002',false)`);
await role('authenticated', other);
assert.equal(await value('select public.active_office_id() as value'), null);
assert.equal(await value(`select public.current_employee('${company}') as value`), null);
await denied(`select public.switch_office('${company}')`);
await denied(`select public.accept_office_invitation('${invitation}')`);
assert.equal((await value('select public.resolve_office_context() as value')).organizationId, otherCompany, 'revoked preference repairs to a remaining authorized office');

// Request IDs/leases are independent across offices, even for the same account.
await role('service_role');
assert.equal(await value(`select public.claim_submission('${company}','${admin}','${request}') as value`), false);
assert.equal(await value(`select public.claim_submission('${created}','${admin}','${request}') as value`), true);
await role('postgres');
await db.exec(`insert into storage.objects(bucket_id,name) values('office-logos','${created}/logo.png')`);
await role('authenticated', admin);
await value(`select public.switch_office('${created}') as value`);
assert.deepEqual((await db.query(activity(created))).rows, []);
await denied(audit(company)); // Even an admin of both must switch first.
await assert.rejects(db.exec(activity(company)), /office_admin_required/,
  'being an admin of both offices does not bypass active-office scope');
await db.exec(`select public.update_office('${created}','Renamed office','${created}/logo.png')`);
await db.exec(`select public.update_office_fields('${created}',p_name=>'Concurrent rename')`);
assert.equal(await value(`select logo_path as value from public.organizations where id='${created}'`), `${created}/logo.png`);
await db.exec(`select public.update_office_fields('${created}',p_change_logo=>true,p_logo=>null)`);
assert.equal(await value(`select logo_path as value from public.organizations where id='${created}'`), null);
assert.equal(await value(`select name as value from public.organizations where id='${created}'`), 'Concurrent rename');
await db.exec(`select public.update_office_fields('${created}',p_change_logo=>true,p_logo=>'${created}/logo.png')`);
const branding = (await db.query(audit(created))).rows.map(row => row.event);
assert.deepEqual(branding.slice(0, 3).map(e => e.action), ['logo_changed', 'logo_changed', 'office_renamed']);
assert.ok(branding.every(e => e.actor_code === 'ADMIN001' && e.target_code === null));
await denied(`select public.update_office_fields('${otherCompany}',p_name=>'Stolen')`);
await denied(`select public.update_office('${created}','Renamed office','${otherCompany}/logo.png')`);
await role('service_role');
assert.ok(!(await db.query('select * from public.orphaned_media()')).rows.some((row) => row.bucket_id === 'office-logos'));
// Admin avatar access is selected-office scoped and never includes banners or
// old/unreferenced media. Existing owner-only reads remain available.
await role('postgres');
const outsider = '20000000-0000-4000-8000-000000000009';
const avatar = `${employee}/avatar-current.gif`;
const ownAvatar = `${admin}/avatar-current.png`;
const outsiderAvatar = `${outsider}/avatar-current.jpg`;
const banner = `${employee}/banner-current.png`;
const oldAvatar = `${employee}/avatar-old.jpg`;
await db.exec(`
  insert into auth.users(id,email) values('${outsider}','outsider@example.invalid');
  insert into public.memberships(organization_id,user_id,employee_code,role)
    values('${otherCompany}','${outsider}','OUTSIDE','employee');
  insert into public.profiles(user_id,name,avatar_path)
    values('${outsider}','Outside office','${outsiderAvatar}');
  update public.profiles set avatar_path='${avatar}',banner_path='${banner}' where user_id='${employee}';
  update public.profiles set avatar_path='${ownAvatar}' where user_id='${admin}';
  insert into storage.objects(bucket_id,name) values
    ('profile-media','${avatar}'),('profile-media','${ownAvatar}'),
    ('profile-media','${banner}'),('profile-media','${oldAvatar}'),
    ('profile-media','${outsiderAvatar}');
`);
const visible = (path) => value(`select count(*)::int as value from storage.objects where bucket_id='profile-media' and name='${path}'`);
await role('authenticated', admin);
await value(`select public.switch_office('${company}') as value`);
assert.equal(await visible(avatar), 1, 'office admin can read the current employee avatar');
assert.equal(await visible(banner), 0, 'admin cannot read employee banners');
assert.equal(await visible(oldAvatar), 0, 'admin cannot read unreferenced avatars');
assert.equal(await visible(outsiderAvatar), 0, 'other-office avatar is hidden');
await value(`select public.switch_office('${otherCompany}') as value`);
assert.equal(await visible(avatar), 0, 'switching offices removes old-office avatar access');
assert.equal(await visible(outsiderAvatar), 0, 'admin in A is only an employee in B');
assert.equal(await visible(ownAvatar), 1, 'own avatar access remains unchanged');
await role('authenticated', employee);
assert.equal(await visible(ownAvatar), 0, 'employees cannot read a coworker avatar');
assert.equal(await visible(avatar), 1, 'employees can still read their own avatar');
await role('authenticated', other);
await value(`select public.switch_office('${otherCompany}') as value`);
assert.equal(await visible(outsiderAvatar), 1, 'office B admin sees only B members');
assert.equal(await visible(avatar), 0);
await role('authenticated', admin);
await value(`select public.switch_office('${company}') as value`);
assert.equal(await visible(avatar), 1);
// A code is independent of the email invitation flow and bound to one account.
const issueOfficeCode = (email, number) =>
  `select public.create_office_invite_code('${company}','${email}','Invited name','${number}','Engineering') as value`;
const redeemOfficeCode = (code) => `select public.redeem_office_invite_code('${code}') as value`;
const firstCode = await value(issueOfficeCode('outsider@example.invalid', 'CODE01'));
assert.match(firstCode, /^(?:[A-HJ-NP-Z2-9]{4} ){3}[A-HJ-NP-Z2-9]{4}$/);
const replacement = await value(issueOfficeCode('outsider@example.invalid', 'CODE01'));
assert.notEqual(firstCode, replacement);
await assert.rejects(db.exec(issueOfficeCode('missing@example.invalid', 'CODE02')), /office_code_account_required/);
await denied('select * from public.office_invite_codes');
await role('authenticated', employee);
await assert.rejects(db.exec(issueOfficeCode('outsider@example.invalid', 'CODE03')), /forbidden/);
await assert.rejects(db.exec(redeemOfficeCode(replacement)), /invalid_office_code/);
await role('authenticated', outsider);
await assert.rejects(db.exec(redeemOfficeCode(firstCode)), /invalid_office_code/);
assert.equal(await value(redeemOfficeCode(replacement.toLowerCase().replaceAll(' ', '-'))), company);
await assert.rejects(db.exec(redeemOfficeCode(replacement)), /invalid_office_code/);
await role('postgres');
assert.equal(await value(`select role as value from public.memberships where user_id='${outsider}' and organization_id='${company}'`), 'employee');
assert.equal(await value(`select name as value from public.profiles where user_id='${outsider}'`), 'Outside office');
const invitedByCode = '20000000-0000-4000-8000-000000000091';
await db.exec(`insert into auth.users(id,email) values('${invitedByCode}','code@example.invalid')`);
await role('authenticated', admin);
const expiredCode = await value(issueOfficeCode('code@example.invalid', 'CODE02'));
await role('postgres');
await db.exec(`update public.office_invite_codes set expires_at=now() - interval '1 second' where user_id='${invitedByCode}'`);
await role('authenticated', invitedByCode);
await assert.rejects(db.exec(redeemOfficeCode(expiredCode)), /invalid_office_code/);
await role('authenticated', admin);
const revokedCode = await value(issueOfficeCode('code@example.invalid', 'CODE02'));
await role('postgres');
await db.exec(`update public.memberships set role='employee' where user_id='${admin}' and organization_id='${company}'`);
await role('authenticated', invitedByCode);
await assert.rejects(db.exec(redeemOfficeCode(revokedCode)), /invalid_office_code/);
await role('authenticated', admin);
assert.equal(await visible(avatar), 0, 'demotion removes coworker avatar access');
await assert.rejects(db.exec(activity(company)), /office_admin_required/);
await role('postgres');
await db.exec(`update public.memberships set role='admin',active=false where user_id='${admin}' and organization_id='${company}'`);
await role('authenticated', admin);
assert.equal(await visible(avatar), 0, 'revoked admin access cannot read avatars');
await assert.rejects(db.exec(activity(company)), /office_admin_required/);
await role('anon');
await denied(redeemOfficeCode(revokedCode));
await denied('select * from storage.objects');

// Removing a roster entry revokes access without deleting its membership or check-ins.
const remove = (office, code) => `select public.remove_office_employee('${office}','${code}')`;
const reinvite = (office, code) => `select public.reinvite_removed_employee('${office}','${code}') as value`;
await denied(remove(company, 'EMP001'));
await denied(reinvite(company, 'EMP001'));
await role('postgres');
const originalMembership = await value(`select id as value from public.memberships where organization_id='${company}' and user_id='${employee}'`);
await db.exec(`
  update public.memberships set active = true where organization_id = '${company}' and user_id = '${admin}';
  insert into public.memberships(user_id,organization_id,employee_code,department)
    values('${employee}','${otherCompany}','B-EMP001','Other team');
  update public.attendance_evidence set expires_at = now() + interval '1 day' where check_in_id = '${before.id}';
  insert into public.office_invite_codes(organization_id,user_id,invited_by,code_hash,name,employee_code,department,expires_at)
    values('${company}','${employee}','${admin}',sha256(convert_to('ABCDABCDABCDABCD','UTF8')),'Employee','EMP001','',now()+interval '1 hour');
`);
await role('authenticated', employee);
await denied(remove(company, 'EMP001'));
await denied(reinvite(company, 'EMP001'));
await role('authenticated', admin);
await value(`select public.switch_office('${created}') as value`);
await denied(remove(company, 'EMP001'));
await denied(reinvite(company, 'EMP001'));
await value(`select public.switch_office('${company}') as value`);
await denied(remove(otherCompany, 'OUTSIDE'));
await denied(remove(company, 'ADMIN'));
await assert.rejects(db.exec(reinvite(company, 'EMP001')), /employee_not_removed/);
await db.exec(remove(company, 'EMP001'));
await db.exec(remove(company, 'EMP001'));
assert.equal((await events()).filter(e => e.action === 'employee_removed').length, 1);
const removedEmployee = (await db.query(`select * from public.company_employees('${company}')`)).rows
  .map((row) => row.company_employees).find((row) => row.id === 'EMP001');
assert.equal(removedEmployee.isRemoved, true);
assert.equal(removedEmployee.isActive, false);
assert.equal(await value(`select id as value from public.check_ins where id='${before.id}'`), before.id);
assert.equal(await value(`select check_in_id as value from public.attendance_evidence where check_in_id='${before.id}'`), before.id);
await denied(`select public.set_office_role('${company}','${employee}','admin')`);
await role('service_role');
await assert.rejects(db.exec(`select public.set_employee_active('${admin}','${company}','EMP001',true)`), /removed_employee_has_no_access/);
await role('authenticated', employee);
assert.equal(await value(`select public.current_employee('${company}') as value`), null);
await denied(`select public.switch_office('${company}')`);
assert.equal((await value(`select public.switch_office('${otherCompany}') as value`)).id, 'B-EMP001');
await assert.rejects(db.exec(redeemOfficeCode('ABCD ABCD ABCD ABCD')), /invalid_office_code/);
await role('authenticated', admin);
const firstReinvite = await value(reinvite(company, 'EMP001'));
const newReinvite = await value(reinvite(company, 'EMP001'));
assert.notEqual(firstReinvite, newReinvite);
await role('authenticated', other);
await assert.rejects(db.exec(redeemOfficeCode(newReinvite)), /invalid_office_code/);
await role('authenticated', employee);
await assert.rejects(db.exec(redeemOfficeCode(firstReinvite)), /invalid_office_code/);
assert.equal(await value(redeemOfficeCode(newReinvite)), company);
await assert.rejects(db.exec(redeemOfficeCode(newReinvite)), /invalid_office_code/);
await value(`select public.switch_office('${company}') as value`);
assert.equal((await value(`select public.current_employee('${company}') as value`)).id, 'EMP001');
assert.equal(await value(`select id as value from public.memberships where organization_id='${company}' and user_id='${employee}'`), originalMembership);
assert.equal(await value(`select id as value from public.check_ins where id='${before.id}'`), before.id);
await role('authenticated', admin);
const rejoined = (await events())[0];
assert.deepEqual([rejoined.action, rejoined.actor_code, rejoined.target_code],
  ['employee_rejoined', 'EMP001', 'EMP001']);
await role('authenticated', employee);
await db.exec('reset role');
// Exercise the Phase 1 API with actual roles and keep the existing restore fixture unchanged.
await db.exec('begin');
assert.equal(await value(`select plan_code as value from public.organization_subscriptions where organization_id='${created}'`), 'grandfathered');
await db.exec(`
  update public.organizations set created_by='${other}' where id='${otherCompany}';
  insert into auth.users(id,email) values
    ('20000000-0000-4000-8000-000000000004', 'extra-admin@example.invalid'),
    ('20000000-0000-4000-8000-000000000005', 'paused@example.invalid');
  insert into public.memberships(user_id,organization_id,employee_code,role,active) values
    ('20000000-0000-4000-8000-000000000004','${company}','EXTRA-ADMIN','admin',true),
    ('20000000-0000-4000-8000-000000000005','${company}','PAUSED','employee',false);
  insert into storage.objects(bucket_id,name,metadata) values
    ('attendance-evidence','${company}/unused/usage-proof.jpg','{"size":700}'),
    ('office-logos','${company}/usage-proof.png','{"size":"300"}'),
    ('attendance-evidence','${company}/unused/missing-size.jpg','{"size":"unknown"}'),
    ('attendance-evidence','${otherCompany}/unused/usage-proof.jpg','{"size":651}'),
    ('profile-media','${company}/avatar-usage.png','{"size":99,"mimetype":"image/png"}');
`);
await role('service_role');
await db.exec(`update public.organization_subscriptions set plan_code='free', billing_provider='test',
  provider_customer_id='test-customer', provider_subscription_id='test-subscription'
  where organization_id='${otherCompany}'`);
assert.equal(await value(`select provider_customer_id as value from public.organization_subscriptions where organization_id='${otherCompany}'`), 'test-customer');

const planFor = (office) => value(`select plan_code as value from public.organization_subscriptions where organization_id='${office}'`);
const usageFor = async (office) => (await db.query(
  'select active_employees::int, active_admins::int, storage_bytes::int from public.organization_usage where organization_id=$1',
  [office],
)).rows;
const planDenied = async (sql) => {
  await db.exec('savepoint plan_denied');
  try {
    await assert.rejects(db.exec(sql), { code: '42501' });
  } finally {
    await db.exec('rollback to savepoint plan_denied; release savepoint plan_denied');
  }
};
await role('authenticated', admin);
await value(`select public.switch_office('${created}') as value`);
assert.equal(await value('select public.active_office_id() as value'), created);
assert.equal(await planFor(company), 'grandfathered');
assert.deepEqual(await usageFor(company), [{ active_employees: 2, active_admins: 2, storage_bytes: 1000 }]);
assert.deepEqual(await usageFor(otherCompany), []);
assert.equal(await value("select count(*)::int as value from public.plans where code='free'"), 0);
await planDenied(`update public.organization_subscriptions set plan_code='free' where organization_id='${company}'`);
await planDenied("update public.plans set max_employees=100 where code='grandfathered'");
await planDenied(`select * from attendance_internal.office_usage_for_owner('${otherCompany}')`);

await role('authenticated', other);
assert.equal(await planFor(otherCompany), 'free');
assert.deepEqual(await usageFor(company), []);
assert.equal((await usageFor(otherCompany))[0].storage_bytes, 651);
assert.equal(await value("select max_employees as value from public.plans where code='free'"), 5);
await planDenied('select provider_customer_id from public.organization_subscriptions');

for (const member of ['20000000-0000-4000-8000-000000000004', employee]) {
  await role('authenticated', member);
  assert.equal(await value('select count(*)::int as value from public.plans'), 0);
  assert.equal(await value('select count(*)::int as value from public.organization_subscriptions'), 0);
  assert.deepEqual(await usageFor(company), []);
}
await role('anon');
await planDenied('select code from public.plans');
await planDenied('select organization_id from public.organization_subscriptions');
await planDenied('select * from public.organization_usage');

await db.exec('reset role');
await db.exec(`update public.memberships set active=false where organization_id='${otherCompany}' and user_id='${other}'`);
await role('authenticated', other);
assert.deepEqual(await usageFor(otherCompany), []);
assert.equal(await value('select count(*)::int as value from public.organization_subscriptions'), 0);
await db.exec('rollback');

// Use a dedicated capped office; the preceding suite exercises Grandfathered behavior.
const capped = '71000000-0000-4000-8000-000000000001';
const cappedUser = (n) => `72000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const cappedOwner = cappedUser(0);
await db.exec(`
  insert into auth.users(id,email) values ${Array.from({length: 7}, (_, n) =>
    `('${cappedUser(n)}','cap-${n}@example.invalid')`).join(',')};
  insert into public.organizations(id,name,window_mode,created_by) values ('${capped}','Capped office','always','${cappedOwner}');
  update public.organization_subscriptions set plan_code='free' where organization_id='${capped}';
  insert into public.memberships (organization_id,user_id,employee_code,role,active) values
    ('${capped}','${cappedOwner}','CAP-ADMIN','admin',true),
    ${[1, 2, 3, 4, 5].map((n) => `('${capped}','${cappedUser(n)}','CAP${n}','employee',${n < 5})`).join(',')};
  insert into public.profiles(user_id,name) values ('${cappedOwner}','Capped owner');
  insert into public.user_office_preferences(user_id,active_organization_id) values ('${cappedOwner}','${capped}');
`);
const assertInviteCapacity = `select public.assert_office_invite_capacity('${capped}')`;
const changeAccess = (code, active) =>
  `select public.set_employee_active('${cappedOwner}','${capped}','${code}',${active})`;
const issueCappedCode = `select public.create_office_invite_code('${capped}','cap-6@example.invalid','Capped hire','CAP6','Engineering') as value`;
const promote = `select public.set_office_role('${capped}','${cappedUser(1)}','admin')`;
await role('authenticated', cappedOwner);
const pendingCode = await value(issueCappedCode);
await assert.rejects(db.exec(promote), /office_admin_limit/);
await assert.rejects(db.exec("select public.create_office('Too many offices')"), /office_count_limit/);
await assert.rejects(db.exec(assertInviteCapacity), { code: '42501' });

await role('service_role');
await db.exec(assertInviteCapacity);
await db.exec(changeAccess('CAP5', true));
await db.exec(changeAccess('CAP5', true));
await assert.rejects(db.exec(assertInviteCapacity), /office_employee_limit/);
await assert.rejects(db.exec(`
  insert into public.employee_invitations(organization_id,email,employee_code,name,department,invited_by)
  values('${capped}','cap-6@example.invalid','CAP6','Capped hire','Engineering','${cappedOwner}')
`), /office_employee_limit/);
await role('authenticated', cappedOwner);
await assert.rejects(db.exec(issueCappedCode), /office_employee_limit/);
await role('authenticated', cappedUser(6));
await assert.rejects(db.exec(redeemOfficeCode(pendingCode)), /office_employee_limit/);
await role('service_role');
await db.exec(changeAccess('CAP5', false));
await role('authenticated', cappedUser(6));
assert.equal(await value(redeemOfficeCode(pendingCode)), capped, 'blocked code was not consumed');
await role('service_role');
await assert.rejects(db.exec(changeAccess('CAP5', true)), /office_employee_limit/);

await role('postgres');
await db.exec("update public.plans set max_admins=2, max_offices_per_owner=2 where code='free'");
await role('authenticated', cappedOwner);
await db.exec(promote);
assert.ok(await value("select public.create_office('Room for a second office') as value"));
await role('postgres');
await db.exec("update public.plans set max_admins=1, max_offices_per_owner=1 where code='free'");

const cappedRequest = '73000000-0000-4000-8000-000000000001';
const nextRequest = '73000000-0000-4000-8000-000000000002';
const cappedPhoto = `${capped}/${cappedOwner}/${cappedRequest}`;
const claimCapped = (requestId) =>
  `select public.claim_submission('${capped}','${cappedOwner}','${requestId}') as value`;
const saveCapped = (requestId, photo) =>
  `select public.finalize_check_in('${capped}','${cappedOwner}','${requestId}',now(),'Test phone','${photo}',24,67,5,'${installation}','android') as value`;
await db.exec(`
  insert into storage.objects(bucket_id,name) values ('attendance-evidence','${cappedPhoto}'),
    ('attendance-evidence','${capped}/${cappedOwner}/${nextRequest}');
  update public.organization_subscriptions set status='past_due',current_period_end=now()-interval '6 days'
    where organization_id='${capped}';
`);
await role('service_role');
assert.equal(await value(claimCapped(cappedRequest)), true);
const cappedCheckIn = await value(saveCapped(cappedRequest, cappedPhoto));
await db.exec(`update public.organization_subscriptions set current_period_end=now()-interval '8 days' where organization_id='${capped}'`);
await assert.rejects(db.exec(claimCapped(nextRequest)), /office_subscription_inactive/);
await assert.rejects(db.exec(saveCapped(nextRequest, `${capped}/${cappedOwner}/${nextRequest}`)), /office_subscription_inactive/);
assert.equal((await value(saveCapped(cappedRequest, cappedPhoto))).id, cappedCheckIn.id);
await db.exec(`update public.organization_subscriptions set current_period_end=null where organization_id='${capped}'`);
await assert.rejects(db.exec(claimCapped(nextRequest)), /office_subscription_inactive/);
await db.exec(`update public.organization_subscriptions set status='canceled' where organization_id='${capped}'`);
await assert.rejects(db.exec(claimCapped(nextRequest)), /office_subscription_inactive/);
await db.exec(`update public.organization_subscriptions set status='active', plan_code='grandfathered' where organization_id='${capped}'`);
assert.equal(await value(claimCapped(nextRequest)), true);
const nextCheckIn = await value(saveCapped(nextRequest, `${capped}/${cappedOwner}/${nextRequest}`));
const evidenceDays = (id) => value(`
  select extract(epoch from (e.expires_at-c.received_at))::int / 86400 as value
  from public.attendance_evidence e join public.check_ins c on c.id=e.check_in_id
  where c.id='${id}'`);
assert.equal(await evidenceDays(cappedCheckIn.id), 30, 'existing expiry remains fixed on a plan change');
assert.equal(await evidenceDays(nextCheckIn.id), 90);
await db.exec('reset role');
console.log('PASS: office caps, seat caps, grace period, idempotent check-ins, and per-plan evidence retention');

const manualPlan = (office, oldPlan, newPlan, reason = 'Pilot ticket PLAN-123') =>
  db.query('select attendance_internal.set_office_plan_manually($1,$2,$3,$4) as value',
    [office, oldPlan, newPlan, reason]).then(({ rows }) => rows[0].value);
for (const [login, user] of [
  ['anon', null], ['authenticated', cappedOwner], ['authenticated', cappedUser(2)], ['service_role', null],
]) {
  await role(login, user);
  await assert.rejects(manualPlan(capped, 'grandfathered', 'free'), { code: '42501' });
  await assert.rejects(db.exec('select * from attendance_internal.office_plan_changes'), { code: '42501' });
}
await role('postgres');
assert.equal(await value("select count(*)::int as value from attendance_internal.office_plan_changes"), 0);
await assert.rejects(manualPlan(capped, 'grandfathered', 'free', '   '), /office_plan_change_reason_required/);
await assert.rejects(manualPlan(capped, 'grandfathered', 'free', 'x'.repeat(301)), /office_plan_change_reason_required/);
await assert.rejects(manualPlan(cappedRequest, 'grandfathered', 'free'), /office_plan_unavailable/);
await assert.rejects(manualPlan(capped, 'grandfathered', 'unknown'), /office_plan_unknown/);
// The earlier plan visibility checks rolled back their simulated provider.
await db.exec(`begin; update public.organization_subscriptions set provider_subscription_id='test-subscription'
  where organization_id='${otherCompany}'`);
await assert.rejects(manualPlan(otherCompany, 'grandfathered', 'free'), /office_plan_managed_by_provider/);
await db.exec('rollback');

const billingState = () => value(`
  select jsonb_build_array(status, current_period_end) as value
  from public.organization_subscriptions where organization_id='${capped}'`);
const ownedCount = `select count(*)::int as value from public.organizations where created_by='${cappedOwner}'`;
const ownerUsage = () => value(`select jsonb_build_array(active_employees,active_admins,storage_bytes) as value
    from public.organization_usage where organization_id='${capped}'`);
await db.exec(`
  update public.organization_subscriptions set status='trialing', current_period_end=now()+interval '10 days'
    where organization_id='${capped}';
  update storage.objects set metadata='{"size":1024}' where name='${cappedPhoto}';
  insert into auth.users(id,email) values ('${cappedUser(7)}','cap-7@example.invalid');
  insert into public.memberships(organization_id,user_id,employee_code,role)
    values ('${capped}','${cappedUser(7)}','CAP7','employee');
  update public.memberships set active=true where organization_id='${capped}' and employee_code='CAP5';
`);
const previousBillingState = await billingState();
assert.equal(await value(ownedCount), 2);
await role('authenticated', cappedOwner);
const usageBefore = await ownerUsage();
assert.deepEqual(usageBefore, [6, 2, 1024]);
await role('postgres');
assert.equal(await manualPlan(capped, 'grandfathered', 'free', '  Pilot ticket PLAN-123  '), true);
assert.equal(await manualPlan(capped, 'grandfathered', 'free'), false, 'same target is a no-op');
await assert.rejects(manualPlan(capped, 'grandfathered', 'unknown'), /office_plan_change_conflict/);
assert.deepEqual(await billingState(), previousBillingState);
assert.equal(await value(ownedCount), 2, 'downgrade preserves existing offices above cap');
assert.equal(await evidenceDays(nextCheckIn.id), 90, 'downgrade does not shorten existing evidence expiry');
await role('authenticated', cappedOwner);
assert.equal(await planFor(capped), 'free');
assert.deepEqual(await ownerUsage(), usageBefore, 'downgrade preserves seats and stored evidence');
await assert.rejects(db.exec("select public.create_office('Room for a third office')"), /office_count_limit/);
await assert.rejects(db.exec(`select public.set_office_role('${capped}','${cappedUser(2)}','admin')`), /office_admin_limit/);

const downgradeRequest = '73000000-0000-4000-8000-000000000003';
const downgradePhoto = `${capped}/${cappedOwner}/${downgradeRequest}`;
await role('postgres');
await db.exec(`insert into storage.objects(bucket_id,name) values ('attendance-evidence','${downgradePhoto}')`);
await role('service_role');
await assert.rejects(db.exec(assertInviteCapacity), /office_employee_limit/);
assert.equal(await value(claimCapped(downgradeRequest)), true, 'check-ins still work above seat or office allowance');
const downgradeCheckIn = await value(saveCapped(downgradeRequest, downgradePhoto));
assert.equal(await evidenceDays(downgradeCheckIn.id), 30, 'new evidence follows the new plan');
await role('postgres');
assert.equal(await manualPlan(capped, 'free', 'grandfathered', 'Reverse ticket PLAN-123'), true);
assert.deepEqual((await db.query(`
  select organization_id, previous_plan_code, new_plan_code, reason, changed_by = session_user as operator_recorded
  from attendance_internal.office_plan_changes order by id
`)).rows, [
  { organization_id: capped, previous_plan_code: 'grandfathered', new_plan_code: 'free', reason: 'Pilot ticket PLAN-123', operator_recorded: true },
  { organization_id: capped, previous_plan_code: 'free', new_plan_code: 'grandfathered', reason: 'Reverse ticket PLAN-123', operator_recorded: true },
]);
assert.deepEqual(await billingState(), previousBillingState);
await db.exec('reset role');
console.log('PASS: manual plan changes, private audit trail, and non-destructive downgrade');

const reportDay = "'2001-03-01'::date";
const report = (office = capped, who = 'null', start = reportDay, end = reportDay) =>
  `select public.office_attendance_report('${office}',${start},${end},${who}) as value`;
const reportAccess = 'select count(*)::int as value from public.office_attendance_report_access';
await role('authenticated', cappedOwner);
assert.equal(await value(reportAccess), 0);
await assert.rejects(db.exec(report()), /office_reports_unavailable/);
await role('postgres');
await db.exec(`update public.plans set feature_flags=feature_flags || '{"attendance_reports":true}' where code='grandfathered';
  insert into public.check_ins(organization_id,user_id,employee_code,request_id,captured_at,received_at,company_day,device_model)
  values ('${capped}','${cappedOwner}','CAP-ADMIN',gen_random_uuid(),now(),'2001-02-28 19:05Z',${reportDay},'Private phone')`);
await role('authenticated', cappedOwner);
assert.equal(await value(reportAccess), 1);
const expectedReport = await value(report());
assert.deepEqual(expectedReport.rows, [{office_day:'2001-03-01',check_in_time:'2001-03-01 00:05:00',
  employee_code:'CAP-ADMIN',employee_name:'Capped owner'}]);
assert.deepEqual(await value(report(capped, `'${cappedOwner}'`)), expectedReport);
assert.deepEqual((await value(report(capped, `'${cappedUser(2)}'`))).rows, []);
await assert.rejects(db.exec(report(otherCompany)), /office_admin_required/);
await assert.rejects(db.exec(report(capped, `'${other}'`)), /office_report_employee_unavailable/);
await assert.rejects(db.exec(report(capped,'null',reportDay,`${reportDay}+31`)), /office_report_date_range/);
assert.deepEqual(await value(report(capped,'null',reportDay,`${reportDay}+30`)), expectedReport);
await role('authenticated', cappedUser(2));
assert.equal(await value(reportAccess), 0);
await assert.rejects(db.exec(report()), /office_admin_required/);
await role('anon');
await assert.rejects(db.exec(report()), {code:'42501'});
await role('postgres');
await db.exec(`update public.organization_subscriptions set status='past_due',current_period_end=now()-interval '8 days'
  where organization_id='${capped}'`);
await role('authenticated', cappedOwner);
assert.equal(await value(reportAccess), 0);
await assert.rejects(db.exec(report()), /office_reports_unavailable/);
await role('postgres');
await db.exec(`update public.organization_subscriptions set current_period_end=now()-interval '1 day'
  where organization_id='${capped}'`);
await role('authenticated', cappedOwner);
assert.equal(await value(reportAccess), 1);
await role('postgres');
await db.exec(`insert into public.check_ins(organization_id,user_id,employee_code,request_id,captured_at,company_day,device_model)
  select '${capped}','${cappedOwner}','CAP-ADMIN',gen_random_uuid(),now(),${reportDay},'Test' from generate_series(1,1000)`);
await role('authenticated', cappedOwner);
await assert.rejects(db.exec(report()), /office_report_too_many_rows/);
await role('postgres');
await db.exec(`update public.plans set feature_flags=feature_flags-'attendance_reports' where code='grandfathered'`);
console.log('PASS: gated office/employee exports, local dates, privacy, and bounded results');

// An office window is not an employee schedule. Offices start with neither opt-in nor shifts.
const scheduling = 'public.office_scheduling';
const weekly = 'public.office_weekly_starts';
const optIn = `insert into ${scheduling} values ('${capped}')`;
const assign = `insert into ${weekly} values ('${capped}','${cappedUser(2)}',1,'09:00',10)`;
await role('authenticated', cappedOwner);
assert.equal(await value(`select count(*)::int as value from ${scheduling}`), 0);
await assert.rejects(db.exec(assign), {code:'42501'});
await db.exec(optIn);
await db.exec(assign);
await db.exec(`insert into ${weekly} values ('${capped}','${cappedOwner}',1,'08:00',5)`);
await role('postgres');
await db.exec(`insert into public.user_office_preferences(user_id,active_organization_id) values ('${cappedUser(2)}','${capped}')
  on conflict (user_id) do update set active_organization_id=excluded.active_organization_id`);
await role('authenticated', cappedUser(2));
assert.equal(await value(`select count(*)::int as value from ${weekly}`), 1);
assert.equal(await value(`select starts_at::text as value from ${weekly}`), '09:00:00');
assert.equal((await db.query(`update ${weekly} set grace_minutes=40 returning user_id`)).rows.length, 0);
assert.equal((await db.query(`delete from ${scheduling} returning organization_id`)).rows.length, 0);
await role('authenticated', other);
assert.equal(await value(`select count(*)::int as value from ${weekly}`), 0);
await role('authenticated', cappedOwner);
await db.exec(`delete from ${scheduling} where organization_id='${capped}'`);
assert.equal(await value(`select count(*)::int as value from ${weekly}`), 0);
await db.exec(optIn);
assert.equal(await value(`select count(*)::int as value from ${weekly}`), 2);
await role('anon');
await assert.rejects(db.exec(`select * from ${weekly}`), {code:'42501'});
await role('postgres');
console.log('PASS: office scheduling is opt-in; weekly assignments are office- and role-scoped');

const worker = cappedUser(2);
const updateId = '88000000-0000-4000-8000-000000000001';
const enableChat = `insert into public.office_daily_updates_enabled values ('${capped}')`;
const post = `insert into public.office_daily_updates(organization_id,request_id,body)
  values ('${capped}','${updateId}','  Finished inventory  ')`;
const options = 'select * from public.office_work_options';
const daily = 'select * from public.office_daily_updates';
const localDay = `(select office_today from public.office_work_options where office_id='${capped}')`;
const ask = `insert into public.office_day_leave(organization_id,leave_day) values ('${capped}',${localDay})`;
const decide = `update public.office_day_leave set decision='approved' where organization_id='${capped}' and user_id='${worker}' returning decision`;
const status = `select status as value from public.office_today_schedule where user_id='${worker}'`;
const setShift = (time) => `select public.set_weekly_start('${capped}','${worker}',extract(isodow from ${localDay})::int,'${time}',10)`;
await role('authenticated',worker);
await assert.rejects(db.exec(enableChat), {code:'42501'});
await assert.rejects(db.exec(post), {code:'42501'});
await role('authenticated',cappedOwner);
assert.equal((await db.query(options)).rows[0].daily_updates,false);
await db.exec(enableChat);
await db.exec(setShift('09:00'));
await assert.rejects(db.exec(setShift('24:00')), {code:'23514'});
assert.equal(await value(status),'Expected');
await role('authenticated',worker);
await db.exec(post);
const message=(await db.query(daily)).rows[0];
assert.equal(message.body,'Finished inventory');
assert.equal(message.author_id,worker);
assert.ok(message.author_name);
await assert.rejects(db.exec(post), {code:'23505'});
await assert.rejects(db.exec(setShift('08:00')), {code:'42501'});
await db.exec(ask);
assert.equal((await db.query(decide)).rows.length,0);
await role('authenticated',cappedOwner);
assert.equal((await db.query(decide)).rows.length,1);
assert.equal((await db.query(decide)).rows.length,0);
assert.equal(await value(status),'Excused');
await role('authenticated',other);
assert.equal((await db.query(daily)).rows.length,0);
assert.equal((await db.query('select * from public.office_day_leave')).rows.length,0);
await assert.rejects(db.exec(post));
await role('postgres');
const officeDay = `(now() at time zone 'Asia/Karachi')::date`;
await db.exec(`insert into public.check_ins(organization_id,user_id,employee_code,request_id,received_at,captured_at,company_day,device_model)
  values ('${capped}','${worker}','CAP2',gen_random_uuid(),(${officeDay}+time '09:10:01') at time zone 'Asia/Karachi',now(),${officeDay},'Fixture')`);
await role('authenticated',cappedOwner);
assert.equal(await value(status),'Late');
await db.exec(setShift('10:00'));
assert.equal(await value(status),'Late','schedule edits do not rewrite a check-in');
await db.exec(`delete from public.office_scheduling where organization_id='${capped}'`);
assert.equal((await db.query('select * from public.office_today_schedule')).rows.length,0);
assert.equal((await db.query(daily)).rows.length,1);
await db.exec(`delete from public.office_daily_updates_enabled where organization_id='${capped}'`);
assert.equal((await db.query(daily)).rows.length,0);
await role('anon');
await assert.rejects(db.exec(daily), {code:'42501'});
await role('postgres');
console.log('PASS: independent office modules, private updates, leave decisions and stable lateness');

await db.exec('begin');
const fenceRequest = 'ac000000-0000-4000-8000-000000000001';
async function fenceDenied(sql, expected) {
  await db.exec('savepoint expected_fence_rejection');
  try {
    await assert.rejects(db.exec(sql), expected);
  } finally {
    await db.exec('rollback to savepoint expected_fence_rejection; release savepoint expected_fence_rejection');
  }
}
const fencePhoto = `${capped}/${worker}/${fenceRequest}`;
const fenceRead = `select public.office_geofence('${capped}') as value`;
const fenceWrite = (lat, lng, radius) => `select public.office_geofence('${capped}',true,${lat},${lng},${radius}) as value`;
const fencedClaim = (lng, accuracy) => `select public.claim_submission('${capped}','${worker}','${fenceRequest}',0,${lng},${accuracy}) as value`;
const fencedFinalize = `select public.finalize_check_in('${capped}','${worker}','${fenceRequest}',
  now(),'Fixture','${fencePhoto}',0,0.001,20,'${installation}','android') as value`;
await role('authenticated', cappedOwner);
assert.equal(await value(fenceRead), null, 'offices are unchanged by default');
await fenceDenied(fenceWrite(91,0,150), /invalid_office_geofence/);
await fenceDenied(fenceWrite(0,0,0), /invalid_office_geofence/);
assert.deepEqual(await value(fenceWrite(0,0,150)), {latitude:0, longitude:0, radius_meters:150});
await fenceDenied(fencedClaim(0,20), {code:'42501'});
await role('authenticated', worker);
await fenceDenied(fenceRead, {code:'42501'});
await fenceDenied(fenceWrite(0,0,5000), {code:'42501'});
await role('authenticated', other);
await fenceDenied(fenceRead, {code:'42501'});
await role('postgres');
await db.exec(`insert into storage.objects(bucket_id,name) values ('attendance-evidence','${fencePhoto}')`);
await role('service_role');
await fenceDenied(fencedClaim(0.01,10), /outside_office_area/);
await fenceDenied(fencedClaim(0.0013,10), /office_location_uncertain/);
await fenceDenied(fencedClaim(0,0), /office_location_uncertain/);
assert.equal(await value(fencedClaim(0.001,20)), true, 'a failed preflight does not keep a lease');
await role('authenticated', cappedOwner);
await db.exec(fenceWrite(0,0,50));
await role('service_role');
await fenceDenied(fencedFinalize, /outside_office_area/);
assert.equal(await value(`select count(*)::int as value from public.check_ins where request_id='${fenceRequest}'`),0);
await role('authenticated', cappedOwner);
assert.equal(await value(fenceWrite('null','null','null')),null);
await role('service_role');
const fencedSaved = await value(fencedFinalize);
assert.ok(fencedSaved.id, 'turning it off restores the original check-in flow');
await role('authenticated', cappedOwner);
await db.exec(fenceWrite(0,0,25));
await role('service_role');
assert.equal((await value(fencedFinalize)).id, fencedSaved.id, 'saved check-ins stay idempotent');
await role('postgres');
await db.exec('rollback');
console.log('PASS: owner-only geofencing, accuracy boundary, preflight rollback, and save-time enforcement');

const firstOwner = '23000000-0000-4000-8000-000000000001';
const unverified = '23000000-0000-4000-8000-000000000002';
const createFirst = "select public.create_first_office(' Small Office ', ' Sam Owner ') as value";
const firstAvailable = 'select public.first_office_available() as value';
const reserveSignup = (email, token) =>
  `select public.reserve_self_serve_signup('${email}', '${token}') as value`;
await db.exec(`insert into auth.users (id,email,email_confirmed_at) values
  ('${firstOwner}','first@example.invalid',now()), ('${unverified}','unconfirmed@example.invalid',null)`);
await role('authenticated', firstOwner);
assert.equal(await value(firstAvailable), false, 'onboarding starts disabled');
await assert.rejects(db.exec(createFirst), /first_office_unavailable/);
await denied(reserveSignup('first@example.invalid', 'test-token'));
await role('service_role');
assert.equal(await value(reserveSignup('first@example.invalid', 'test-token')), 'signup_unavailable');
await db.exec('reset role');
await db.exec('update attendance_internal.self_serve_settings set enabled = true');
await role('anon');
await denied(createFirst);
await role('authenticated', unverified);
assert.equal(await value(firstAvailable), false);
await assert.rejects(db.exec(createFirst), /first_office_unavailable/);
await role('authenticated', employee);
assert.equal(await value(firstAvailable), false, 'existing membership cannot use first-office setup');
await role('authenticated', firstOwner);
assert.equal(await value(firstAvailable), true);
assert.equal((await value("select public.create_first_office(null, 'Sam') as value")).code, 'invalid_input');
assert.equal((await value(createFirst)).code, 'first_office_rate_limited');
await db.exec('reset role');
await db.exec("update attendance_internal.first_office_attempts set attempted_at = now() - interval '2 minutes'");
await role('authenticated', firstOwner);
const firstContext = await value(createFirst);
assert.equal(firstContext.role, 'admin');
assert.equal(firstContext.name, 'Sam Owner');
assert.equal(firstContext.officeName, 'Small Office');
assert.equal((await value('select public.resolve_office_context() as value')).organizationId, firstContext.organizationId);
assert.equal(await planFor(firstContext.organizationId), 'free');
assert.equal(await value(firstAvailable), false);
await assert.rejects(db.exec(createFirst), /first_office_unavailable/);
await assert.rejects(db.exec("select public.create_office('Second office')"), /office_count_limit/);
await role('service_role');
assert.equal(await value(reserveSignup('test@example.invalid', 'test-token')), 'reserved');
assert.equal(await value(reserveSignup('different@example.invalid', 'test-token')), 'captcha_required');
assert.equal(await value(reserveSignup('TEST@example.invalid', 'different-token')), 'signup_rate_limited');
for (let i = 1; i < 10; i++) {
  assert.equal(await value(reserveSignup(`pilot-${i}@example.invalid`, `token-${i}`)), 'reserved');
}
assert.equal(await value(reserveSignup('overflow@example.invalid', 'overflow-token')), 'signup_rate_limited');
await db.exec('reset role');
await db.exec("update attendance_internal.signup_requests set requested_at = now() - interval '61 minutes'");
await role('service_role');
assert.equal(await value(reserveSignup('test@example.invalid', 'fresh-token')), 'reserved');
await db.exec('reset role');
await db.exec('update attendance_internal.self_serve_settings set enabled = false');
console.log('PASS: gated first-office enrollment, verification, owner scope, Free limits, and signup rate limits');

// The normal migration sweep tested an installation without the hosted helper.
const hardening = migrations.find((name) => name.endsWith('_restrict_rls_event_trigger_execute.sql'));
const hardeningSql = await readFile(new URL(`../supabase/migrations/${hardening}`, import.meta.url), 'utf8');
await db.exec(`create function public.rls_auto_enable() returns integer language sql as 'select 1'`);
await assert.rejects(db.exec(hardeningSql), /Unexpected public\.rls_auto_enable/);
assert.equal(await value("select has_function_privilege('anon', 'public.rls_auto_enable()', 'EXECUTE') as value"), true);
await db.exec(`
  drop function public.rls_auto_enable();
  create function public.rls_auto_enable() returns event_trigger
  language plpgsql security definer set search_path = '' as $$
  declare ddl record;
  begin
    for ddl in select * from pg_catalog.pg_event_trigger_ddl_commands() loop
      if ddl.schema_name = 'public' and ddl.object_type = 'table' then
        execute pg_catalog.format('alter table %s enable row level security', ddl.objid::regclass);
      end if;
    end loop;
  end;
  $$;
  create event trigger fixture_auto_enable_rls on ddl_command_end
    when tag in ('CREATE TABLE') execute function public.rls_auto_enable();
  grant execute on function public.rls_auto_enable() to anon, authenticated, service_role;
  grant create on schema public to authenticated;
`);
const applicationGrants = () => db.query(`
  select p.oid::regprocedure::text as signature,
    has_function_privilege('anon', p.oid, 'EXECUTE') as anon,
    has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated,
    has_function_privilege('service_role', p.oid, 'EXECUTE') as service
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname <> 'rls_auto_enable'
  order by signature
`).then(({ rows }) => rows);
const originalGrants = await applicationGrants();
await db.exec(hardeningSql);
await db.exec(hardeningSql);
const helper = await db.query(`
  select has_function_privilege('anon', p.oid, 'EXECUTE') as anon,
    has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated,
    has_function_privilege('service_role', p.oid, 'EXECUTE') as service,
    e.evtenabled as enabled
  from pg_proc p join pg_event_trigger e on e.evtfoid = p.oid
  where p.oid = 'public.rls_auto_enable()'::regprocedure
`);
assert.deepEqual(helper.rows, [{ anon: false, authenticated: false, service: true, enabled: 'O' }]);
assert.deepEqual(await applicationGrants(), originalGrants, 'all application function grants stay the same');
// This fixture can create a table as a role with no direct helper grant.
await role('authenticated', employee);
await db.exec('create table public.phase0_rls_probe(id integer)');
assert.equal(await value("select relrowsecurity as value from pg_class where oid = 'public.phase0_rls_probe'::regclass"), true);
await db.exec('reset role');
const snapshot = await db.dumpDataDir();
await db.close();
const restored = new PGlite({ loadDataDir: snapshot });
const scratch = await mkdtemp(join(tmpdir(), 'attendance-restore-fixture-'));
const originalObject = join(scratch, 'sample-evidence.png');
const backedUpObject = join(scratch, 'sample-evidence-backup.png');
const restoredObject = join(scratch, 'sample-evidence-restored.png');
try {
  const record = await restored.query(`
    select c.id, e.photo_path, b.public as bucket_public
    from public.check_ins c
    join public.attendance_evidence e on e.check_in_id = c.id
    join storage.objects o on o.name = e.photo_path and o.bucket_id = 'attendance-evidence'
    join storage.buckets b on b.id = o.bucket_id
    where c.id = $1
  `, [before.id]);
  assert.deepEqual(record.rows, [{
    id: before.id,
    photo_path: `${company}/${employee}/${request}`,
    bucket_public: false,
  }]);
  const sample = Buffer.from(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jFd0AAAAASUVORK5CYII=',
    'base64',
  );
  await writeFile(originalObject, sample);
  await copyFile(originalObject, backedUpObject);
  await unlink(originalObject);
  await assert.rejects(readFile(restoredObject), { code: 'ENOENT' });
  await copyFile(backedUpObject, restoredObject);
  assert.deepEqual(await readFile(restoredObject), sample);
} finally {
  await restored.close();
  for (const file of [originalObject, backedUpObject, restoredObject]) {
    await unlink(file).catch((error) => {
      if (error.code !== 'ENOENT') throw error;
    });
  }
  await rmdir(scratch);
}
console.log('PASS: office authorization, evidence isolation, invitation acceptance, employee removal and re-invite, preserved check-ins, scoped leases, check-in activity, logos, retention, last-admin protection, and event-trigger grants');
console.log('PASS: disposable database restore and separate synthetic evidence file restore');

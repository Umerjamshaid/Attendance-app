begin;
set local lock_timeout = '5s';

-- Only a trusted registration service may write verified, opted-in endpoints.
-- Replace the registration (new id) on sign-out, account or token change.
create table attendance_internal.admin_push_devices (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  user_id uuid not null,
  provider text not null check (provider in ('fcm','apns')),
  token text not null check (length(btrim(token)) between 1 and 4096),
  unique (provider, token),
  foreign key (organization_id,user_id)
    references public.memberships(organization_id,user_id) on delete cascade
);

create table attendance_internal.admin_push_outbox (
  device_id uuid not null references attendance_internal.admin_push_devices on delete cascade,
  check_in_id uuid not null references public.check_ins on delete cascade,
  expires_at timestamptz not null,
  primary key (device_id, check_in_id)
);
create index admin_push_expiry on attendance_internal.admin_push_outbox(expires_at);

alter table attendance_internal.admin_push_devices enable row level security;
alter table attendance_internal.admin_push_outbox enable row level security;

create view attendance_internal.active_admin_push_devices as
  select d.* from attendance_internal.admin_push_devices d
  join public.memberships m using (organization_id, user_id)
  join public.user_office_preferences p on p.user_id = d.user_id
    and p.active_organization_id = d.organization_id
  where m.active and m.role = 'admin';

-- Recheck the recipient at delivery, not just when the employee checks in.
create view attendance_internal.pending_admin_push as
  select q.device_id, q.check_in_id, d.provider, d.token
  from attendance_internal.admin_push_outbox q
  join attendance_internal.active_admin_push_devices d on d.id = q.device_id
  join public.check_ins c on c.id = q.check_in_id
    and c.organization_id = d.organization_id and c.user_id <> d.user_id
  where q.expires_at > now();

revoke all on attendance_internal.admin_push_devices,
  attendance_internal.admin_push_outbox, attendance_internal.active_admin_push_devices,
  attendance_internal.pending_admin_push from public, anon, authenticated, service_role;

create function attendance_internal.enqueue_admin_push() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into attendance_internal.admin_push_outbox(device_id, check_in_id, expires_at)
    select d.id, new.id, now() + interval '15 minutes'
    from attendance_internal.active_admin_push_devices d
    where d.organization_id = new.organization_id and d.user_id <> new.user_id
    on conflict do nothing;
  return new;
exception when others then
  raise warning 'Admin push enqueue failed (SQLSTATE %)', sqlstate;
  return new;
end;
$$;
revoke all on function attendance_internal.enqueue_admin_push()
  from public, anon, authenticated, service_role;
create trigger attendance_admin_push after insert on public.check_ins
  for each row execute function attendance_internal.enqueue_admin_push();
commit;

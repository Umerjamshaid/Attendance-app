begin;
set local lock_timeout = '5s';

create table public.office_daily_updates_enabled (
  organization_id uuid primary key references public.organizations(id) on delete cascade
);
alter table public.office_daily_updates_enabled enable row level security;
revoke all on public.office_daily_updates_enabled from public, anon, authenticated;
grant select, insert, delete on public.office_daily_updates_enabled to authenticated;
create policy updates_module_read on public.office_daily_updates_enabled for select to authenticated using (
  organization_id = (select public.active_office_id())
);
create policy updates_module_owner on public.office_daily_updates_enabled for all to authenticated using (
  organization_id = (select public.active_office_id()) and public.is_company_admin(organization_id)
  and exists (select 1 from public.organizations o where o.id=organization_id and o.created_by=(select auth.uid()))
) with check (
  organization_id = (select public.active_office_id()) and public.is_company_admin(organization_id)
  and exists (select 1 from public.organizations o where o.id=organization_id and o.created_by=(select auth.uid()))
);

create table public.office_daily_updates (
  organization_id uuid not null, author_id uuid not null default auth.uid(),
  request_id uuid not null, posted_at timestamptz not null default now(),
  author_name text not null, body text not null check (length(btrim(body)) between 1 and 2000),
  primary key (organization_id,author_id,request_id),
  foreign key (organization_id,author_id) references public.memberships(organization_id,user_id)
);
create index office_updates_newest on public.office_daily_updates(organization_id,posted_at desc,request_id);
alter table public.office_daily_updates enable row level security;
revoke all on public.office_daily_updates from public, anon, authenticated;
grant select, insert(organization_id, request_id, body) on public.office_daily_updates to authenticated;
create policy updates_read on public.office_daily_updates for select to authenticated using (
  exists(select 1 from public.office_daily_updates_enabled e where e.organization_id=office_daily_updates.organization_id)
);
create policy updates_post on public.office_daily_updates for insert to authenticated with check (
  author_id=(select auth.uid()) and
  exists(select 1 from public.office_daily_updates_enabled e where e.organization_id=office_daily_updates.organization_id)
);
create function attendance_internal.label_daily_update() returns trigger language plpgsql security invoker set search_path='' as $$
begin
  select coalesce(nullif(p.name,''),m.employee_code) into new.author_name from public.memberships m
    left join public.profiles p on p.user_id=m.user_id
    where m.organization_id=new.organization_id and m.user_id=new.author_id and m.active;
  new.body := btrim(new.body);
  return new;
end $$;
revoke all on function attendance_internal.label_daily_update() from public, anon, authenticated;
create trigger label_daily_update before insert on public.office_daily_updates
  for each row execute function attendance_internal.label_daily_update();
do $$ begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime') then
    alter publication supabase_realtime add table public.office_daily_updates;
  end if;
end $$;

create view public.office_work_options with (security_invoker=true) as
select o.id as office_id, o.created_by=(select auth.uid()) and public.is_company_admin(o.id) as owner,
  (now() at time zone o.timezone)::date as office_today,
  exists(select 1 from public.office_scheduling s where s.organization_id=o.id) as scheduling,
  exists(select 1 from public.office_daily_updates_enabled e where e.organization_id=o.id) as daily_updates
from public.organizations o where o.id=(select public.active_office_id());
revoke all on public.office_work_options from public, anon, authenticated;
grant select on public.office_work_options to authenticated;

create table public.office_day_leave (
  organization_id uuid not null, user_id uuid not null default auth.uid(), leave_day date not null,
  decision text not null default 'pending' check(decision in ('pending','approved','declined')),
  primary key(organization_id,user_id,leave_day),
  foreign key(organization_id,user_id) references public.memberships(organization_id,user_id)
);
alter table public.office_day_leave enable row level security;
revoke all on public.office_day_leave from public, anon, authenticated;
grant select, insert(organization_id,leave_day), update(decision) on public.office_day_leave to authenticated;
create policy leave_read on public.office_day_leave for select to authenticated using (
  exists(select 1 from public.office_scheduling s where s.organization_id=office_day_leave.organization_id)
  and (user_id=(select auth.uid()) or public.is_company_admin(organization_id))
);
create policy leave_request on public.office_day_leave for insert to authenticated with check (
  user_id=(select auth.uid()) and exists(select 1 from public.office_work_options w
    where w.office_id=organization_id and w.scheduling and isfinite(leave_day) and leave_day>=w.office_today)
);
create policy leave_review on public.office_day_leave for update to authenticated using (
  decision='pending' and user_id<>(select auth.uid()) and public.is_company_admin(organization_id)
  and exists(select 1 from public.office_scheduling s where s.organization_id=office_day_leave.organization_id)
) with check (decision in ('approved','declined') and user_id<>(select auth.uid()) and public.is_company_admin(organization_id));

-- Keep the schedule in force at check-in. Later edits cannot change historical punctuality.
alter table public.check_ins add column scheduled_deadline timestamptz;
create function attendance_internal.snapshot_shift_deadline() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  select ((new.company_day+w.starts_at) at time zone o.timezone) + make_interval(mins=>w.grace_minutes)
    into new.scheduled_deadline
    from public.office_scheduling s join public.organizations o on o.id=s.organization_id
    join public.office_weekly_starts w using(organization_id)
    where s.organization_id=new.organization_id and w.user_id=new.user_id
      and w.iso_weekday=extract(isodow from new.company_day);
  return new;
end $$;
revoke all on function attendance_internal.snapshot_shift_deadline() from public, anon, authenticated;
create trigger check_in_shift_deadline before insert on public.check_ins
  for each row execute function attendance_internal.snapshot_shift_deadline();

create view public.office_today_schedule with (security_invoker=true) as
select m.organization_id,m.user_id,coalesce(nullif(p.name,''),m.employee_code) as name,
  case when c.id is not null then case when c.scheduled_deadline is null then 'Checked in'
    when c.received_at>c.scheduled_deadline then 'Late' else 'On time' end
    when w.user_id is null then 'Not scheduled' when l.decision='approved' then 'Excused'
    else 'Expected' end as status
from public.office_work_options opt join public.memberships m on m.organization_id=opt.office_id and m.active
left join public.profiles p on p.user_id=m.user_id
left join public.office_weekly_starts w on w.organization_id=m.organization_id and w.user_id=m.user_id
  and w.iso_weekday=extract(isodow from opt.office_today)
left join public.office_day_leave l on l.organization_id=m.organization_id and l.user_id=m.user_id and l.leave_day=opt.office_today
left join lateral (select id,received_at,scheduled_deadline from public.check_ins
  where organization_id=m.organization_id and user_id=m.user_id and company_day=opt.office_today
  order by received_at,id limit 1) c on true
where opt.scheduling;
revoke all on public.office_today_schedule from public, anon, authenticated;
grant select on public.office_today_schedule to authenticated;
commit;

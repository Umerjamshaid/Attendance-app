begin;
set local lock_timeout = '5s';

-- Presence of a row opts one office into scheduling. No changes to plans or check-in.
create table public.office_scheduling (
  organization_id uuid primary key references public.organizations(id) on delete cascade
);
alter table public.office_scheduling enable row level security;
revoke all on public.office_scheduling from public, anon, authenticated;
grant select, insert, delete on public.office_scheduling to authenticated;
create policy scheduling_read on public.office_scheduling for select to authenticated using (
  organization_id = (select public.active_office_id()) and public.is_company_member(organization_id)
);
create policy scheduling_enable on public.office_scheduling for insert to authenticated with check (
  organization_id = (select public.active_office_id()) and public.is_company_admin(organization_id)
  and exists (select 1 from public.organizations o where o.id = organization_id and o.created_by = (select auth.uid()))
);
create policy scheduling_disable on public.office_scheduling for delete to authenticated using (
  organization_id = (select public.active_office_id()) and public.is_company_admin(organization_id)
  and exists (select 1 from public.organizations o where o.id = organization_id and o.created_by = (select auth.uid()))
);

-- Local wall time, not a UTC offset: a weekly start follows the office's time zone.
create table public.office_weekly_starts (
  organization_id uuid not null,
  user_id uuid not null,
  iso_weekday smallint not null check (iso_weekday between 1 and 7),
  starts_at time not null check (starts_at < time '24:00'),
  grace_minutes smallint not null check (grace_minutes between 0 and 1439),
  primary key (organization_id, user_id, iso_weekday),
  foreign key (organization_id, user_id) references public.memberships(organization_id, user_id) on delete cascade
);
alter table public.office_weekly_starts enable row level security;
revoke all on public.office_weekly_starts from public, anon, authenticated;
grant select, insert, delete, update(starts_at, grace_minutes) on public.office_weekly_starts to authenticated;

-- The opt-in table's read policy also checks active membership and selected office.
create policy weekly_starts_read on public.office_weekly_starts for select to authenticated using (
  exists (select 1 from public.office_scheduling s where s.organization_id = office_weekly_starts.organization_id)
  and (user_id = (select auth.uid()) or public.is_company_admin(organization_id))
);
create policy weekly_starts_manage on public.office_weekly_starts for all to authenticated using (
  public.is_company_admin(organization_id)
  and exists (select 1 from public.office_scheduling s where s.organization_id = office_weekly_starts.organization_id)
) with check (
  public.is_company_admin(organization_id)
  and exists (select 1 from public.office_scheduling s where s.organization_id = office_weekly_starts.organization_id)
  and exists (select 1 from public.memberships m where m.organization_id = office_weekly_starts.organization_id
    and m.user_id = office_weekly_starts.user_id and m.active)
);
commit;

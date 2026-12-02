begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create table public.plans (
  code text primary key check (code ~ '^[a-z][a-z0-9_]{0,31}$'),
  name text not null,
  max_offices_per_owner integer check (max_offices_per_owner > 0),
  max_employees integer check (max_employees > 0),
  max_admins integer check (max_admins > 0),
  evidence_retention_days integer not null check (evidence_retention_days > 0),
  feature_flags jsonb not null default '{}'::jsonb
    check (jsonb_typeof(feature_flags) = 'object')
);

create table public.organization_subscriptions (
  organization_id uuid primary key references public.organizations(id) on delete cascade,
  plan_code text not null references public.plans(code),
  status text not null check (status in ('active', 'trialing', 'past_due', 'canceled')),
  current_period_end timestamptz,
  billing_provider text,
  provider_customer_id text,
  provider_subscription_id text
);
create index organization_subscriptions_plan_idx on public.organization_subscriptions(plan_code);
create unique index organization_subscriptions_provider_idx
  on public.organization_subscriptions(billing_provider, provider_subscription_id)
  where billing_provider is not null and provider_subscription_id is not null;

insert into public.plans
  (code, name, max_offices_per_owner, max_employees, max_admins, evidence_retention_days)
values
  ('grandfathered', 'Grandfathered', null, null, null, 90),
  ('free', 'Free', 1, 5, 1, 30);

alter table public.plans enable row level security;
alter table public.organization_subscriptions enable row level security;
revoke all on public.plans, public.organization_subscriptions from public, anon, authenticated, service_role;
grant select on public.plans to authenticated;
grant select (organization_id, plan_code, status, current_period_end)
  on public.organization_subscriptions to authenticated;
grant select, insert, update on public.plans, public.organization_subscriptions to service_role;

create policy office_owner_reads_subscription on public.organization_subscriptions
  for select to authenticated using (
    exists (
      select 1 from public.organizations o
      where o.id = organization_subscriptions.organization_id and o.created_by = (select auth.uid())
        and (select public.is_company_admin(o.id))
    )
  );
create policy office_owner_reads_assigned_plan on public.plans
  for select to authenticated using (
    exists (select 1 from public.organization_subscriptions s where s.plan_code = plans.code)
  );

create function attendance_internal.assign_legacy_office_plan() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.organization_subscriptions (organization_id, plan_code, status)
  values (new.id, 'grandfathered', 'active');
  return new;
end;
$$;
revoke all on function attendance_internal.assign_legacy_office_plan()
  from public, anon, authenticated, service_role;

-- Install the trigger before backfilling so a concurrent office insert cannot be missed.
create trigger attendance_assign_legacy_office_plan
after insert on public.organizations for each row
execute function attendance_internal.assign_legacy_office_plan();

insert into public.organization_subscriptions (organization_id, plan_code, status)
select id, 'grandfathered', 'active' from public.organizations
on conflict (organization_id) do nothing;

-- The private helper can count office objects without giving the owner raw Storage access.
create function attendance_internal.office_usage_for_owner(p_organization_id uuid)
returns table (active_employees bigint, active_admins bigint, storage_bytes bigint)
language sql stable security definer set search_path = '' as $$
  select
    (select count(*) from public.memberships m
      where m.organization_id = o.id and m.active and m.role = 'employee'),
    (select count(*) from public.memberships m
      where m.organization_id = o.id and m.active and m.role = 'admin'),
    (select coalesce(sum(case
        when obj.metadata->>'size' ~ '^[0-9]{1,15}$' then (obj.metadata->>'size')::bigint
        else 0
      end), 0)::bigint
      from storage.objects obj
      where obj.bucket_id in ('attendance-evidence', 'office-logos')
        and obj.name like o.id::text || '/%')
  from public.organizations o
  where o.id = p_organization_id and o.created_by = (select auth.uid())
    and (select public.is_company_admin(o.id));
$$;
revoke all on function attendance_internal.office_usage_for_owner(uuid)
  from public, anon, authenticated, service_role;
grant execute on function attendance_internal.office_usage_for_owner(uuid) to authenticated;

create view public.organization_usage with (security_invoker = true) as
  select s.organization_id, u.active_employees, u.active_admins, u.storage_bytes
  from public.organization_subscriptions s
  cross join lateral attendance_internal.office_usage_for_owner(s.organization_id) u;
revoke all on public.organization_usage from public, anon, authenticated, service_role;
grant select on public.organization_usage to authenticated;

commit;

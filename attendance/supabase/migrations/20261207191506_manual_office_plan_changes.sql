begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- Keep the trail even if an office or plan is removed later.
create table attendance_internal.office_plan_changes (
  id bigint generated always as identity primary key,
  organization_id uuid not null,
  previous_plan_code text not null,
  new_plan_code text not null check (new_plan_code <> previous_plan_code),
  reason text not null check (char_length(reason) <= 300 and reason ~ '[^[:space:]]'),
  changed_by name not null default session_user,
  changed_at timestamptz not null default clock_timestamp()
);
create index office_plan_changes_office_idx
  on attendance_internal.office_plan_changes (organization_id, id desc);
alter table attendance_internal.office_plan_changes enable row level security;
revoke all on attendance_internal.office_plan_changes
  from public, anon, authenticated, service_role;

create function attendance_internal.set_office_plan_manually(
  p_office uuid, p_expected_plan text, p_new_plan text, p_reason text
) returns boolean
language plpgsql security invoker set search_path = '' as $$
declare
  v_owner uuid;
  v_subscription public.organization_subscriptions%rowtype;
  v_reason text := btrim(p_reason);
begin
  if v_reason is null or v_reason !~ '[^[:space:]]' or char_length(v_reason) > 300 then
    raise exception 'office_plan_change_reason_required';
  end if;
  if p_expected_plan is null then raise exception 'office_plan_change_conflict'; end if;

  select created_by into v_owner from public.organizations where id = p_office for share;
  if not found then raise exception 'office_plan_unavailable'; end if;
  if v_owner is not null then
    -- Match the office creation lock before changing the owner's allowance.
    insert into attendance_internal.office_owner_capacity_writes (owner_id)
    values (v_owner)
    on conflict (owner_id) do update set owner_id = excluded.owner_id;
  end if;

  -- Seat increases also serialize on the subscription row.
  select * into v_subscription from public.organization_subscriptions
    where organization_id = p_office for update;
  if not found then raise exception 'office_plan_unavailable'; end if;
  if v_subscription.billing_provider is not null
    or v_subscription.provider_customer_id is not null
    or v_subscription.provider_subscription_id is not null then
    raise exception 'office_plan_managed_by_provider';
  end if;
  if v_subscription.plan_code = p_new_plan then return false; end if;
  if v_subscription.plan_code <> p_expected_plan then
    raise exception 'office_plan_change_conflict';
  end if;
  if not exists (select 1 from public.plans where code = p_new_plan) then
    raise exception 'office_plan_unknown';
  end if;

  update public.organization_subscriptions set plan_code = p_new_plan
    where organization_id = p_office;
  insert into attendance_internal.office_plan_changes
    (organization_id, previous_plan_code, new_plan_code, reason)
    values (p_office, v_subscription.plan_code, p_new_plan, v_reason);
  return true;
end;
$$;
revoke all on function attendance_internal.set_office_plan_manually(uuid, text, text, text)
  from public, anon, authenticated, service_role;

commit;

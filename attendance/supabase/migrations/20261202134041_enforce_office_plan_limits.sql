begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create function attendance_internal.assert_seat_capacity(
  p_office uuid, p_role text, p_additional integer
) returns void language plpgsql security definer set search_path = '' as $$
declare v_cap integer;
begin
  select case when p_role = 'admin' then p.max_admins else p.max_employees end
    into v_cap
    from public.organization_subscriptions s join public.plans p on p.code = s.plan_code
    where s.organization_id = p_office;
  if not found then raise exception 'office_plan_unavailable'; end if;
  if v_cap is not null and p_additional + (
    select count(*) from public.memberships m
    where m.organization_id = p_office and m.active and m.role = p_role
  ) > v_cap then
    if p_role = 'admin' then raise exception 'office_admin_limit'; end if;
    raise exception 'office_employee_limit';
  end if;
end;
$$;
revoke all on function attendance_internal.assert_seat_capacity(uuid,text,integer)
  from public, anon, authenticated, service_role;

create function attendance_internal.check_membership_capacity() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not new.active then return new; end if;
  if tg_op = 'UPDATE' and old.active and old.role = new.role
    and old.organization_id = new.organization_id then return new; end if;

  -- Serialize seat increases, including at stronger transaction isolation.
  update public.organization_subscriptions s set plan_code = s.plan_code
    where s.organization_id = new.organization_id;
  perform attendance_internal.assert_seat_capacity(new.organization_id, new.role, 0);
  return new;
end;
$$;
revoke all on function attendance_internal.check_membership_capacity()
  from public, anon, authenticated, service_role;
create trigger attendance_check_membership_capacity
after insert or update of active, role, organization_id on public.memberships
for each row execute function attendance_internal.check_membership_capacity();

create function public.assert_office_invite_capacity(p_organization uuid) returns void
language sql security definer set search_path = '' as $$
  select attendance_internal.assert_seat_capacity(p_organization, 'employee', 1);
$$;
revoke all on function public.assert_office_invite_capacity(uuid) from public, anon, authenticated, service_role;
grant execute on function public.assert_office_invite_capacity(uuid) to service_role;

create function attendance_internal.check_invite_capacity() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform attendance_internal.assert_seat_capacity(new.organization_id, 'employee', 1);
  return new;
end;
$$;
revoke all on function attendance_internal.check_invite_capacity()
  from public, anon, authenticated, service_role;
create trigger attendance_check_email_invite_capacity
before insert on public.employee_invitations
for each row execute function attendance_internal.check_invite_capacity();
create trigger attendance_check_office_code_capacity
before insert on public.office_invite_codes
for each row execute function attendance_internal.check_invite_capacity();

-- A per-owner row serializes concurrent creation without locking Auth rows.
create table attendance_internal.office_owner_capacity_writes (
  owner_id uuid primary key references auth.users(id) on delete cascade
);
alter table attendance_internal.office_owner_capacity_writes enable row level security;
revoke all on attendance_internal.office_owner_capacity_writes
  from public, anon, authenticated, service_role;
create function attendance_internal.check_office_owner_capacity() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_cap integer;
begin
  if new.created_by is null then return new; end if;
  insert into attendance_internal.office_owner_capacity_writes (owner_id)
  values (new.created_by)
  on conflict (owner_id) do update set owner_id = excluded.owner_id;

  select min(p.max_offices_per_owner) into v_cap
  from public.organizations o
  join public.organization_subscriptions s on s.organization_id = o.id
  join public.plans p on p.code = s.plan_code
  where o.created_by = new.created_by;
  if v_cap is not null and (
    select count(*) from public.organizations o where o.created_by = new.created_by
  ) > v_cap then raise exception 'office_count_limit'; end if;
  return new;
end;
$$;
revoke all on function attendance_internal.check_office_owner_capacity()
  from public, anon, authenticated, service_role;
create trigger attendance_check_owner_office_capacity
after insert on public.organizations
for each row execute function attendance_internal.check_office_owner_capacity();

create function attendance_internal.check_check_in_subscription() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_status text; v_period_end timestamptz;
begin
  select s.status, s.current_period_end into v_status, v_period_end
    from public.organization_subscriptions s where s.organization_id = new.organization_id for share;
  if not found then raise exception 'office_plan_unavailable'; end if;
  if v_status in ('active', 'trialing') or (
    v_status = 'past_due' and v_period_end is not null
      and now() < v_period_end + interval '168 hours'
  ) then return new; end if;
  raise exception 'office_subscription_inactive';
end;
$$;
revoke all on function attendance_internal.check_check_in_subscription()
  from public, anon, authenticated, service_role;
create trigger attendance_check_submission_subscription
before insert on public.submission_attempts
for each row execute function attendance_internal.check_check_in_subscription();
create trigger attendance_check_check_in_subscription
after insert on public.check_ins
for each row execute function attendance_internal.check_check_in_subscription();

-- Save the deadline once. A later plan change does not purge existing evidence.
alter table public.attendance_evidence alter column expires_at drop default;
create function attendance_internal.set_office_evidence_expiry() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_expiry timestamptz;
begin
  select c.received_at + p.evidence_retention_days * interval '24 hours' into v_expiry
  from public.check_ins c
  join public.organization_subscriptions s on s.organization_id = c.organization_id
  join public.plans p on p.code = s.plan_code
  where c.id = new.check_in_id and c.organization_id = new.organization_id;
  if not found then raise exception 'office_plan_unavailable'; end if;
  new.expires_at := least(new.expires_at, v_expiry);
  return new;
end;
$$;
revoke all on function attendance_internal.set_office_evidence_expiry()
  from public, anon, authenticated, service_role;
create trigger attendance_set_office_evidence_expiry
before insert on public.attendance_evidence
for each row execute function attendance_internal.set_office_evidence_expiry();

commit;

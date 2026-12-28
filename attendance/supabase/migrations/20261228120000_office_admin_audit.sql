begin;
set local lock_timeout = '5s';

-- Snapshot office-local employee codes only. Do not store row dumps or
-- mutable profile names, invite payloads, coordinates or storage paths.
create table attendance_internal.office_admin_events (
  id bigint generated always as identity primary key,
  organization_id uuid not null references public.organizations(id) on delete cascade,
  occurred_at timestamptz not null default clock_timestamp(),
  actor_code text,
  target_code text,
  action text not null check (action in (
    'role_granted', 'role_revoked', 'access_paused', 'access_restored',
    'employee_removed', 'employee_rejoined', 'office_renamed',
    'logo_changed', 'window_changed'
  ))
);
create index office_admin_events_recent
  on attendance_internal.office_admin_events(organization_id, occurred_at desc, id desc);
alter table attendance_internal.office_admin_events enable row level security;
revoke all on attendance_internal.office_admin_events from public, anon, authenticated, service_role;

create function attendance_internal.record_office_changes() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  office uuid;
  target text;
  events text[];
begin
  if tg_table_name = 'memberships' then
    office := new.organization_id;
    target := new.employee_code;
    events := array[
      case when old.role is distinct from new.role then
        case when new.role = 'admin' then 'role_granted' else 'role_revoked' end end,
      case when old.removed_at is null and new.removed_at is not null then 'employee_removed'
           when old.removed_at is not null and new.removed_at is null then 'employee_rejoined' end
    ];
  else
    office := new.id;
    events := array[
      case when old.name is distinct from new.name then 'office_renamed' end,
      case when old.logo_path is distinct from new.logo_path then 'logo_changed' end,
      case when (old.window_mode, old.start_hour, old.end_hour)
        is distinct from (new.window_mode, new.start_hour, new.end_hour) then 'window_changed' end
    ];
  end if;
  insert into attendance_internal.office_admin_events(organization_id, actor_code, target_code, action)
    select office, m.employee_code, target, e.action
    from unnest(events) as e(action)
    left join public.memberships m on m.organization_id = office and m.user_id = auth.uid()
    where e.action is not null;
  return new;
end;
$$;
revoke all on function attendance_internal.record_office_changes()
  from public, anon, authenticated, service_role;
create trigger audit_office_memberships after update of role, removed_at on public.memberships
  for each row execute function attendance_internal.record_office_changes();
create trigger audit_office_settings after update of name, logo_path, window_mode, start_hour, end_hour
  on public.organizations for each row execute function attendance_internal.record_office_changes();

-- manage-employees uses a service session. Capture its verified p_actor inside
-- the existing RPC, not auth.uid() or a caller-controlled session setting.
create or replace function public.set_employee_active(
  p_actor uuid, p_organization uuid, p_code text, p_active boolean
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_target public.memberships;
  v_actor_code text;
begin
  perform 1 from public.organizations where id = p_organization for update;
  select employee_code into v_actor_code from public.memberships
    where user_id = p_actor and organization_id = p_organization and role = 'admin' and active for share;
  if not found then raise exception 'forbidden'; end if;
  select * into v_target from public.memberships
    where organization_id = p_organization and employee_code = p_code for update;
  if v_target.user_id is null then raise exception 'forbidden'; end if;
  if not p_active and v_target.role = 'admin' and v_target.active and
    (select count(*) from public.memberships where organization_id = p_organization
      and role = 'admin' and active) <= 1 then raise exception 'last_admin'; end if;
  update public.memberships set active = p_active, updated_at = now() where id = v_target.id;
  if v_target.active is distinct from p_active then
    insert into attendance_internal.office_admin_events(organization_id, actor_code, target_code, action)
      values (p_organization, v_actor_code, v_target.employee_code,
        case when p_active then 'access_restored' else 'access_paused' end);
  end if;
end;
$$;
revoke all on function public.set_employee_active(uuid,uuid,text,boolean) from public, anon, authenticated;
grant execute on function public.set_employee_active(uuid,uuid,text,boolean) to service_role;

create function attendance_internal.read_office_admin_log(p_organization uuid)
returns setof jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if p_organization is null or p_organization is distinct from public.active_office_id()
    or public.is_company_admin(p_organization) is not true then
    raise exception 'office_admin_required' using errcode = '42501';
  end if;
  return query
    select jsonb_build_object('action', e.action, 'actor_code', e.actor_code,
      'target_code', e.target_code, 'occurred_at', e.occurred_at, 'office_timezone', o.timezone)
    from attendance_internal.office_admin_events e
    join public.organizations o on o.id = e.organization_id
    where e.organization_id = p_organization
    order by e.occurred_at desc, e.id desc limit 50;
end;
$$;
revoke all on function attendance_internal.read_office_admin_log(uuid)
  from public, anon, authenticated, service_role;
grant execute on function attendance_internal.read_office_admin_log(uuid) to authenticated;

-- Resolve the private helper at definition time without granting schema usage.
create function public.office_admin_log(p_organization uuid)
returns setof jsonb language sql stable security invoker set search_path = ''
begin atomic
  select * from attendance_internal.read_office_admin_log(p_organization);
end;
revoke all on function public.office_admin_log(uuid) from public, anon, authenticated, service_role;
grant execute on function public.office_admin_log(uuid) to authenticated;
commit;

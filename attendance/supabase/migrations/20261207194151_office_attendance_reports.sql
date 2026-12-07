begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- Office admins may check eligibility without gaining access to billing data.
create function attendance_internal.office_attendance_reports_allowed(p_office uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select (select auth.uid()) is not null
    and p_office = (select public.active_office_id())
    and (select public.is_company_admin(p_office))
    and exists (
      select 1 from public.organization_subscriptions s
      join public.plans p on p.code = s.plan_code
      where s.organization_id = p_office
        and p.feature_flags->'attendance_reports' = 'true'::jsonb
        and (s.status in ('active', 'trialing') or (
          s.status = 'past_due' and now() < s.current_period_end + interval '168 hours'
        ))
    );
$$;
revoke all on function attendance_internal.office_attendance_reports_allowed(uuid)
  from public, anon, authenticated, service_role;
grant execute on function attendance_internal.office_attendance_reports_allowed(uuid) to authenticated;

create view public.office_attendance_report_access with (security_invoker = true) as
  select o.id as organization_id, (now() at time zone o.timezone)::date as office_today
  from public.organizations o
  where o.id = (select public.active_office_id())
    and (select attendance_internal.office_attendance_reports_allowed(o.id));
revoke all on public.office_attendance_report_access from public, anon, authenticated, service_role;
grant select on public.office_attendance_report_access to authenticated;

create function public.office_attendance_report(
  p_office uuid, p_start date, p_end date, p_employee uuid default null
) returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare
  v_today date;
  v_office_name text;
  v_timezone text;
  v_count integer;
  v_rows jsonb;
begin
  if p_office is null or p_office is distinct from (select public.active_office_id())
    or not (select public.is_company_admin(p_office)) then
    raise exception 'office_admin_required' using errcode = '42501';
  end if;
  select a.office_today, o.name, o.timezone into v_today, v_office_name, v_timezone
    from public.office_attendance_report_access a
    join public.organizations o on o.id = a.organization_id
    where a.organization_id = p_office;
  if not found then raise exception 'office_reports_unavailable' using errcode = '42501'; end if;

  if p_start is null or p_end is null or not isfinite(p_start) or not isfinite(p_end)
    or p_start < date '0001-01-01' or p_end > v_today or p_start > p_end then
    raise exception 'office_report_date_range';
  end if;
  if p_end - p_start >= 31 then raise exception 'office_report_date_range'; end if;
  if p_employee is not null and not exists (
    select 1 from public.memberships m where m.organization_id = p_office and m.user_id = p_employee
  ) then
    raise exception 'office_report_employee_unavailable';
  end if;

  -- One bounded response avoids the Data API row limit truncating a report.
  select count(*), coalesce(jsonb_agg(
      jsonb_build_object(
        'office_day', c.company_day,
        'check_in_time', to_char(c.received_at at time zone v_timezone, 'YYYY-MM-DD HH24:MI:SS'),
        'employee_code', c.employee_code,
        'employee_name', coalesce(p.name, c.employee_code)
      ) order by c.company_day, c.received_at, c.id
    ), '[]'::jsonb)
    into v_count, v_rows
  from (
    select id, user_id, employee_code, company_day, received_at
    from public.check_ins
    where organization_id = p_office and company_day between p_start and p_end
      and (p_employee is null or user_id = p_employee)
    order by company_day, received_at, id
    limit 1001
  ) c
  left join public.profiles p on p.user_id = c.user_id;
  if v_count > 1000 then raise exception 'office_report_too_many_rows'; end if;

  return jsonb_build_object('office_name', v_office_name, 'timezone', v_timezone, 'rows', v_rows);
end;
$$;
revoke all on function public.office_attendance_report(uuid, date, date, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.office_attendance_report(uuid, date, date, uuid) to authenticated;

commit;

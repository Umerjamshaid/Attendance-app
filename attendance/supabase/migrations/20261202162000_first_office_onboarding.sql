begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create table attendance_internal.self_serve_settings (
  singleton boolean primary key check (singleton),
  enabled boolean not null default false
);
insert into attendance_internal.self_serve_settings (singleton) values (true);

create table attendance_internal.first_office_attempts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  attempted_at timestamptz not null,
  created boolean not null default false
);

create table attendance_internal.signup_requests (
  token_digest bytea primary key,
  email_digest bytea not null unique,
  requested_at timestamptz not null
);

alter table attendance_internal.self_serve_settings enable row level security;
alter table attendance_internal.first_office_attempts enable row level security;
alter table attendance_internal.signup_requests enable row level security;
revoke all on attendance_internal.self_serve_settings,
  attendance_internal.first_office_attempts, attendance_internal.signup_requests
  from public, anon, authenticated, service_role;

create function public.first_office_available() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from attendance_internal.self_serve_settings where enabled
  ) and exists (
    select 1 from auth.users u where u.id = (select auth.uid())
      and u.email_confirmed_at is not null and nullif(btrim(u.email), '') is not null
  ) and not exists (
    select 1 from public.memberships m where m.user_id = (select auth.uid())
  ) and not exists (
    select 1 from public.organizations o where o.created_by = (select auth.uid())
  ) and not exists (
    select 1 from attendance_internal.first_office_attempts a
      where a.user_id = (select auth.uid()) and a.created
  );
$$;

create function public.create_first_office(p_name text, p_display_name text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
  v_org uuid;
begin
  if v_user is null then raise exception 'forbidden'; end if;
  -- The join-code and email invitation RPCs lock the same account row.
  perform 1 from auth.users where id = v_user for update;
  if not public.first_office_available() then raise exception 'first_office_unavailable'; end if;

  insert into attendance_internal.first_office_attempts as a (user_id, attempted_at)
    values (v_user, now()) on conflict (user_id) do update
    set attempted_at = excluded.attempted_at
    where not a.created and a.attempted_at <= now() - interval '1 minute';
  if not found then return jsonb_build_object('code', 'first_office_rate_limited'); end if;

  -- Return validation errors as data so the failed attempt counts.
  if coalesce(char_length(btrim(p_name)), 0) not between 1 and 100
     or coalesce(char_length(btrim(p_display_name)), 0) not between 1 and 100 then
    return jsonb_build_object('code', 'invalid_input');
  end if;

  insert into public.organizations (name, created_by)
    values (btrim(p_name), v_user) returning id into v_org;
  update public.organization_subscriptions set plan_code = 'free' where organization_id = v_org;
  if not found then raise exception 'office_plan_unavailable'; end if;
  insert into public.profiles (user_id, name) values (v_user, btrim(p_display_name))
    on conflict (user_id) do nothing;
  insert into public.memberships (organization_id, user_id, employee_code, role, department)
    values (v_org, v_user, 'ADMIN001', 'admin', 'Administration');
  insert into public.user_office_preferences (user_id, active_organization_id)
    values (v_user, v_org) on conflict (user_id) do update
    set active_organization_id = excluded.active_organization_id, updated_at = now();
  update attendance_internal.first_office_attempts set created = true where user_id = v_user;
  return public.current_employee(v_org);
end;
$$;

-- Reserve the short-lived email slot and token together before calling Auth.
create function public.reserve_self_serve_signup(p_email text, p_token text)
returns text language plpgsql security definer set search_path = '' as $$
declare
  v_email bytea := sha256(convert_to(lower(btrim(p_email)), 'UTF8'));
  v_token bytea := sha256(convert_to(p_token, 'UTF8'));
begin
  update attendance_internal.self_serve_settings set enabled = enabled where singleton and enabled;
  if not found then return 'signup_unavailable'; end if;
  if coalesce(char_length(p_email), 0) not between 3 and 254
     or coalesce(char_length(p_token), 0) not between 1 and 2048 then
    return 'invalid_input';
  end if;
  delete from attendance_internal.signup_requests where requested_at <= now() - interval '1 hour';
  if exists (select 1 from attendance_internal.signup_requests where token_digest = v_token) then
    return 'captcha_required';
  end if;
  if (select count(*) from attendance_internal.signup_requests) >= 10
     or exists (select 1 from attendance_internal.signup_requests where email_digest = v_email) then
    return 'signup_rate_limited';
  end if;
  insert into attendance_internal.signup_requests values (v_token, v_email, now());
  return 'reserved';
end;
$$;

revoke all on function public.first_office_available(), public.create_first_office(text,text),
  public.reserve_self_serve_signup(text,text) from public, anon, authenticated, service_role;
grant execute on function public.first_office_available(), public.create_first_office(text,text) to authenticated;
grant execute on function public.reserve_self_serve_signup(text,text) to service_role;
commit;

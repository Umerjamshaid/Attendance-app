begin;
set local lock_timeout = '5s';

create table attendance_internal.office_geofences (
  organization_id uuid primary key references public.organizations(id) on delete cascade,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  radius_meters integer not null check (radius_meters between 25 and 5000)
);
alter table attendance_internal.office_geofences enable row level security;
revoke all on attendance_internal.office_geofences from public, anon, authenticated, service_role;

-- No row means off. Keep the center private and require the selected office.
create function public.office_geofence(
  p_office uuid, p_write boolean default false, p_lat double precision default null,
  p_lng double precision default null, p_radius integer default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_setting jsonb;
begin
  if p_write then
    -- Match finalization's organization-first locking so the rule cannot change mid-save.
    perform 1 from public.organizations where id = p_office and created_by = (select auth.uid()) for update;
    if not found then raise exception 'forbidden' using errcode = '42501'; end if;
  end if;
  if p_office is null or p_office is distinct from public.active_office_id()
    or not public.is_company_admin(p_office)
    or not exists (select 1 from public.organizations where id = p_office and created_by = (select auth.uid())) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_write then
    if p_radius is null and p_lat is null and p_lng is null then
      delete from attendance_internal.office_geofences where organization_id = p_office;
    elsif coalesce(p_radius between 25 and 5000, false)
      and coalesce(p_lat between -90 and 90, false) and coalesce(p_lng between -180 and 180, false) then
      insert into attendance_internal.office_geofences values (p_office, p_lat, p_lng, p_radius)
        on conflict (organization_id) do update set
          latitude = excluded.latitude, longitude = excluded.longitude, radius_meters = excluded.radius_meters;
    else
      raise exception 'invalid_office_geofence';
    end if;
  end if;
  select jsonb_build_object('latitude', latitude, 'longitude', longitude, 'radius_meters', radius_meters)
    into v_setting from attendance_internal.office_geofences where organization_id = p_office;
  return v_setting;
end;
$$;
revoke all on function public.office_geofence(uuid,boolean,double precision,double precision,integer)
  from public, anon, authenticated, service_role;
grant execute on function public.office_geofence(uuid,boolean,double precision,double precision,integer) to authenticated;

create function attendance_internal.assert_office_geofence(
  p_office uuid, p_lat double precision, p_lng double precision, p_accuracy double precision
) returns void language plpgsql stable set search_path = '' as $$
declare v_fence attendance_internal.office_geofences; v_distance double precision;
begin
  select * into v_fence from attendance_internal.office_geofences where organization_id = p_office;
  if not found then return; end if;
  if not coalesce(p_accuracy > 0 and p_accuracy <= 100, false)
    or not coalesce(p_lat between -90 and 90 and p_lng between -180 and 180, false) then
    raise exception 'office_location_uncertain';
  end if;
  v_distance := 2 * 6371008.8 * asin(sqrt(least(1,
    power(sin(radians(p_lat - v_fence.latitude) / 2), 2)
    + cos(radians(v_fence.latitude)) * cos(radians(p_lat))
    * power(sin(radians(p_lng - v_fence.longitude) / 2), 2)
  )));
  if v_distance - p_accuracy > v_fence.radius_meters then
    raise exception 'outside_office_area';
  elsif v_distance + p_accuracy > v_fence.radius_meters then
    raise exception 'office_location_uncertain';
  end if;
end;
$$;
revoke all on function attendance_internal.assert_office_geofence(uuid,double precision,double precision,double precision)
  from public, anon, authenticated, service_role;

-- Put preflight in the lease request to avoid a second network round trip.
create function public.claim_submission(
  p_organization uuid, p_user uuid, p_request uuid,
  p_lat double precision, p_lng double precision, p_accuracy double precision
) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not public.claim_submission(p_organization, p_user, p_request) then return false; end if;
  perform attendance_internal.assert_office_geofence(p_organization, p_lat, p_lng, p_accuracy);
  return true;
end;
$$;
revoke all on function public.claim_submission(uuid,uuid,uuid,double precision,double precision,double precision)
  from public, anon, authenticated, service_role;
grant execute on function public.claim_submission(uuid,uuid,uuid,double precision,double precision,double precision)
  to service_role;

-- Older Edge Functions and policy changes after preflight cannot bypass enforcement.
create function attendance_internal.verify_check_in_geofence() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform attendance_internal.assert_office_geofence(new.organization_id, new.latitude, new.longitude, new.accuracy);
  return new;
end;
$$;
revoke all on function attendance_internal.verify_check_in_geofence() from public, anon, authenticated, service_role;
create trigger check_in_geofence before insert on public.attendance_evidence
  for each row execute function attendance_internal.verify_check_in_geofence();
commit;

create function public.set_weekly_start(p_office uuid,p_employee uuid,p_weekday integer,p_start time,p_grace integer)
returns void language plpgsql security invoker set search_path='' as $$
begin
  if p_office is distinct from public.active_office_id() or not public.is_company_admin(p_office)
    or not exists(select 1 from public.office_scheduling where organization_id=p_office) then
    raise exception 'forbidden' using errcode='42501';
  end if;
  -- Serialize replacements so failed or concurrent edits never partially clear a day.
  perform pg_advisory_xact_lock(hashtextextended(p_office::text || p_employee::text || p_weekday::text,0));
  delete from public.office_weekly_starts where organization_id=p_office and user_id=p_employee and iso_weekday=p_weekday;
  if p_start is not null then
    insert into public.office_weekly_starts values(p_office,p_employee,p_weekday,p_start,p_grace);
  end if;
end $$;
revoke all on function public.set_weekly_start(uuid,uuid,integer,time,integer) from public,anon,authenticated;
grant execute on function public.set_weekly_start(uuid,uuid,integer,time,integer) to authenticated;

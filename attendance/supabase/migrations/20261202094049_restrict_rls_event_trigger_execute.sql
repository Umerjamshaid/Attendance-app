-- The hosted platform may install this helper; self-hosted installs may not.
do $$
declare
  helper oid := pg_catalog.to_regprocedure('public.rls_auto_enable()');
begin
  if helper is null then
    return;
  end if;

  if not exists (
    select 1
    from pg_catalog.pg_proc p
    join pg_catalog.pg_event_trigger e on e.evtfoid = p.oid
    where p.oid = helper and p.prorettype = 'pg_catalog.event_trigger'::pg_catalog.regtype
      and p.prosecdef
  ) then
    raise exception 'Unexpected public.rls_auto_enable() definition; refusing to change its privileges';
  end if;

  -- Event-trigger dispatch is unchanged; only direct execution is restricted.
  revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
end;
$$;

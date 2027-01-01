-- Performance-only rewrite: evaluate the stable staff-role helper once per statement in RLS policies.
-- Authorization predicates are unchanged; only the helper call is wrapped as an initplan.
do $$
declare r record; v_using text; v_check text; v_roles text; v_cmd text;
begin
  for r in
    select schemaname,tablename,policyname,roles,cmd,qual,with_check,permissive
    from pg_policies
    where schemaname='public'
      and ((coalesce(qual,'') like '%current_staff_role()%' and coalesce(qual,'') not like '%SELECT current_staff_role()%')
        or (coalesce(with_check,'') like '%current_staff_role()%' and coalesce(with_check,'') not like '%SELECT current_staff_role()%'))
  loop
    v_using := case when r.qual is null then null
      else replace(r.qual,'current_staff_role()','(select public.current_staff_role())') end;
    v_check := case when r.with_check is null then null
      else replace(r.with_check,'current_staff_role()','(select public.current_staff_role())') end;
    v_roles := array_to_string(r.roles, ', ');
    v_cmd := format('create policy %I on %I.%I as %s for %s to %s',
      r.policyname,r.schemaname,r.tablename,lower(r.permissive),r.cmd,v_roles);
    if v_using is not null then v_cmd := v_cmd || format(' using (%s)',v_using); end if;
    if v_check is not null then v_cmd := v_cmd || format(' with check (%s)',v_check); end if;
    execute format('drop policy %I on %I.%I',r.policyname,r.schemaname,r.tablename);
    execute v_cmd;
  end loop;
end $$;

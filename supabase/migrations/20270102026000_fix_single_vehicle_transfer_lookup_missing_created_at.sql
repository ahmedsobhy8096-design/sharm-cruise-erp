do $$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.create_dispatch_route_suggestion(uuid,uuid,uuid[],jsonb,integer,integer,integer,integer,text)'::regprocedure);
  if position('order by created_at desc limit 1 for update' in v_def)=0 then
    raise exception 'Expected single-vehicle transfer lookup was not found; refusing to patch an unexpected function definition';
  end if;
  v_def := replace(v_def,'order by created_at desc limit 1 for update','order by id desc limit 1 for update');
  execute v_def;
end $$;

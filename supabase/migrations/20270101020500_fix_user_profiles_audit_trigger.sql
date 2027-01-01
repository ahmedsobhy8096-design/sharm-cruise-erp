-- Fix audit logging for tables whose primary key is user_id (not id).
-- This was blocking the auth.users signup trigger when it inserted user_profiles.
create or replace function public.write_audit_log()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  v_id uuid;
begin
  if tg_op = 'DELETE' then
    v_id := coalesce(
      nullif(to_jsonb(old) ->> 'id', '')::uuid,
      nullif(to_jsonb(old) ->> 'user_id', '')::uuid
    );
    insert into public.audit_log(table_name, record_id, action, old_data, new_data, changed_by)
    values (tg_table_name, v_id, tg_op, to_jsonb(old), null, auth.uid());
    return old;
  elsif tg_op = 'UPDATE' then
    v_id := coalesce(
      nullif(to_jsonb(new) ->> 'id', '')::uuid,
      nullif(to_jsonb(new) ->> 'user_id', '')::uuid
    );
    insert into public.audit_log(table_name, record_id, action, old_data, new_data, changed_by)
    values (tg_table_name, v_id, tg_op, to_jsonb(old), to_jsonb(new), auth.uid());
    return new;
  else
    v_id := coalesce(
      nullif(to_jsonb(new) ->> 'id', '')::uuid,
      nullif(to_jsonb(new) ->> 'user_id', '')::uuid
    );
    insert into public.audit_log(table_name, record_id, action, old_data, new_data, changed_by)
    values (tg_table_name, v_id, tg_op, null, to_jsonb(new), auth.uid());
    return new;
  end if;
end;
$function$;
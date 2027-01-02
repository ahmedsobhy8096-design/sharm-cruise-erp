create or replace function public.prevent_closed_handover_mutation()
returns trigger
language plpgsql
set search_path=public,pg_temp
as $$
declare
 v_handover_id uuid;
 v_status text;
 v_role text;
begin
 v_role:=coalesce(public.current_staff_role(),'');
 if tg_op='DELETE' then
   if tg_table_name='cash_handovers' then
     v_handover_id:=old.id;
   else
     v_handover_id:=old.handover_id;
   end if;
 elsif tg_table_name='cash_handovers' then
   v_handover_id:=new.id;
 else
   v_handover_id:=new.handover_id;
 end if;

 select h.status into v_status
 from public.cash_handovers h
 where h.id=v_handover_id;

 if v_status in ('confirmed','closed') and v_role<>'manager' then
   raise exception 'هذا التسليم مؤكد أو مغلق؛ يلزم طلب تعديل وموافقة المدير قبل التغيير.'
     using errcode='42501';
 end if;

 if tg_table_name='cash_handovers' and tg_op='UPDATE' then
   if old.status in ('confirmed','closed')
      and new.status is distinct from old.status
      and v_role<>'manager' then
     raise exception 'لا يمكن تغيير حالة تسليم مؤكد أو مغلق إلا بواسطة المدير.'
       using errcode='42501';
   end if;
 end if;

 if tg_op='DELETE' then return old; end if;
 return new;
end;
$$;

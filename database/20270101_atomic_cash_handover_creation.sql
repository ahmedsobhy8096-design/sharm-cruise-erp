create or replace function public.create_cash_handover(
 p_notes text default null,p_lines jsonb default '[]'::jsonb
)
returns table(handover_id uuid,handover_no bigint,line_count integer)
language plpgsql security invoker set search_path=public,pg_temp
as $$
declare v_id uuid; v_no bigint; v_count integer;
begin
 if auth.uid() is null then raise exception 'يلزم تسجيل الدخول'; end if;
 if public.current_staff_role() not in ('manager','accounts') then raise exception 'ليس لديك صلاحية إنشاء محضر خزنة'; end if;
 if jsonb_typeof(coalesce(p_lines,'[]'::jsonb))<>'array' then raise exception 'بيانات العملات غير صحيحة'; end if;
 if exists(select 1 from jsonb_to_recordset(coalesce(p_lines,'[]'::jsonb))
   as x(currency text,expected_amount numeric,actual_amount numeric,difference_reason text)
   where currency not in ('EGP','USD','EUR','GBP','JOD') or coalesce(expected_amount,0)<0 or coalesce(actual_amount,0)<0
   or (coalesce(expected_amount,0)<>coalesce(actual_amount,0) and nullif(trim(coalesce(difference_reason,'')),'') is null))
 then raise exception 'راجع العملات والمبالغ واكتب سبب أي فرق'; end if;
 insert into public.cash_handovers(handed_by,notes,status)
 values(auth.uid(),nullif(trim(coalesce(p_notes,'')),''),'pending')
 returning id,cash_handovers.handover_no into v_id,v_no;
 insert into public.cash_handover_lines(handover_id,currency,expected_amount,actual_amount,difference_reason)
 select v_id,x.currency,coalesce(x.expected_amount,0),coalesce(x.actual_amount,0),nullif(trim(coalesce(x.difference_reason,'')),'')
 from jsonb_to_recordset(coalesce(p_lines,'[]'::jsonb))
 as x(currency text,expected_amount numeric,actual_amount numeric,difference_reason text)
 where coalesce(x.expected_amount,0)<>0 or coalesce(x.actual_amount,0)<>0;
 get diagnostics v_count=row_count;
 return query select v_id,v_no,v_count;
end; $$;
revoke all on function public.create_cash_handover(text,jsonb) from public;
grant execute on function public.create_cash_handover(text,jsonb) to authenticated;
create or replace function public.guard_cash_handover_mutation()
returns trigger
language plpgsql
set search_path=public,pg_temp
as $$
begin
 if tg_op='DELETE' then
   raise exception 'لا يمكن حذف محضر تسليم خزنة؛ استخدم إجراء تصحيح موثق.'
     using errcode='42501';
 end if;
 if old.status='confirmed' then
   raise exception 'محضر التسليم المعتمد غير قابل للتعديل؛ سجّل تسوية/تصحيحًا موثقًا.'
     using errcode='42501';
 end if;
 return new;
end;
$$;

create or replace function public.guard_cash_handover_line_mutation()
returns trigger
language plpgsql
set search_path=public,pg_temp
as $$
declare v_status text;
begin
 if tg_op='DELETE' then
   raise exception 'لا يمكن حذف بند محضر الخزنة؛ استخدم إجراء تصحيح موثق.'
     using errcode='42501';
 end if;
 select h.status into v_status
 from public.cash_handovers h
 where h.id=old.handover_id
 for update;
 if v_status='confirmed' then
   raise exception 'بنود محضر التسليم المعتمد غير قابلة للتعديل.'
     using errcode='42501';
 end if;
 return new;
end;
$$;

drop trigger if exists trg_guard_cash_handover_mutation on public.cash_handovers;
create trigger trg_guard_cash_handover_mutation
before update or delete on public.cash_handovers
for each row execute function public.guard_cash_handover_mutation();

drop trigger if exists trg_guard_cash_handover_line_mutation on public.cash_handover_lines;
create trigger trg_guard_cash_handover_line_mutation
before update or delete on public.cash_handover_lines
for each row execute function public.guard_cash_handover_line_mutation();

revoke all on function public.guard_cash_handover_mutation() from public,anon;
revoke all on function public.guard_cash_handover_line_mutation() from public,anon;

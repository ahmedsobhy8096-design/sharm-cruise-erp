alter table public.operational_expenses
  add column if not exists payment_method text;
alter table public.operational_expenses
  add constraint operational_expenses_payment_method_check
  check (payment_method is null or payment_method in ('cash','bank_transfer','card','wallet'))
  not valid;
alter table public.operational_expenses
  validate constraint operational_expenses_payment_method_check;

create or replace view public.cash_daily_reconciliation
with (security_invoker = true)
as
with payment_totals as (
  select timezone('Africa/Cairo',p.received_at)::date as work_date,p.currency,
    sum(case when lower(coalesce(p.payment_method,'')) in ('كاش','cash','نقدي') then p.amount else 0 end)::numeric(14,2) as cash_collected,
    sum(case when lower(coalesce(p.payment_method,'')) not in ('كاش','cash','نقدي') then p.amount else 0 end)::numeric(14,2) as non_cash_collected,
    sum(p.amount)::numeric(14,2) as net_collected
  from public.payments p group by 1,2
),
expense_totals as (
  select e.expense_date as work_date,e.currency,
    sum(e.amount)::numeric(14,2) as expenses_total,
    count(*)::integer as expense_count,
    sum(case when e.payment_method='cash' then e.amount else 0 end)::numeric(14,2) as cash_expenses,
    sum(case when e.payment_method in ('bank_transfer','card','wallet') then e.amount else 0 end)::numeric(14,2) as non_cash_expenses,
    sum(case when e.payment_method is null then e.amount else 0 end)::numeric(14,2) as unclassified_expenses
  from public.operational_expenses e group by 1,2
),
handover_totals as (
  select h.handover_date as work_date,l.currency,
    sum(case when h.status in ('confirmed','closed') then l.expected_amount else 0 end)::numeric(14,2) as confirmed_expected,
    sum(case when h.status in ('confirmed','closed') then l.actual_amount else 0 end)::numeric(14,2) as confirmed_actual,
    sum(case when h.status='pending' then l.expected_amount else 0 end)::numeric(14,2) as pending_expected,
    sum(case when h.status='pending' then l.actual_amount else 0 end)::numeric(14,2) as pending_actual,
    count(distinct h.id)::integer as handover_count
  from public.cash_handovers h join public.cash_handover_lines l on l.handover_id=h.id group by 1,2
),
keys as (
  select work_date,currency from payment_totals
  union select work_date,currency from expense_totals
  union select work_date,currency from handover_totals
)
select k.work_date,k.currency,
  coalesce(p.cash_collected,0)::numeric(14,2) as cash_collected,
  coalesce(p.non_cash_collected,0)::numeric(14,2) as non_cash_collected,
  coalesce(h.confirmed_expected,0)::numeric(14,2) as confirmed_expected,
  coalesce(h.confirmed_actual,0)::numeric(14,2) as confirmed_actual,
  coalesce(h.pending_expected,0)::numeric(14,2) as pending_expected,
  coalesce(h.pending_actual,0)::numeric(14,2) as pending_actual,
  (coalesce(h.confirmed_actual,0)-coalesce(h.confirmed_expected,0))::numeric(14,2) as confirmed_difference,
  coalesce(h.handover_count,0) as handover_count,
  (coalesce(p.cash_collected,0)-coalesce(h.confirmed_actual,0))::numeric(14,2) as cash_not_yet_confirmed_handed_over,
  coalesce(p.net_collected,0)::numeric(14,2) as net_collected,
  coalesce(e.expenses_total,0)::numeric(14,2) as expenses_total,
  coalesce(e.expense_count,0) as expense_count,
  coalesce(e.cash_expenses,0)::numeric(14,2) as cash_expenses,
  coalesce(e.non_cash_expenses,0)::numeric(14,2) as non_cash_expenses,
  coalesce(e.unclassified_expenses,0)::numeric(14,2) as unclassified_expenses,
  (coalesce(p.cash_collected,0)-coalesce(e.cash_expenses,0))::numeric(14,2) as cash_after_recorded_cash_expenses
from keys k
left join payment_totals p using(work_date,currency)
left join expense_totals e using(work_date,currency)
left join handover_totals h using(work_date,currency);

grant select on public.cash_daily_reconciliation to authenticated;

drop trigger if exists audit_row_changes on public.dispatch_route_plans;
create trigger audit_row_changes
after insert or update or delete on public.dispatch_route_plans
for each row execute function public.write_audit_log();

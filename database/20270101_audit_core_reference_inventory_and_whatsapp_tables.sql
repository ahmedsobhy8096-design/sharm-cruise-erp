-- Extend immutable audit coverage to core reference, client, inventory and WhatsApp records.
DO $$
DECLARE
  tbl text;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'areas',
    'clients',
    'inventory_items',
    'inventory_movements',
    'whatsapp_intake_cases',
    'whatsapp_messages'
  ]
  LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS audit_row_changes ON public.%I', tbl);
    EXECUTE format(
      'CREATE TRIGGER audit_row_changes AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.write_audit_log()',
      tbl
    );
  END LOOP;
END;
$$;

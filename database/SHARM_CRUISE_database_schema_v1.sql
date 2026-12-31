-- SHARM CRUISE ERP — PostgreSQL foundation schema v1
-- Purpose: single source of truth for bookings, trips, transfers, office billing,
-- collections, dock fees, approvals and audit history.
-- IMPORTANT: this is a reviewed starting schema, not a deployed production database.
-- Apply only after a PostgreSQL instance, credentials, backups and migration process exist.

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TYPE booking_language AS ENUM ('ar', 'en', 'ru', 'it');
CREATE TYPE booking_status AS ENUM ('pending', 'confirmed', 'cancelled', 'review');
CREATE TYPE currency_code AS ENUM ('EGP', 'USD', 'GBP', 'EUR');
CREATE TYPE collection_method AS ENUM ('cash', 'instapay', 'vodafone_cash', 'card', 'bank_transfer', 'other');
CREATE TYPE collection_purpose AS ENUM ('from_customer', 'from_office');
CREATE TYPE trip_status AS ENUM ('draft', 'planned', 'approved', 'departed', 'completed', 'cancelled');
CREATE TYPE approval_status AS ENUM ('pending', 'approved', 'rejected', 'cancelled');
CREATE TYPE handover_status AS ENUM ('open', 'submitted', 'confirmed', 'amended');
CREATE TYPE transfer_leg AS ENUM ('outbound', 'return', 'round_trip');
CREATE TYPE ledger_entry_type AS ENUM ('invoice_charge', 'collection', 'credit_note', 'adjustment');

CREATE TABLE app_users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  display_name text NOT NULL,
  username text NOT NULL UNIQUE,
  phone text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  role_key text NOT NULL UNIQUE,
  role_name text NOT NULL
);

CREATE TABLE user_roles (
  user_id uuid NOT NULL REFERENCES app_users(id),
  role_id uuid NOT NULL REFERENCES roles(id),
  granted_at timestamptz NOT NULL DEFAULT now(),
  granted_by uuid REFERENCES app_users(id),
  PRIMARY KEY (user_id, role_id)
);

INSERT INTO roles(role_key, role_name) VALUES
 ('super_admin', 'المدير الرئيسي'),
 ('accounts', 'الحسابات'),
 ('marketing_viewer', 'التسويق - عرض فقط'),
 ('cashier', 'الخزنة'),
 ('operations', 'التشغيل')
ON CONFLICT (role_key) DO NOTHING;

CREATE TABLE offices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  office_name text NOT NULL UNIQUE,
  phone text,
  is_active boolean NOT NULL DEFAULT true,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE hotels (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  hotel_name text NOT NULL UNIQUE,
  area_name text NOT NULL,
  pickup_notes text,
  is_active boolean NOT NULL DEFAULT true
);

CREATE TABLE boats (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  boat_name text NOT NULL UNIQUE,
  licensed_capacity integer NOT NULL CHECK (licensed_capacity > 0),
  crew_count integer NOT NULL DEFAULT 0 CHECK (crew_count >= 0),
  is_active boolean NOT NULL DEFAULT true,
  photo_uri text,
  license_reference text,
  notes text
);

CREATE TABLE trips (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  trip_date date NOT NULL,
  trip_name text NOT NULL DEFAULT 'Dinner Cruise',
  status trip_status NOT NULL DEFAULT 'draft',
  planned_departure time,
  created_by uuid REFERENCES app_users(id),
  approved_by uuid REFERENCES app_users(id),
  approved_at timestamptz,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (trip_date, trip_name)
);

CREATE TABLE trip_boats (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  trip_id uuid NOT NULL REFERENCES trips(id) ON DELETE RESTRICT,
  boat_id uuid NOT NULL REFERENCES boats(id) ON DELETE RESTRICT,
  departure_time time,
  licensed_capacity_snapshot integer NOT NULL CHECK (licensed_capacity_snapshot > 0),
  approved_extra_capacity integer NOT NULL DEFAULT 0 CHECK (approved_extra_capacity >= 0),
  extra_capacity_approval_ref text,
  dock_fee_amount numeric(14,2) NOT NULL DEFAULT 5000 CHECK (dock_fee_amount >= 0),
  dock_fee_currency currency_code NOT NULL DEFAULT 'EGP',
  dock_fee_paid boolean NOT NULL DEFAULT false,
  dock_fee_paid_at timestamptz,
  dock_fee_payment_reference text,
  UNIQUE (trip_id, boat_id),
  CHECK (approved_extra_capacity = 0 OR length(trim(coalesce(extra_capacity_approval_ref,''))) > 0)
);

CREATE TABLE bookings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_number text NOT NULL UNIQUE,
  office_id uuid NOT NULL REFERENCES offices(id) ON DELETE RESTRICT,
  trip_id uuid NOT NULL REFERENCES trips(id) ON DELETE RESTRICT,
  hotel_id uuid REFERENCES hotels(id) ON DELETE RESTRICT,
  customer_phone text,
  message_language booking_language NOT NULL DEFAULT 'en',
  adult_count integer NOT NULL DEFAULT 0 CHECK (adult_count >= 0),
  child_count integer NOT NULL DEFAULT 0 CHECK (child_count >= 0),
  infant_count integer NOT NULL DEFAULT 0 CHECK (infant_count >= 0),
  status booking_status NOT NULL DEFAULT 'pending',
  unit_price numeric(14,2) NOT NULL CHECK (unit_price >= 0),
  price_currency currency_code NOT NULL DEFAULT 'EGP',
  special_requests text,
  created_by uuid REFERENCES app_users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (adult_count + child_count + infant_count > 0)
);

CREATE INDEX bookings_trip_idx ON bookings(trip_id);
CREATE INDEX bookings_office_idx ON bookings(office_id);
CREATE INDEX bookings_hotel_idx ON bookings(hotel_id);
CREATE INDEX bookings_status_idx ON bookings(status);

CREATE TABLE booking_boat_assignments (
  booking_id uuid PRIMARY KEY REFERENCES bookings(id) ON DELETE RESTRICT,
  trip_boat_id uuid NOT NULL REFERENCES trip_boats(id) ON DELETE RESTRICT,
  assigned_by uuid REFERENCES app_users(id),
  assigned_at timestamptz NOT NULL DEFAULT now(),
  notes text
);

-- External handoff is always a deliberate human decision; no auto-selection.
CREATE TABLE external_handoffs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL REFERENCES bookings(id) ON DELETE RESTRICT,
  passenger_count integer NOT NULL CHECK (passenger_count > 0),
  receiving_company text NOT NULL,
  receiving_employee text,
  handoff_date date NOT NULL,
  selected_by uuid NOT NULL REFERENCES app_users(id),
  approved_by uuid REFERENCES app_users(id),
  approval_status approval_status NOT NULL DEFAULT 'pending',
  approval_reference text,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE transfer_companies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_name text NOT NULL UNIQUE,
  phone text,
  is_active boolean NOT NULL DEFAULT true
);

CREATE TABLE transfer_vehicles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES transfer_companies(id) ON DELETE RESTRICT,
  vehicle_code text NOT NULL,
  operating_capacity integer NOT NULL CHECK (operating_capacity > 0),
  is_active boolean NOT NULL DEFAULT true,
  UNIQUE (company_id, vehicle_code)
);

CREATE TABLE transfer_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  trip_id uuid NOT NULL REFERENCES trips(id) ON DELETE RESTRICT,
  vehicle_id uuid NOT NULL REFERENCES transfer_vehicles(id) ON DELETE RESTRICT,
  leg transfer_leg NOT NULL,
  run_date date NOT NULL,
  departure_time time,
  cost_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (cost_amount >= 0),
  cost_currency currency_code NOT NULL DEFAULT 'EGP',
  assigned_by uuid REFERENCES app_users(id),
  notes text
);

CREATE TABLE transfer_booking_assignments (
  transfer_run_id uuid NOT NULL REFERENCES transfer_runs(id) ON DELETE RESTRICT,
  booking_id uuid NOT NULL REFERENCES bookings(id) ON DELETE RESTRICT,
  passenger_count integer NOT NULL CHECK (passenger_count > 0),
  hotel_pickup_time time,
  pickup_sequence integer,
  notes text,
  PRIMARY KEY (transfer_run_id, booking_id),
  CHECK (pickup_sequence IS NULL OR pickup_sequence > 0)
);

CREATE TABLE invoices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_number text NOT NULL UNIQUE,
  office_id uuid NOT NULL REFERENCES offices(id) ON DELETE RESTRICT,
  currency currency_code NOT NULL,
  invoice_date date NOT NULL DEFAULT current_date,
  issued_at timestamptz,
  closed_at timestamptz,
  is_closed boolean NOT NULL DEFAULT false,
  created_by uuid REFERENCES app_users(id),
  notes text,
  CHECK (NOT is_closed OR closed_at IS NOT NULL)
);

CREATE TABLE invoice_lines (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_id uuid NOT NULL REFERENCES invoices(id) ON DELETE RESTRICT,
  booking_id uuid REFERENCES bookings(id) ON DELETE RESTRICT,
  description text NOT NULL,
  quantity numeric(12,2) NOT NULL DEFAULT 1 CHECK (quantity > 0),
  unit_price numeric(14,2) NOT NULL CHECK (unit_price >= 0),
  line_total numeric(14,2) GENERATED ALWAYS AS (round(quantity * unit_price, 2)) STORED
);

CREATE INDEX invoice_lines_invoice_idx ON invoice_lines(invoice_id);
CREATE INDEX invoice_lines_booking_idx ON invoice_lines(booking_id);

CREATE TABLE collections (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  office_id uuid NOT NULL REFERENCES offices(id) ON DELETE RESTRICT,
  invoice_id uuid REFERENCES invoices(id) ON DELETE RESTRICT,
  booking_id uuid REFERENCES bookings(id) ON DELETE RESTRICT,
  amount numeric(14,2) NOT NULL CHECK (amount > 0),
  currency currency_code NOT NULL,
  method collection_method NOT NULL,
  purpose collection_purpose NOT NULL,
  collected_at timestamptz NOT NULL DEFAULT now(),
  receipt_number text NOT NULL UNIQUE,
  collected_by uuid REFERENCES app_users(id),
  cashier_handover_id uuid,
  notes text
);

CREATE TABLE collection_allocations (
  collection_id uuid NOT NULL REFERENCES collections(id) ON DELETE RESTRICT,
  invoice_id uuid NOT NULL REFERENCES invoices(id) ON DELETE RESTRICT,
  amount numeric(14,2) NOT NULL CHECK (amount > 0),
  currency currency_code NOT NULL,
  PRIMARY KEY (collection_id, invoice_id)
);

CREATE TABLE office_ledger (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  office_id uuid NOT NULL REFERENCES offices(id) ON DELETE RESTRICT,
  invoice_id uuid REFERENCES invoices(id) ON DELETE RESTRICT,
  collection_id uuid REFERENCES collections(id) ON DELETE RESTRICT,
  entry_type ledger_entry_type NOT NULL,
  amount numeric(14,2) NOT NULL CHECK (amount >= 0),
  currency currency_code NOT NULL,
  effective_at timestamptz NOT NULL DEFAULT now(),
  reference text,
  created_by uuid REFERENCES app_users(id),
  notes text,
  CHECK ((invoice_id IS NOT NULL)::int + (collection_id IS NOT NULL)::int <= 1)
);

CREATE INDEX office_ledger_balance_idx ON office_ledger(office_id, currency, effective_at);

CREATE TABLE operating_expenses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  trip_id uuid REFERENCES trips(id) ON DELETE RESTRICT,
  expense_date date NOT NULL DEFAULT current_date,
  category text NOT NULL,
  description text NOT NULL,
  amount numeric(14,2) NOT NULL CHECK (amount >= 0),
  currency currency_code NOT NULL,
  paid_to text,
  payment_method collection_method,
  receipt_reference text,
  created_by uuid REFERENCES app_users(id),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE cashier_handovers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  handover_number text NOT NULL UNIQUE,
  handover_date date NOT NULL DEFAULT current_date,
  cashier_id uuid NOT NULL REFERENCES app_users(id),
  submitted_to uuid REFERENCES app_users(id),
  status handover_status NOT NULL DEFAULT 'open',
  submitted_at timestamptz,
  confirmed_at timestamptz,
  shortage_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (shortage_amount >= 0),
  surplus_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (surplus_amount >= 0),
  variance_reason text,
  notes text
);

ALTER TABLE collections
  ADD CONSTRAINT collections_handover_fk
  FOREIGN KEY (cashier_handover_id) REFERENCES cashier_handovers(id) ON DELETE RESTRICT;

CREATE TABLE cashier_handover_lines (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  handover_id uuid NOT NULL REFERENCES cashier_handovers(id) ON DELETE RESTRICT,
  currency currency_code NOT NULL,
  expected_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (expected_amount >= 0),
  counted_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (counted_amount >= 0),
  payment_method collection_method,
  notes text,
  UNIQUE (handover_id, currency, payment_method)
);

CREATE TABLE approval_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_type text NOT NULL,
  entity_table text NOT NULL,
  entity_id uuid NOT NULL,
  requested_by uuid NOT NULL REFERENCES app_users(id),
  approved_by uuid REFERENCES app_users(id),
  status approval_status NOT NULL DEFAULT 'pending',
  request_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  decision_note text,
  requested_at timestamptz NOT NULL DEFAULT now(),
  decided_at timestamptz,
  CHECK (status <> 'approved' OR (approved_by IS NOT NULL AND decided_at IS NOT NULL))
);

CREATE TABLE whatsapp_message_templates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  language booking_language NOT NULL UNIQUE,
  template_body text NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE whatsapp_outbox (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL REFERENCES bookings(id) ON DELETE RESTRICT,
  language booking_language NOT NULL,
  recipient_phone text NOT NULL,
  rendered_message text NOT NULL,
  provider_message_id text,
  delivery_status text NOT NULL DEFAULT 'prepared',
  created_by uuid REFERENCES app_users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  sent_at timestamptz,
  error_detail text
);

CREATE TABLE audit_log (
  id bigserial PRIMARY KEY,
  table_name text NOT NULL,
  record_id text NOT NULL,
  operation text NOT NULL CHECK (operation IN ('INSERT','UPDATE','DELETE')),
  changed_by uuid REFERENCES app_users(id),
  changed_at timestamptz NOT NULL DEFAULT now(),
  old_data jsonb,
  new_data jsonb
);

CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END $$;

CREATE TRIGGER bookings_set_updated_at
BEFORE UPDATE ON bookings
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE FUNCTION audit_row_change()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  actor_text text;
BEGIN
  actor_text := current_setting('app.user_id', true);
  IF TG_OP = 'INSERT' THEN
    INSERT INTO audit_log(table_name, record_id, operation, changed_by, new_data)
    VALUES (TG_TABLE_NAME, COALESCE(to_jsonb(NEW)->>'id', to_jsonb(NEW)->>'booking_id', 'unknown'),
      TG_OP, NULLIF(actor_text,'')::uuid, to_jsonb(NEW));
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' THEN
    INSERT INTO audit_log(table_name, record_id, operation, changed_by, old_data, new_data)
    VALUES (TG_TABLE_NAME, COALESCE(to_jsonb(NEW)->>'id', to_jsonb(NEW)->>'booking_id', 'unknown'),
      TG_OP, NULLIF(actor_text,'')::uuid, to_jsonb(OLD), to_jsonb(NEW));
    RETURN NEW;
  ELSE
    INSERT INTO audit_log(table_name, record_id, operation, changed_by, old_data)
    VALUES (TG_TABLE_NAME, COALESCE(to_jsonb(OLD)->>'id', to_jsonb(OLD)->>'booking_id', 'unknown'),
      TG_OP, NULLIF(actor_text,'')::uuid, to_jsonb(OLD));
    RETURN OLD;
  END IF;
END $$;

CREATE TRIGGER audit_bookings AFTER INSERT OR UPDATE OR DELETE ON bookings
FOR EACH ROW EXECUTE FUNCTION audit_row_change();
CREATE TRIGGER audit_booking_boat_assignments AFTER INSERT OR UPDATE OR DELETE ON booking_boat_assignments
FOR EACH ROW EXECUTE FUNCTION audit_row_change();
CREATE TRIGGER audit_external_handoffs AFTER INSERT OR UPDATE OR DELETE ON external_handoffs
FOR EACH ROW EXECUTE FUNCTION audit_row_change();
CREATE TRIGGER audit_invoices AFTER INSERT OR UPDATE OR DELETE ON invoices
FOR EACH ROW EXECUTE FUNCTION audit_row_change();
CREATE TRIGGER audit_invoice_lines AFTER INSERT OR UPDATE OR DELETE ON invoice_lines
FOR EACH ROW EXECUTE FUNCTION audit_row_change();
CREATE TRIGGER audit_collections AFTER INSERT OR UPDATE OR DELETE ON collections
FOR EACH ROW EXECUTE FUNCTION audit_row_change();
CREATE TRIGGER audit_collection_allocations AFTER INSERT OR UPDATE OR DELETE ON collection_allocations
FOR EACH ROW EXECUTE FUNCTION audit_row_change();
CREATE TRIGGER audit_office_ledger AFTER INSERT OR UPDATE OR DELETE ON office_ledger
FOR EACH ROW EXECUTE FUNCTION audit_row_change();
CREATE TRIGGER audit_cashier_handovers AFTER INSERT OR UPDATE OR DELETE ON cashier_handovers
FOR EACH ROW EXECUTE FUNCTION audit_row_change();
CREATE TRIGGER audit_approval_requests AFTER INSERT OR UPDATE OR DELETE ON approval_requests
FOR EACH ROW EXECUTE FUNCTION audit_row_change();

-- Enforce office + currency consistency when a collection is allocated to an invoice.
CREATE OR REPLACE FUNCTION validate_collection_allocation()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE c_office uuid; c_currency currency_code; i_office uuid; i_currency currency_code;
BEGIN
  SELECT office_id, currency INTO c_office, c_currency FROM collections WHERE id = NEW.collection_id;
  SELECT office_id, currency INTO i_office, i_currency FROM invoices WHERE id = NEW.invoice_id;
  IF c_office IS DISTINCT FROM i_office THEN
    RAISE EXCEPTION 'Collection and invoice must belong to the same office';
  END IF;
  IF c_currency IS DISTINCT FROM i_currency OR NEW.currency IS DISTINCT FROM c_currency THEN
    RAISE EXCEPTION 'Cross-currency allocation is not allowed without an approved exchange workflow';
  END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER collection_allocation_validate
BEFORE INSERT OR UPDATE ON collection_allocations
FOR EACH ROW EXECUTE FUNCTION validate_collection_allocation();

-- Prevent adding lines to a closed invoice and prevent mismatched booking office/currency.
CREATE OR REPLACE FUNCTION validate_invoice_line()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE is_closed_value boolean; inv_office uuid; inv_currency currency_code;
        booking_office uuid; booking_currency currency_code;
BEGIN
  SELECT is_closed, office_id, currency INTO is_closed_value, inv_office, inv_currency
  FROM invoices WHERE id = NEW.invoice_id;
  IF is_closed_value THEN RAISE EXCEPTION 'Closed invoice cannot be changed'; END IF;
  IF NEW.booking_id IS NOT NULL THEN
    SELECT office_id, price_currency INTO booking_office, booking_currency
    FROM bookings WHERE id = NEW.booking_id;
    IF booking_office IS DISTINCT FROM inv_office OR booking_currency IS DISTINCT FROM inv_currency THEN
      RAISE EXCEPTION 'Invoice line booking office/currency must match invoice';
    END IF;
  END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER invoice_line_validate
BEFORE INSERT OR UPDATE ON invoice_lines
FOR EACH ROW EXECUTE FUNCTION validate_invoice_line();

-- Read-only convenience view: outstanding balance remains separated by currency.
CREATE VIEW office_balances_by_currency AS
SELECT office_id, currency,
       SUM(CASE WHEN entry_type IN ('invoice_charge','adjustment') THEN amount
                WHEN entry_type IN ('collection','credit_note') THEN -amount
                ELSE 0 END) AS balance
FROM office_ledger
GROUP BY office_id, currency;

COMMIT;

-- Application-layer controls still required before production:
-- 1) Server-side RBAC: marketing_viewer cannot write; accounts writes require approved workflow
--    for post-handover changes; refunds require manager + cashier approval.
-- 2) Capacity validation must lock the trip/boat row during assignment to prevent race conditions.
-- 3) External handoff must be created only from explicit user selection; partial booking handoff is allowed.
-- 4) Booking passenger counts must be reconciled against boat and transfer assignments.
-- 5) Dock fee is a separate operational payable per departing boat, never office collection/revenue.
-- 6) Invoice totals, allocations, and ledger posting need atomic application transactions/idempotency.
-- 7) WhatsApp sending requires a connected provider/API and consent/operational policy; this schema only stores templates/outbox.
-- 8) Audit actor is supplied by trusted server code using SET LOCAL app.user_id = '<uuid>'.

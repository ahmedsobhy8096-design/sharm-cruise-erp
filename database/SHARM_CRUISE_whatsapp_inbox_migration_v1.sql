-- SHARM CRUISE ERP — WhatsApp Inbox integration migration v1
-- Adds an auditable intake/review layer. It DOES NOT create bookings automatically.
-- Apply only after the base SHARM_CRUISE_database_schema_v1.sql is installed,
-- reviewed, backed up, and tested in a non-production PostgreSQL environment.

BEGIN;

-- Raw webhook deliveries are retained for troubleshooting and idempotent processing.
CREATE TABLE IF NOT EXISTS whatsapp_webhook_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider text NOT NULL,
  provider_event_id text,
  event_type text NOT NULL,
  payload jsonb NOT NULL,
  payload_sha256 text NOT NULL,
  received_at timestamptz NOT NULL DEFAULT now(),
  processing_status text NOT NULL DEFAULT 'received'
    CHECK (processing_status IN ('received','processed','ignored','failed')),
  processing_error text,
  UNIQUE (provider, payload_sha256)
);
CREATE UNIQUE INDEX IF NOT EXISTS whatsapp_webhook_provider_event_uidx
  ON whatsapp_webhook_events(provider, provider_event_id)
  WHERE provider_event_id IS NOT NULL;

-- Each source group/line is configured explicitly; group metadata is not inferred from its title.
CREATE TABLE IF NOT EXISTS whatsapp_inbox_sources (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider text NOT NULL,
  source_external_id text NOT NULL,
  source_name text NOT NULL,
  source_type text NOT NULL DEFAULT 'group'
    CHECK (source_type IN ('group','direct','forwarded_feed')),
  is_primary_booking_source boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (provider, source_external_id)
);
CREATE UNIQUE INDEX IF NOT EXISTS whatsapp_one_primary_booking_source_uidx
  ON whatsapp_inbox_sources(is_primary_booking_source)
  WHERE is_primary_booking_source = true AND is_active = true;

-- Immutable original message record. Corrections are linked; the original is never overwritten.
CREATE TABLE IF NOT EXISTS whatsapp_inbox_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  source_id uuid NOT NULL REFERENCES whatsapp_inbox_sources(id) ON DELETE RESTRICT,
  webhook_event_id uuid REFERENCES whatsapp_webhook_events(id) ON DELETE RESTRICT,
  provider_message_id text NOT NULL,
  provider_reply_to_message_id text,
  sender_external_id text,
  sender_display_name text,
  message_type text NOT NULL DEFAULT 'text',
  original_text text,
  media_metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  provider_timestamp timestamptz,
  received_at timestamptz NOT NULL DEFAULT now(),
  correction_of_message_id uuid REFERENCES whatsapp_inbox_messages(id) ON DELETE RESTRICT,
  duplicate_of_message_id uuid REFERENCES whatsapp_inbox_messages(id) ON DELETE RESTRICT,
  intake_status text NOT NULL DEFAULT 'new'
    CHECK (intake_status IN ('new','parsed','needs_review','approved','rejected','duplicate','error')),
  extracted_data jsonb NOT NULL DEFAULT '{}'::jsonb,
  extraction_confidence numeric(5,4)
    CHECK (extraction_confidence IS NULL OR extraction_confidence BETWEEN 0 AND 1),
  linked_booking_id uuid REFERENCES bookings(id) ON DELETE RESTRICT,
  reviewed_by uuid REFERENCES app_users(id),
  reviewed_at timestamptz,
  review_note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (source_id, provider_message_id),
  CHECK (original_text IS NOT NULL OR message_type <> 'text'),
  CHECK (intake_status <> 'approved' OR (reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL))
);
CREATE INDEX IF NOT EXISTS whatsapp_inbox_status_received_idx
  ON whatsapp_inbox_messages(intake_status, received_at DESC);
CREATE INDEX IF NOT EXISTS whatsapp_inbox_sender_idx
  ON whatsapp_inbox_messages(sender_external_id, provider_timestamp DESC);
CREATE INDEX IF NOT EXISTS whatsapp_inbox_booking_idx
  ON whatsapp_inbox_messages(linked_booking_id)
  WHERE linked_booking_id IS NOT NULL;

-- Review actions form a history; changing a decision never erases prior decisions.
CREATE TABLE IF NOT EXISTS whatsapp_inbox_review_history (
  id bigserial PRIMARY KEY,
  message_id uuid NOT NULL REFERENCES whatsapp_inbox_messages(id) ON DELETE RESTRICT,
  actor_user_id uuid NOT NULL REFERENCES app_users(id),
  action text NOT NULL CHECK (action IN ('approve','reject','mark_duplicate','link_correction','request_edit','reopen')),
  action_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  note text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS whatsapp_review_history_message_idx
  ON whatsapp_inbox_review_history(message_id, created_at);

-- Provider delivery/status callbacks for outgoing WhatsApp reminders or replies.
CREATE TABLE IF NOT EXISTS whatsapp_delivery_events (
  id bigserial PRIMARY KEY,
  provider text NOT NULL,
  provider_message_id text NOT NULL,
  delivery_status text NOT NULL,
  status_timestamp timestamptz,
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  received_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (provider, provider_message_id, delivery_status, status_timestamp)
);

COMMIT;

-- REQUIRED application behavior (not implemented by SQL alone):
-- 1) Verify webhook signatures before storing events.
-- 2) Store raw payload and acknowledge provider promptly; process asynchronously.
-- 3) Deduplicate by provider event/message IDs and payload hash; retries must not duplicate bookings.
-- 4) Preserve original text, sender, group/source ID, provider timestamp and reply context.
-- 5) Treat corrections as new messages linked to prior messages; never overwrite source text.
-- 6) Parse into extracted_data only. No booking is created until an authorized user approves.
-- 7) On approval, create/link the booking in one DB transaction, assign its Booking Number,
--    and record actor + source message in audit/review history.
-- 8) Reject or quarantine ambiguous/incomplete messages; never guess office, date, hotel or pax.
-- 9) Keep credentials/tokens in a secret manager, never in browser code or this migration.

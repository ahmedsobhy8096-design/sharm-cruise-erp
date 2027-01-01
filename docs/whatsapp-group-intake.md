# SHARM CRUISE WhatsApp Group Intake

## Current implementation

The Edge Function at `supabase/functions/whatsapp-group-webhook/index.ts` accepts Whapi.Cloud incoming-message webhooks, stores messages in the existing `public.whatsapp_messages` table, and creates a review case in `public.whatsapp_intake_cases`. Replies that quote a message already linked to a case are appended to that same case.

It does not create bookings. Each new message becomes a review case automatically; quoted replies are grouped with their parent case. The parser extracts common fields (date, pax/BX, hotel, office, phone, room, pickup and collection) as a starting point. A manager must verify and approve a complete intake case before a booking is created. This avoids creating duplicate or incomplete bookings when a reservation is sent as several group messages.

## Required Edge Function secrets

Set these secrets only after the owner has created and approved a free provider sandbox:

- `WHAPI_WEBHOOK_TOKEN`: a long random value stored as a Supabase Edge Function secret. Whapi's webhook URL can pass it as the `key` query parameter (or as `Authorization` / `X-Webhook-Token` if the provider configuration supports custom headers).
- `WHATSAPP_GROUP_ID`: the exact group chat ID for **Reservation Sharm Cruise Reservation** (usually ends in `@g.us`).
- Supabase supplies `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` to deployed Edge Functions.

The function rejects requests without the configured token, ignores messages from the connected number itself, and accepts only the configured group ID. It uses the existing unique constraint on `whatsapp_messages.external_message_id` to make webhook retries idempotent.

## Provider setup (free sandbox only)

1. Create a Whapi.Cloud free sandbox account and connect the WhatsApp number using Linked Devices / QR.
2. Do not upgrade or enter paid billing details.
3. Keep the connected number as a member of the target group.
4. Configure an HTTPS webhook pointing to the deployed Edge Function URL, with `?key=YOUR_RANDOM_TOKEN` appended to the URL, using the exact same value stored in `WHAPI_WEBHOOK_TOKEN`. Treat this URL as a password and do not share it publicly.
5. Subscribe to incoming `messages.post` events only.
6. Send a harmless test message in the target group and confirm it appears once in WhatsApp Inbox.
7. Confirm messages from other chats and messages sent by the connected number are ignored.

## Safety and limitations

- Linked-device providers are third-party integrations, not Meta's official Cloud API. WhatsApp account restrictions or session disconnections remain possible; test with low volume and keep a manual fallback.
- The provider sandbox's current limits and post-trial pricing must be checked in its dashboard before any upgrade. No paid plan is authorized.
- This endpoint stores original message text and limited metadata. It does not automatically approve a case or create a booking.
- Images, documents and voice notes are recorded as attachment placeholders with their provider metadata; downloading and extracting media is a separate step.
- Never paste provider tokens or QR screenshots into GitHub. Store secrets only in Supabase Edge Function secrets and the provider's webhook settings.

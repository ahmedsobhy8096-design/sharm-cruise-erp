import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function safeEqual(a: string, b: string) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

function messageText(message: Record<string, any>) {
  const body = message.text?.body ?? message.caption ?? message.body;
  if (typeof body === "string" && body.trim()) return body.trim();
  const labels: Record<string, string> = {
    image: "[صورة مرفقة]",
    video: "[فيديو مرفق]",
    document: "[ملف مرفق]",
    audio: "[رسالة صوتية]",
    voice: "[رسالة صوتية]",
    location: "[موقع جغرافي]",
    contact: "[جهة اتصال]",
    sticker: "[ملصق]",
  };
  return labels[String(message.type || "")] || "[رسالة واتساب غير نصية]";
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const webhookToken = Deno.env.get("WHAPI_WEBHOOK_TOKEN") || "";
  const supplied = req.headers.get("authorization") || "";
  if (!webhookToken || !safeEqual(supplied, webhookToken)) {
    return json({ error: "unauthorized" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") || "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
  const allowedGroupId = Deno.env.get("WHATSAPP_GROUP_ID") || "";
  if (!supabaseUrl || !serviceRoleKey || !allowedGroupId) {
    return json({ error: "webhook_not_configured" }, 503);
  }

  let payload: Record<string, any>;
  try {
    payload = await req.json();
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  const messages = Array.isArray(payload.messages) ? payload.messages : [];
  if (!messages.length) return json({ received: 0, stored: 0, ignored: 0 });

  const db = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  let stored = 0;
  let ignored = 0;
  const errors: string[] = [];

  for (const raw of messages) {
    const m = raw as Record<string, any>;
    const groupId = String(m.chat_id || "");
    const externalId = String(m.id || "");
    if (m.from_me === true || groupId !== allowedGroupId || !externalId) {
      ignored++;
      continue;
    }

    const epoch = Number(m.timestamp);
    const sentAt = Number.isFinite(epoch) && epoch > 0
      ? new Date(epoch * 1000).toISOString()
      : new Date().toISOString();

    const row = {
      external_message_id: externalId,
      sender_name: String(m.from_name || m.from || "مرسل غير معروف").slice(0, 160),
      source_group: groupId,
      message_text: messageText(m),
      message_kind: "fragment",
      sent_at: sentAt,
      reply_to_external_id: m.context?.quoted_message?.id || m.context?.id || null,
      intake_case_id: null,
      created_by: null,
      metadata: {
        provider: "whapi.cloud",
        channel_id: payload.channel_id || null,
        chat_id: groupId,
        sender_id: m.from || null,
        message_type: m.type || "unknown",
        from_me: false,
        raw: m,
      },
    };

    const { error } = await db
      .from("whatsapp_messages")
      .upsert(row, { onConflict: "external_message_id", ignoreDuplicates: true });

    if (error) errors.push(error.message);
    else stored++;
  }

  if (errors.length) return json({ received: messages.length, stored, ignored, errors }, 500);
  return json({ received: messages.length, stored, ignored });
});

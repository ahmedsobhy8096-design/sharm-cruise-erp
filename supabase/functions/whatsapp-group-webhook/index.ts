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
    image: "[صورة مرفقة]", video: "[فيديو مرفق]", document: "[ملف مرفق]",
    audio: "[رسالة صوتية]", voice: "[رسالة صوتية]", location: "[موقع جغرافي]",
    contact: "[جهة اتصال]", sticker: "[ملصق]",
  };
  return labels[String(message.type || "")] || "[رسالة واتساب غير نصية]";
}

function parseIntakeText(raw: string) {
  const t = String(raw || "").replace(/[٠-٩]/g, d => "٠١٢٣٤٥٦٧٨٩".indexOf(d))
    .replace(/[۰-۹]/g, d => "۰۱۲۳۴۵۶۷۸۹".indexOf(d));
  const lines = t.split(/\n+/).map(x => x.trim()).filter(Boolean);
  const date = (t.match(/(?:يوم\s*)?(\d{1,2}[\/.-]\d{1,2}[\/.-]\d{4}|\d{4}-\d{2}-\d{2})/) || [])[1] || "";
  let iso = "";
  if (date) {
    if (date.includes("-") && date.indexOf("-") === 4) iso = date;
    else {
      const [d, m, y] = date.split(/[\/.-]/);
      const candidate = `${y}-${m.padStart(2, "0")}-${d.padStart(2, "0")}`;
      if (Number(m) >= 1 && Number(m) <= 12 && Number(d) >= 1 && Number(d) <= 31) iso = candidate;
    }
  }
  const bx = (t.match(/\bBX\s*[:x-]?\s*(\d+)/i) || [])[1];
  const pax = (t.match(/(\d+)\s*(?:px|pax|persons?|شخص|فرد)/i) || [])[1] || bx;
  const adults = (t.match(/(?:adult|adults|بالغين|كبار)\s*[:x-]?\s*(\d+)/i) || [])[1];
  const children = (t.match(/(?:child|children|kids|أطفال|اطفال)\s*[:x-]?\s*(\d+)/i) || [])[1];
  const infants = (t.match(/(?:infant|infants|رضع)\s*[:x-]?\s*(\d+)/i) || [])[1];
  const phone = (t.match(/(?:\+?\d[\d\s()-]{7,}\d)/) || [])[0]?.replace(/[\s()-]/g, "") || "";
  const room = (t.match(/(?:room|غرفة|غرفه|شقه|شقة)\s*[:#-]?\s*([\w\-/]+)/i) || [])[1] || "";
  const pickup = (t.match(/(?:pickup|pick\s*up|بيك\s*اب|ميعاد)\s*[:：]?\s*(\d{1,2}[:：]\d{2})/i) || [])[1]?.replace("：", ":") || "";
  const amount = t.match(/(\d+(?:\.\d+)?)\s*(USD|EUR|GBP|EGP|دولار|يورو|جنيه)/i) || [];
  const hotelLine = lines.find(x => /(hotel|فندق|village|قرية|قريه|resort|شرم|naama|نعمة|نعمه)/i.test(x)) || "";
  const officeLine = lines.find(x => /^(?:باسم\s*[:：-]?\s*.+|office\s*[:：].+|المكتب\s*[:：].+)/i.test(x)) || "";
  const collectionNote = /خالص\s*تحصيل/i.test(t) ? "خالص تحصيل" : (/تحصيل/i.test(t) ? "مذكور تحصيل — راجع التفاصيل" : "");
  const tripType = /private|خاص/i.test(t) ? "private_trip" : (/عشاء|dinner/i.test(t) ? "dinner_cruise" : "");
  return {
    date: iso, pax: pax ? Number(pax) : null,
    adults: adults ? Number(adults) : 0, children: children ? Number(children) : 0, infants: infants ? Number(infants) : 0,
    hotel: hotelLine.replace(/^(hotel|فندق)\s*[:：]?\s*/i, ""),
    room, phone, pickup,
    amount: amount[1] ? Number(amount[1]) : 0,
    currency: /USD|دولار/i.test(amount[2] || "") ? "USD" : /EUR|يورو/i.test(amount[2] || "") ? "EUR" : /GBP/i.test(amount[2] || "") ? "GBP" : "EGP",
    office: officeLine.replace(/^(باسم|office\s*:|المكتب\s*:)/i, "").trim(),
    collectionNote, tripType, raw,
  };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const webhookToken = Deno.env.get("WHAPI_WEBHOOK_TOKEN") || "";
  const supplied = req.headers.get("authorization") || req.headers.get("x-webhook-token") || new URL(req.url).searchParams.get("key") || "";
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

    const { data: existing, error: lookupError } = await db
      .from("whatsapp_messages")
      .select("id,intake_case_id")
      .eq("external_message_id", externalId)
      .maybeSingle();
    if (lookupError) { errors.push(lookupError.message); continue; }
    if (existing) { ignored++; continue; }

    const { data: inserted, error: insertError } = await db
      .from("whatsapp_messages")
      .insert(row)
      .select("id")
      .single();
    if (insertError) { errors.push(insertError.message); continue; }

    let caseId: string | null = null;
    const replyId = String(row.reply_to_external_id || "");
    if (replyId) {
      const { data: parent, error: parentError } = await db
        .from("whatsapp_messages")
        .select("intake_case_id")
        .eq("external_message_id", replyId)
        .maybeSingle();
      if (parentError) errors.push(parentError.message);
      else caseId = parent?.intake_case_id || null;
    }

    const parsed = parseIntakeText(row.message_text);
    if (caseId) {
      const { data: priorCase, error: caseReadError } = await db
        .from("whatsapp_intake_cases")
        .select("raw_summary,extraction_data")
        .eq("id", caseId)
        .maybeSingle();
      if (caseReadError) errors.push(caseReadError.message);
      else {
        const combined = [priorCase?.raw_summary, row.message_text].filter(Boolean).join("\n");
        const merged = parseIntakeText(combined);
        const { error: caseUpdateError } = await db.from("whatsapp_intake_cases").update({
          trip_date: merged.date || null, office_name: merged.office || null, hotel_name: merged.hotel || null,
          pax: merged.pax, adults: merged.adults, children: merged.children, infants: merged.infants,
          room: merged.room || null, client_phone: merged.phone || null, pickup_time: merged.pickup || null,
          amount: merged.amount, currency: merged.currency, collection_note: merged.collectionNote || null,
          trip_type: merged.tripType || null, raw_summary: combined, extraction_data: merged, status: "needs_review",
        }).eq("id", caseId);
        if (caseUpdateError) errors.push(caseUpdateError.message);
      }
    } else {
      const { data: newCase, error: caseInsertError } = await db.from("whatsapp_intake_cases").insert({
        status: "needs_review", trip_date: parsed.date || null, office_name: parsed.office || null,
        hotel_name: parsed.hotel || null, pax: parsed.pax, adults: parsed.adults,
        children: parsed.children, infants: parsed.infants, room: parsed.room || null,
        client_phone: parsed.phone || null, pickup_time: parsed.pickup || null,
        amount: parsed.amount, currency: parsed.currency, collection_note: parsed.collectionNote || null,
        trip_type: parsed.tripType || null, raw_summary: row.message_text, extraction_data: parsed,
      }).select("id").single();
      if (caseInsertError) errors.push(caseInsertError.message);
      else caseId = newCase.id;
    }

    if (caseId) {
      const { error: linkError } = await db.from("whatsapp_messages")
        .update({ intake_case_id: caseId }).eq("id", inserted.id);
      if (linkError) errors.push(linkError.message);
    }
    stored++;
  }

  if (errors.length) return json({ received: messages.length, stored, ignored, errors }, 500);
  return json({ received: messages.length, stored, ignored });
});

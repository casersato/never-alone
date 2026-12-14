// NEVER ALONE — push-уведомления через Firebase Cloud Messaging.
//
// Как работает: любое уведомление создаётся сервером в таблице public.notifications.
// Database Webhook (INSERT на notifications) вызывает эту функцию, она находит токены
// устройств получателя и отправляет push.
//
// Секреты функции (Supabase → Edge Functions → push → Secrets):
//   FCM_SERVICE_ACCOUNT  — JSON сервисного аккаунта Firebase целиком
//   PUSH_WEBHOOK_SECRET  — длинная случайная строка; тот же заголовок x-webhook-secret в вебхуке
// SUPABASE_URL и SUPABASE_SERVICE_ROLE_KEY Supabase подставляет автоматически —
// они существуют только на сервере и никогда не попадают в APK.

import { createClient } from "npm:@supabase/supabase-js@2";
import { buildMessage, getAccessToken, isDeadToken, type ServiceAccount } from "./fcm.ts";

Deno.serve(async (req: Request) => {
  const secret = Deno.env.get("PUSH_WEBHOOK_SECRET") ?? "";
  if (!secret || req.headers.get("x-webhook-secret") !== secret) {
    return new Response("forbidden", { status: 403 });
  }

  let payload: { type?: string; table?: string; record?: Record<string, unknown> };
  try {
    payload = await req.json();
  } catch {
    return new Response("bad request", { status: 400 });
  }
  const record = payload.record;
  if (payload.type !== "INSERT" || payload.table !== "notifications" || !record?.recipient_id) {
    return Response.json({ skipped: true });
  }

  let sa: ServiceAccount;
  try {
    sa = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT") ?? "{}");
  } catch {
    return Response.json({ error: "FCM_SERVICE_ACCOUNT is not valid JSON" }, { status: 500 });
  }
  if (!sa.client_email || !sa.private_key || !sa.project_id) {
    return Response.json({ skipped: "FCM_SERVICE_ACCOUNT not configured" });
  }

  const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  const { data: tokens, error } = await supabase
    .from("device_tokens")
    .select("token")
    .eq("user_id", record.recipient_id as string);
  if (error) return Response.json({ error: error.message }, { status: 500 });
  if (!tokens || tokens.length === 0) return Response.json({ sent: 0 });

  const accessToken = await getAccessToken(sa);
  let sent = 0;
  const dead: string[] = [];
  for (const { token } of tokens) {
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
      body: JSON.stringify(buildMessage(token, record)),
    });
    if (res.ok) {
      sent++;
    } else {
      const body = await res.text();
      if (isDeadToken(res.status, body)) dead.push(token);
      console.warn("FCM error", res.status, body);
    }
  }
  if (dead.length > 0) {
    await supabase.from("device_tokens").delete().in("token", dead);
  }
  return Response.json({ sent, removed: dead.length });
});

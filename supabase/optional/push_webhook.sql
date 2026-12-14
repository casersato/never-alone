-- Необязательно (только для push через Firebase). Вебхук: новое уведомление →
-- Edge Function «push». Удобнее создать его в интерфейсе:
--   Database → Webhooks → Create a new hook
--     Table: notifications, Events: Insert
--     Type: Supabase Edge Functions → push, Method: POST
--     HTTP Headers: x-webhook-secret = <тот же PUSH_WEBHOOK_SECRET>
--
-- Или выполните этот SQL, заменив <PROJECT_REF> и <PUSH_WEBHOOK_SECRET>
-- (сначала включите Database Webhooks в Integrations, чтобы появилась схема supabase_functions).

create or replace trigger never_alone_push
  after insert on public.notifications
  for each row execute function supabase_functions.http_request(
    'https://<PROJECT_REF>.supabase.co/functions/v1/push',
    'POST',
    '{"Content-Type":"application/json","x-webhook-secret":"<PUSH_WEBHOOK_SECRET>"}',
    '{}',
    '5000'
  );

// Проверка подписи JWT и формата сообщения FCM.
// Node 22+: node --experimental-strip-types supabase/functions/push/fcm_test.ts
// Deno:     deno run supabase/functions/push/fcm_test.ts
import { buildMessage, isDeadToken, signJwt } from "./fcm.ts";

function assert(cond: unknown, msg: string): void {
  if (!cond) throw new Error("ТЕСТ ПРОВАЛЕН: " + msg);
  console.log("OK  " + msg);
}

function fromB64url(s: string): Uint8Array {
  const b64 = s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4);
  const bin = atob(b64);
  return Uint8Array.from(bin, (c) => c.charCodeAt(0));
}

const pair = await crypto.subtle.generateKey(
  { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" },
  true,
  ["sign", "verify"],
);
const pkcs8 = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
let bin = "";
for (const b of pkcs8) bin += String.fromCharCode(b);
const pem = "-----BEGIN PRIVATE KEY-----\n" + btoa(bin).replace(/(.{64})/g, "$1\n") + "\n-----END PRIVATE KEY-----\n";

// В JSON сервисного аккаунта переносы строк приходят как \n — проверяем и это
const sa = { client_email: "push@never-alone.iam.gserviceaccount.com", private_key: pem.replace(/\n/g, "\\n"), project_id: "never-alone" };
const jwt = await signJwt(sa, 1_800_000_000);
const [h, p, s] = jwt.split(".");
const header = JSON.parse(new TextDecoder().decode(fromB64url(h)));
const claims = JSON.parse(new TextDecoder().decode(fromB64url(p)));
assert(header.alg === "RS256" && header.typ === "JWT", "заголовок JWT RS256");
assert(claims.iss === sa.client_email && claims.aud === "https://oauth2.googleapis.com/token", "issuer и audience");
assert(claims.scope === "https://www.googleapis.com/auth/firebase.messaging", "scope FCM");
assert(claims.exp - claims.iat === 3600, "срок действия 1 час");
const valid = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", pair.publicKey, fromB64url(s), new TextEncoder().encode(`${h}.${p}`));
assert(valid, "подпись проверяется публичным ключом");

const msg = buildMessage("tok123", {
  id: "n1",
  type: "request_pending",
  title: "Новое начисление ждёт одобрения",
  body: "Officer1 → Player1: +1 500 очков",
  data: { request_id: "r1", count: 3 },
});
assert(msg.message.token === "tok123", "токен устройства");
assert(msg.message.notification.title.startsWith("Новое начисление"), "заголовок на русском");
assert(msg.message.data.request_id === "r1" && msg.message.data.count === "3", "data — только строки");
assert(msg.message.android.notification.icon === "ic_stat_notify", "иконка уведомления NEVER ALONE");
assert(isDeadToken(404, "") && isDeadToken(400, '{"errorCode":"UNREGISTERED"}') && !isDeadToken(500, "oops"), "удаление недействительных токенов");
console.log("ВСЕ ТЕСТЫ PUSH ПРОЙДЕНЫ");

// Отправка через Firebase Cloud Messaging HTTP v1: подпись JWT сервисного
// аккаунта (RS256) и сборка сообщения. Без внешних зависимостей.

export interface ServiceAccount {
  client_email: string;
  private_key: string;
  project_id: string;
}

export interface NotificationRecord {
  id?: string;
  type?: string;
  title?: string;
  body?: string;
  data?: Record<string, unknown> | null;
}

const SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
const TOKEN_URL = "https://oauth2.googleapis.com/token";

function base64url(input: ArrayBuffer | Uint8Array | string): string {
  const bytes = typeof input === "string"
    ? new TextEncoder().encode(input)
    : input instanceof Uint8Array
    ? input
    : new Uint8Array(input);
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToDer(pem: string): Uint8Array {
  const body = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const bin = atob(body);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

/** JWT для обмена на OAuth-токен Google. */
export async function signJwt(sa: ServiceAccount, nowSec: number = Math.floor(Date.now() / 1000)): Promise<string> {
  const header = { alg: "RS256", typ: "JWT" };
  const claims = { iss: sa.client_email, scope: SCOPE, aud: TOKEN_URL, iat: nowSec, exp: nowSec + 3600 };
  const unsigned = `${base64url(JSON.stringify(header))}.${base64url(JSON.stringify(claims))}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(sa.private_key.replace(/\\n/g, "\n")),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  return `${unsigned}.${base64url(signature)}`;
}

export async function getAccessToken(sa: ServiceAccount): Promise<string> {
  const assertion = await signJwt(sa);
  const res = await fetch(TOKEN_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  const json = await res.json();
  if (!res.ok || !json.access_token) {
    throw new Error(`OAuth token error: ${res.status} ${JSON.stringify(json)}`);
  }
  return json.access_token as string;
}

/** Сообщение FCM: заголовок, текст, данные (только строки), иконка NEVER ALONE. */
export function buildMessage(token: string, record: NotificationRecord) {
  const data: Record<string, string> = { type: String(record.type ?? ""), notification_id: String(record.id ?? "") };
  for (const [k, v] of Object.entries(record.data ?? {})) {
    if (v !== null && v !== undefined) data[k] = typeof v === "string" ? v : JSON.stringify(v);
  }
  return {
    message: {
      token,
      notification: { title: record.title ?? "NEVER ALONE", body: record.body ?? "" },
      data,
      android: {
        priority: "HIGH",
        notification: { icon: "ic_stat_notify", color: "#8B5CF6", sound: "default" },
      },
    },
  };
}

/** Токен больше не действителен — его нужно удалить. */
export function isDeadToken(status: number, body: string): boolean {
  return status === 404 || body.includes("UNREGISTERED") || body.includes("registration-token-not-registered");
}

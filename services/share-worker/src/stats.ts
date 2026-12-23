const DAY_MS = 86_400_000;
/** Days start at midnight UTC+8, where the app's people mostly are. */
const OFFSET_MS = 8 * 3_600_000;

export function statsDay(now = Date.now()): string {
  return new Date(now + OFFSET_MS).toISOString().slice(0, 10);
}

/** When the next stats day starts (ms). */
export function nextDayStart(now = Date.now()): number {
  return Math.floor((now + OFFSET_MS) / DAY_MS) * DAY_MS + DAY_MS - OFFSET_MS;
}

/** [day] moved by [days] (calendar arithmetic on YYYY-MM-DD). */
export function addDays(day: string, days: number): string {
  return new Date(Date.parse(`${day}T00:00:00Z`) + days * DAY_MS).toISOString().slice(0, 10);
}

const encoder = new TextEncoder();

function hex(bytes: ArrayBuffer, take: number): string {
  return [...new Uint8Array(bytes).slice(0, take)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

// Keep only one completed string-key import per isolate. Match the secret
// exactly so rotation cannot reuse the previous key; never retain a Promise.
let hmacMemo: { secret: string; key: CryptoKey } | null = null;

export async function hmacHex(key: string | CryptoKey, message: string, bytes: number): Promise<string> {
  let k: CryptoKey;
  if (typeof key !== 'string') {
    k = key;
  } else if (hmacMemo?.secret === key) {
    k = hmacMemo.key;
  } else {
    k = await crypto.subtle.importKey('raw', encoder.encode(key), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
    hmacMemo = { secret: key, key: k };
  }
  return hex(await crypto.subtle.sign('HMAC', k, encoder.encode(message)), bytes);
}

export function resetStatsMemo(): void {
  hmacMemo = null;
}

export const COMMON: Record<string, string> = {
  'X-Content-Type-Options': 'nosniff',
  'Referrer-Policy': 'no-referrer',
  'X-Robots-Tag': 'noindex, nofollow',
  'Strict-Transport-Security': 'max-age=31536000',
};

export interface Ctx {
  waitUntil(promise: Promise<unknown>): void;
}

/** Syntax only. The cursor only advances, including through empty list members. */
function validTagList(value: string, tags?: string[]): boolean {
  if (value === '*') return true;
  let i = 0;
  let found = false;
  while (i < value.length) {
    while (value[i] === ' ' || value[i] === '\t' || value[i] === ',') i++;
    if (i === value.length) break;
    if (value.startsWith('W/', i)) i += 2;
    const start = i;
    if (value[i++] !== '"') return false;
    while (i < value.length && value[i] !== '"') {
      const c = value.charCodeAt(i++);
      if (!(c === 0x21 || c >= 0x23 && c <= 0x7e || c >= 0x80 && c <= 0xff)) return false;
    }
    if (i === value.length) return false;
    i++;
    tags?.push(value.slice(start, i));
    found = true;
    while (value[i] === ' ' || value[i] === '\t') i++;
    if (i < value.length && value[i] !== ',') return false;
  }
  return found;
}

/** Weak cache comparison of complete opaque tags. A comma or '*' inside one
 *  quoted tag is data, not a list separator or wildcard. Malformed lists never partially match.
 */
export function matchesEtag(value: string | null | undefined, etag: string): boolean {
  if (value == null) return false;
  const text = value.replace(/^[ \t]+|[ \t]+$/g, ''), tags: string[] = [];
  return validTagList(text, tags) && (text === '*' || tags.includes(etag.replace(/^W\//, '')));
}

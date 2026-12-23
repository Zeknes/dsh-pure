// In-memory stand-ins for the Worker's bindings (just what src/ uses).
import { readFileSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { extname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import type { Env } from '../src/env';
import worker from '../src/index';

interface Stored {
  bytes: Uint8Array;
  uploaded: Date;
  customMetadata: Record<string, string>;
  contentType?: string;
  cacheControl?: string;
}

export class FakeBucket {
  objects = new Map<string, Stored>();
  now = () => new Date();

  gets: { key: string; range?: unknown }[] = [];

  async head(key: string) {
    const o = this.objects.get(key);
    return o
      ? { key, size: o.bytes.byteLength, uploaded: o.uploaded, customMetadata: o.customMetadata, httpEtag: `"${key.length}-${o.bytes.byteLength}"` }
      : null;
  }

  /** R2's range semantics: offset / length / suffix; past the end throws. */
  async get(key: string, options?: { range?: { offset?: number; length?: number; suffix?: number } }) {
    this.gets.push({ key, range: options?.range });
    const o = this.objects.get(key);
    if (!o) return null;
    let bytes = o.bytes;
    const r = options?.range;
    if (r) {
      if (r.suffix !== undefined) bytes = bytes.slice(Math.max(0, bytes.byteLength - r.suffix));
      else {
        const start = r.offset ?? 0;
        if (start >= o.bytes.byteLength) throw new Error('get: The requested range is not satisfiable. (10039)');
        bytes = bytes.slice(start, r.length !== undefined ? start + r.length : undefined);
      }
    }
    return {
      key,
      size: o.bytes.byteLength,
      uploaded: o.uploaded,
      customMetadata: o.customMetadata,
      httpEtag: `"${key.length}-${o.bytes.byteLength}"`,
      body: new Blob([bytes]).stream(),
      text: async () => new TextDecoder().decode(o.bytes),
    };
  }

  async put(key: string, value: Uint8Array | string, options: { onlyIf?: Headers; customMetadata?: Record<string, string>; httpMetadata?: { contentType?: string; cacheControl?: string } }) {
    // The create-once condition used by uploads; other R2 conditions are not modeled.
    if (options.onlyIf?.get('If-None-Match') === '*' && this.objects.has(key)) return null;
    const stored: Stored = {
      bytes: typeof value === 'string' ? new TextEncoder().encode(value) : new Uint8Array(value),
      uploaded: this.now(),
      customMetadata: options.customMetadata ?? {},
      contentType: options.httpMetadata?.contentType,
      cacheControl: options.httpMetadata?.cacheControl,
    };
    this.objects.set(key, stored);
    return { key, size: stored.bytes.byteLength, uploaded: stored.uploaded };
  }

  async delete(key: string) {
    this.objects.delete(key);
  }
}

export class FakeKv {
  values = new Map<string, string>();
  /** Options of every put, by key (expirationTtl…). */
  options = new Map<string, unknown>();
  failWrites = false;
  failReads = false;

  async get(key: string) {
    if (this.failReads) throw new Error('kv read');
    return this.values.get(key) ?? null;
  }

  async put(key: string, value: string, options?: unknown) {
    if (this.failWrites) throw new Error('kv write');
    this.values.set(key, value);
    this.options.set(key, options);
  }
}

const TYPES: Record<string, string> = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.txt': 'text/plain; charset=utf-8',
};

/** Workers Static Assets with html_handling "none": exact paths only. */
export const fakeAssets = {
  root: fileURLToPath(new URL('../public', import.meta.url)),
  async fetch(request: Request): Promise<Response> {
    const path = decodeURIComponent(new URL(request.url).pathname);
    if (path.includes('..') || path.endsWith('/')) return new Response('nope', { status: 404 });
    try {
      const bytes = await readFile(join(this.root, path));
      return new Response(bytes, { status: 200, headers: { 'Content-Type': TYPES[extname(path)] ?? 'application/octet-stream', ETag: '"x"' } });
    } catch {
      return new Response('nope', { status: 404 });
    }
  },
};

/** The config's `"run_worker_first"` and public/'s _redirects and _headers, read once. */
let site: { workerFirst: RegExp[]; rewrites: Map<string, string>; headers: Map<string, [string, string][]> } | undefined;
function readSite() {
  const jsonc = readFileSync(new URL('../wrangler.jsonc', import.meta.url), 'utf8')
    .replace(/"(?:\\.|[^"\\])*"|\/\/[^\n]*/g, (m) => (m.startsWith('"') ? m : ''))
    .replace(/,(\s*[}\]])/g, '$1');
  const patterns: string[] = JSON.parse(jsonc).assets.run_worker_first;
  const glob = (p: string) => new RegExp('^' + p.replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '.*') + '$');
  const file = (name: string) => readFileSync(join(fakeAssets.root, name), 'utf8').split('\n').filter(Boolean);
  const headers = new Map<string, [string, string][]>();
  let rule: [string, string][] = [];
  for (const line of file('_headers')) {
    if (!line.startsWith(' ')) headers.set(line, (rule = []));
    else rule.push(line.trim().split(/: (.*)/).slice(0, 2) as [string, string]);
  }
  const rewrites = new Map(file('_redirects').map((l) => l.split(' ')).filter((r) => r[2] === '200').map((r) => [r[0]!, r[1]!]));
  return { workerFirst: patterns.map(glob), rewrites, headers };
}

const siteConfig = () => (site ??= readSite());

/** [path] goes to the Worker before any file is looked up (wrangler.jsonc). */
export function workerFirst(path: string): boolean {
  return siteConfig().workerFirst.some((re) => re.test(path));
}

/** Cloudflare in front of the Worker, as wrangler dev's asset server does
 *  it: a run_worker_first path goes to the Worker; else a rewrite from
 *  _redirects, then a file at the exact path is served with that path's
 *  _headers rule (405 to other methods); anything else goes to the Worker. */
export async function serve(request: Request, env: Env, ctx = makeCtx().ctx): Promise<Response> {
  const path = new URL(request.url).pathname;
  const { rewrites, headers: rules } = siteConfig();
  if (!workerFirst(path)) {
    const res = await fakeAssets.fetch(new Request(new URL(rewrites.get(path) ?? path, request.url)));
    if (res.ok) {
      const headers = new Headers(res.headers);
      for (const [k, v] of rules.get(path) ?? []) headers.set(k, v);
      if (request.method !== 'GET' && request.method !== 'HEAD') return new Response(null, { status: 405, headers });
      return new Response(request.method === 'HEAD' ? null : res.body, { status: 200, headers });
    }
  }
  return worker.fetch(request, env, ctx);
}

export function makeEnv(overrides: Partial<Env> = {}) {
  const dl = new FakeBucket();
  const kv = new FakeKv();
  const env = {
    ASSETS: fakeAssets,
    DL: dl as unknown as R2Bucket,
    QUOTA: kv as unknown as KVNamespace,
    ...overrides,
  } satisfies Env;
  return { env, dl, kv };
}

export function makeCtx() {
  const pending: Promise<unknown>[] = [];
  return {
    ctx: { waitUntil: (p: Promise<unknown>) => void pending.push(p), passThroughOnException: () => {} } as unknown as ExecutionContext,
    settle: () => Promise.all(pending),
  };
}

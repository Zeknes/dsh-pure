#!/usr/bin/env node
// Exercise the local Worker without publishing or following the release redirect.
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const worker = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const port = 8700 + Math.floor(Math.random() * 200);
const state = mkdtempSync(join(process.env.SMOKE_TMP ?? tmpdir(), 'dshgo-share-'));
const dev = spawn(
  'npx',
  ['wrangler', 'dev', '--local', '--ip', '127.0.0.1', '--port', String(port), '--persist-to', join(state, 'persist'),
    '--show-interactive-dev-session=false'],
  { cwd: worker, env: { ...process.env, CLOUDFLARE_API_TOKEN: '', WRANGLER_SEND_METRICS: 'false' }, stdio: ['ignore', 'pipe', 'pipe'] },
);
let output = '';
dev.stdout.on('data', (d) => (output += d));
dev.stderr.on('data', (d) => (output += d));

function stop(code) {
  dev.kill('SIGTERM');
  rmSync(state, { recursive: true, force: true });
  process.exit(code);
}

const base = `http://127.0.0.1:${port}`;
const deadline = Date.now() + 90_000;
for (;;) {
  if (dev.exitCode !== null || Date.now() > deadline) {
    console.error('smoke: wrangler dev did not start\n' + output);
    stop(1);
  }
  try {
    const res = await fetch(`${base}/robots.txt`);
    if (res.ok) break;
  } catch {}
  await new Promise((r) => setTimeout(r, 500));
}

try {
  const retired = await fetch(`${base}/api/v1/c`, { method: 'POST', body: 'test' });
  if (retired.status !== 404) throw new Error(`public share route still active: ${retired.status}`);

  const page = await fetch(`${base}/download`, { redirect: 'manual' });
  if (page.status !== 302 || page.headers.get('location') !== 'https://github.com/Zeknes/dsh-pure/releases') {
    throw new Error(`unexpected download target: ${page.status}`);
  }
  for (const path of ['/beta', '/beta/update.json', '/update.json', '/api/github/stars', '/download/get', '/api/usage/v1']) {
    if ((await fetch(base + path, { redirect: 'manual' })).status !== 404) throw new Error(`${path} is back`);
  }
  console.log('smoke: all passed');
  stop(0);
} catch (e) {
  console.error('smoke: FAILED', e?.message ?? e, '\n--- wrangler output ---\n' + output.slice(-4000));
  stop(1);
}

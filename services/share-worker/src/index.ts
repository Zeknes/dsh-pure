// The site and plugin market. Pure releases are hosted only on GitHub.

import { json } from './api';
import type { Env } from './env';
import { isMarketPath, market, publishMarket } from './market';
import { isMarketStatsPath, marketStats, publishMarketStats } from './market-stats';
export { MarketStats } from './market-stats';
import type { Ctx } from './files';
import { notFound, redirect } from './site';

async function route(request: Request, env: Env, ctx: Ctx): Promise<Response> {
  const url = new URL(request.url);
  const path = url.pathname;
  const method = request.method;

  if (isMarketStatsPath(path)) return marketStats(request, env, ctx);
  if (path.startsWith('/api/')) return json(404, { error: 'not_found' });
  if (isMarketPath(path)) return market(request, env, ctx);
  if (method !== 'GET' && method !== 'HEAD') return new Response(null, { status: 405, headers: { Allow: 'GET, HEAD' } });
  if (path === '/download' || path === '/download/') return redirect('https://github.com/Zeknes/dsh-pure/releases');
  // The site's files never get here (wrangler.jsonc assets): no such file, or a hidden one.
  return notFound();
}

export default {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    try {
      return await route(request, env, ctx);
    } catch (e) {
      console.error('unhandled', e instanceof Error ? e.message : String(e));
      return json(500, { error: 'internal' });
    }
  },
  async scheduled(_controller: ScheduledController, env: Env): Promise<void> {
    await Promise.all([publishMarket(env), publishMarketStats(env)]);
  },
} satisfies ExportedHandler<Env>;

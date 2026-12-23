import type { RateLimiter } from './limits';

export interface Env {
  /** HTTPS publication root; defaults to dsh-go-market GitHub Pages. */
  MARKET_SOURCE_URL?: string;
  MARKET_STATS?: DurableObjectNamespace;
  MARKET_STATS_LIMIT?: RateLimiter;
  MARKET_STATS_SECRET?: string;
  ASSETS: { fetch(request: Request): Promise<Response> };
  /** Published market files and the last successfully fetched catalog. */
  DL: R2Bucket;
  QUOTA?: KVNamespace;
}

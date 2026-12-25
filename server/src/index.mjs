import { page } from './page.mjs';
import { toRows } from './stats.mjs';

const MAX_BODY = 16_384;
const RANGES = [7, 30, 90];

export default {
  async fetch(request, env) {
    const { pathname, searchParams } = new URL(request.url);
    const ingest = request.method === 'POST' && pathname === '/v1/report';
    const dashboard = request.method === 'GET' && pathname === '/';
    if (!ingest && !dashboard) return new Response('Not found', { status: 404 });

    // The address is only a short-lived rate-limit key. It is never stored.
    const ip = request.headers.get('cf-connecting-ip') ?? 'local';
    const { success } = await env.LIMIT.limit({ key: `${pathname} ${ip}` });
    if (!success) return new Response('Too many requests', { status: 429 });

    return ingest ? report(request, env) : show(request, env, searchParams);
  },
};

const dayString = (ms) => new Date(ms).toISOString().slice(0, 10);

async function report(request, env) {
  const length = request.headers.get('content-length');
  if (!length || !(Number(length) <= MAX_BODY)) {
    return new Response('Too large', { status: 413 });
  }
  const body = await request.text();
  if (body.length > MAX_BODY) return new Response('Too large', { status: 413 });
  let parsed;
  try {
    parsed = toRows(JSON.parse(body));
  } catch {
    parsed = null;
  }
  if (!parsed) return new Response('Bad report', { status: 400 });
  await env.DB.prepare(
    `INSERT INTO stats (day, platform, version, name, bucket, n)
     SELECT ?1, ?2, ?3, value ->> 0, value ->> 1, value ->> 2 FROM json_each(?4) WHERE true
     ON CONFLICT DO UPDATE SET n = n + excluded.n`,
  )
    .bind(dayString(Date.now()), parsed.platform, parsed.version, JSON.stringify(parsed.rows))
    .run();
  return new Response(null, { status: 204 });
}

async function allowed(request, env) {
  const [scheme, value] = (request.headers.get('authorization') ?? '').split(' ');
  if (!env.DASH_PASSWORD || scheme !== 'Basic' || !value) return false;
  let given;
  try {
    given = atob(value).split(':').slice(1).join(':');
  } catch {
    return false;
  }
  const hash = (text) => crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return crypto.subtle.timingSafeEqual(await hash(given), await hash(env.DASH_PASSWORD));
}

async function show(request, env, params) {
  if (!(await allowed(request, env))) {
    return new Response('Password needed', {
      status: 401,
      headers: { 'www-authenticate': 'Basic realm="Farly stats"' },
    });
  }
  const days = RANGES.find((d) => d === Number(params.get('days'))) ?? 30;
  const platform = params.get('platform') ?? '';
  const version = params.get('version') ?? '';
  const dates = Array.from({ length: days }, (_, i) =>
    dayString(Date.now() - (days - 1 - i) * 86_400_000),
  );
  const [totals, versions] = await env.DB.batch([
    env.DB.prepare(
      `SELECT day, name, bucket, SUM(n) AS n FROM stats
       WHERE day >= ?1 AND (?2 = '' OR platform = ?2) AND (?3 = '' OR version = ?3)
       GROUP BY day, name, bucket`,
    ).bind(dates[0], platform, version),
    env.DB.prepare('SELECT DISTINCT version FROM stats WHERE day >= ?1').bind(dates[0]),
  ]);
  const html = page({
    rows: totals.results,
    versions: versions.results.map((r) => r.version),
    dates, days, ranges: RANGES, platform, version,
  });
  return new Response(html, {
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': 'no-store',
      'content-security-policy':
        "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'",
    },
  });
}

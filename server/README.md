# Farly stats server

A Cloudflare Worker with a D1 database, on the free plan. It adds each app report into
daily totals and serves a password-protected dashboard at `/`.

```bash
cd server
npx wrangler@4.177.0 login
npx wrangler@4.177.0 d1 create farly-stats      # put the id in wrangler.jsonc
npx wrangler@4.177.0 d1 execute farly-stats --remote --file schema.sql
npx wrangler@4.177.0 deploy
npx wrangler@4.177.0 secret put DASH_PASSWORD   # any user name works with it
```

Live at https://farly-stats.getfarly.workers.dev. Release builds report there: see `_statsEndpoint`
in `lib/state/app_stats.dart`. After changing the server, only `deploy` is needed.

Tests: `node --test server/`. The endpoint is public, so anyone could send made-up numbers.
Keep request logging off: the privacy policy says IP addresses are not stored.

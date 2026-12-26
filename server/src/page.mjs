import { BRANDS, TIMINGS, quantile } from './stats.mjs';

const esc = (v) =>
  String(v).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
const num = (n) => n.toLocaleString('en-US');
const pct = (part, whole, digits = 0) =>
  whole ? `${((part * 100) / whole).toFixed(digits)}%` : '–';
const ms = (v) => (v === null ? '–' : v >= 1000 ? `${v / 1000} s` : `${v} ms`);

const css = `
:root { color-scheme: dark; --ink: #0b1412; --panel: #14231f; --line: #2a3834;
  --cream: #f3eee6; --muted: #a9b8b0; --bar: #d99a4e; }
* { box-sizing: border-box; }
body { margin: 0 auto; max-width: 1080px; padding: 24px 20px 56px; background: var(--ink);
  color: var(--cream); font: 15px/1.5 -apple-system, "Segoe UI", Roboto, sans-serif; }
h1 { font-size: 26px; margin: 0; } h2 { font-size: 16px; margin: 0 0 2px; }
.sub { color: var(--muted); font-size: 13px; margin: 0 0 16px; }
form { display: flex; flex-wrap: wrap; gap: 10px; margin: 16px 0 20px; align-items: end; }
label { color: var(--muted); font-size: 12px; display: grid; gap: 4px; }
select, button { font: inherit; color: var(--cream); background: var(--panel);
  border: 1px solid var(--line); border-radius: 10px; padding: 8px 12px; }
.tiles, .cards { display: grid; gap: 14px; margin-bottom: 14px; }
.tiles { grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); }
.cards { grid-template-columns: repeat(auto-fit, minmax(min(100%, 420px), 1fr)); }
.box { background: var(--panel); border: 1px solid var(--line); border-radius: 16px;
  padding: 18px; min-width: 0; }
.tile b { display: block; font-size: 28px; line-height: 1.2; }
.tile span { color: var(--muted); font-size: 13px; }
.days { display: flex; align-items: flex-end; gap: 2px; height: 160px;
  border-bottom: 1px solid var(--line); }
.day { flex: 1; height: 100%; display: flex; align-items: flex-end; justify-content: center;
  position: relative; }
.day i { width: 100%; max-width: 24px; background: var(--bar); border-radius: 4px 4px 0 0; }
.day:hover, .day:focus { background: #ffffff0f; outline: none; }
.day:hover::after, .day:focus::after { content: attr(data-tip); position: absolute; top: 0;
  left: 50%; transform: translateX(-50%); background: var(--ink); border: 1px solid var(--line);
  border-radius: 8px; padding: 4px 8px; font-size: 12px; white-space: nowrap; z-index: 1; }
.day:first-child::after { left: 0; transform: none; }
.day:last-child::after { left: auto; right: 0; transform: none; }
.axis { display: flex; justify-content: space-between; color: var(--muted); font-size: 12px;
  margin-top: 6px; }
table { width: 100%; border-collapse: collapse; font-variant-numeric: tabular-nums; }
th { color: var(--muted); font-size: 12px; font-weight: 500; text-align: right; }
td { text-align: right; } th:first-child, td:first-child { text-align: left; }
th, td { padding: 6px 0 6px 10px; border-top: 1px solid var(--line); }
th:first-child, td:first-child { padding-left: 0; overflow-wrap: anywhere; }
thead th { border: 0; }
.bar { width: 34%; } .bar i { display: block; height: 10px; background: var(--bar);
  border-radius: 0 4px 4px 0; min-width: 2px; }
`;

const options = (list, chosen) =>
  list
    .map(([value, label]) =>
      `<option value="${esc(value)}"${value === chosen ? ' selected' : ''}>${esc(label)}</option>`)
    .join('');

const tile = (value, label) =>
  `<div class="box tile"><b>${value}</b><span>${label}</span></div>`;

/** A table whose first number also draws a bar, so every chart has its values. */
function card(title, sub, heads, rows) {
  const max = Math.max(...rows.map((r) => r.size), 1);
  const body = rows.map((r) =>
    `<tr><td>${esc(r.name)}</td>
     <td class="bar"><i style="width:${((r.size * 100) / max).toFixed(1)}%"></i></td>
     ${r.cells.map((c) => `<td>${c}</td>`).join('')}</tr>`);
  const table = `<table><thead><tr><th>${heads[0]}</th><th></th>
    ${heads.slice(1).map((h) => `<th>${h}</th>`).join('')}</tr></thead>
    <tbody>${body.join('')}</tbody></table>`;
  return `<section class="box"><h2>${title}</h2><p class="sub">${sub}</p>
    ${rows.length ? table : '<p class="sub">Nothing reported yet.</p>'}</section>`;
}

export function page({ rows, versions, dates, days, ranges, platform, version }) {
  const count = {};
  const timing = {};
  const active = {};
  for (const { day, name, bucket, n } of rows) {
    if (bucket >= 0) (timing[name] ??= []).push([bucket, n]);
    else count[name] = (count[name] ?? 0) + n;
    if (name === 'Reports') active[day] = n;
  }
  const c = (name) => count[name] ?? 0;
  const sum = (prefix) => BRANDS.reduce((total, b) => total + c(`${prefix}, ${b}`), 0);
  const connected = sum('Connected');
  const attempts = connected + sum('Connect failed');
  const peak = Math.max(...dates.map((d) => active[d] ?? 0), 1);
  const today = active[dates.at(-1)] ?? 0;

  const daily = dates.map((d) => {
    const n = active[d] ?? 0;
    const tip = `${d}: ${num(n)}`;
    return `<div class="day" tabindex="0" data-tip="${tip}" aria-label="${tip}">
      <i style="height:${((n * 100) / peak).toFixed(1)}%"></i></div>`;
  });

  const brands = BRANDS.map((b) => {
    const ok = c(`Connected, ${b}`);
    const failed = c(`Connect failed, ${b}`);
    return { name: b, size: ok, cells: [num(ok), num(failed), pct(ok, ok + failed)], ok: ok + failed };
  }).filter((r) => r.ok).sort((a, b) => b.size - a.size);

  const speed = TIMINGS.filter((name) => timing[name]).map((name) => {
    const p90 = quantile(timing[name], 0.9);
    return { name, size: p90, cells: [ms(quantile(timing[name], 0.5)), ms(p90)] };
  });

  const list = (names) =>
    names.filter((name) => c(name)).map((name) => ({ name, size: c(name), cells: [num(c(name))] }))
      .sort((a, b) => b.size - a.size);

  const shared = 'People who turned sharing off are not counted';
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex"><title>Farly stats</title><style>${css}</style></head><body>
<h1>Farly stats</h1><p class="sub">${shared}. Days are UTC.</p>
<form>
  <label>Period<select name="days">
    ${options(ranges.map((d) => [d, `Last ${d} days`]), days)}</select></label>
  <label>Platform<select name="platform">
    ${options([['', 'All'], ['iOS', 'iOS'], ['android', 'Android']], platform)}</select></label>
  <label>Version<select name="version">
    ${options([['', 'All'], ...versions.sort().map((v) => [v, v])], version)}</select></label>
  <button>Apply</button>
</form>
<div class="tiles">
  ${tile(num(today), 'Active phones today')}
  ${tile(num(c('Installs')), 'New phones')}
  ${tile(pct(connected, attempts), 'Connections that worked')}
  ${tile(pct(c('Keys failed'), c('Keys sent') + c('Keys failed'), 1), 'Key presses that failed')}
  ${tile(pct(c('Slow frames'), c('Frames'), 1), 'Slow frames')}
</div>
<section class="box" style="margin-bottom:14px"><h2>Active phones per day</h2>
  <p class="sub">Highest day: ${num(Math.max(...dates.map((d) => active[d] ?? 0)))}</p>
  <div class="days">${daily.join('')}</div>
  <div class="axis"><span>${dates[0]}</span><span>${dates.at(-1)}</span></div></section>
<div class="cards">
  ${card('TV brands', 'Bar shows connections that worked',
    ['Brand', 'Worked', 'Failed', 'Success'], brands)}
  ${card('Speed', 'Bar shows the slow end: 9 in 10 are faster than this',
    ['What', 'Typical', '9 in 10'], speed)}
  ${card('What people do', 'Totals for the period', ['Action', 'Times'],
    list(['App starts', 'Keys sent', 'Apps opened', 'Text typed', 'Scans, found', 'TV off or away']))}
  ${card('What goes wrong', 'Fix the longest bar first', ['Problem', 'Times'],
    list(Object.keys(count).filter((n) => n.startsWith('Error ') ||
      ['Connection dropped', 'Keys failed', 'Scans, nothing found', 'Scans, stopped early']
        .includes(n) || n.startsWith('Connect failed'))))}
</div></body></html>`;
}

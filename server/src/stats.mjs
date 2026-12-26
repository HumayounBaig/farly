// What a report may contain. Anything else is dropped, never stored.
export const BRANDS = ['Samsung', 'LG', 'Roku', 'Android TV', 'Apple TV', 'Chromecast', 'Sony'];
const COUNTS = new Set([
  'App starts', 'Frames', 'Slow frames',
  'Scans, found', 'Scans, nothing found', 'Scans, stopped early',
  'Connection dropped', 'TV off or away', 'Keys sent', 'Keys failed', 'Apps opened', 'Text typed',
  ...BRANDS.flatMap((b) => [`Connected, ${b}`, `Connect failed, ${b}`]),
]);
export const TIMINGS = ['App start', 'Scan', 'Key press', ...BRANDS.map((b) => `Connect, ${b}`)];
// Other types count as "Error other", so made-up names cannot fill the database.
const ERRORS = new Set([
  'ArgumentError', 'AssertionError', 'ClientException', 'ConcurrentModificationError', 'Exception',
  'FileSystemException', 'FlutterError', 'FormatException', 'HandshakeException', 'HttpException',
  'IndexError', 'LateError', 'MissingPluginException', 'NoSuchMethodError', 'OSError',
  'PlatformException', 'RangeError', 'SocketException', 'StateError', 'TimeoutException',
  'TypeError', 'UnimplementedError', 'UnsupportedError', 'WebSocketChannelException',
  'WebSocketException',
]);
const BUCKETS = [
  10, 25, 50, 75, 100, 150, 200, 300, 400, 500, 750, 1000, 1500, 2000, 3000, 5000, 8000,
  15000, 30000, 60000,
];

const isObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const isCount = (v) => Number.isInteger(v) && v >= 0;

/** Turns one report into rows to add to the daily totals, or null if it is malformed. */
export function toRows(report) {
  if (!isObject(report) || !['iOS', 'android'].includes(report.platform)) return null;
  const { counts, timings } = report;
  if (!isObject(counts) || !isObject(timings)) return null;
  const version = /^\d{1,2}\.\d{1,2}\.\d{1,2}$/.test(report.version) ? report.version : 'unknown';
  const rows = [['Reports', -1, 1]];
  if (report.first === true) rows.push(['Installs', -1, 1]);
  let otherErrors = 0;
  for (const [name, n] of Object.entries(counts)) {
    if (!isCount(n) || n === 0) continue;
    if (COUNTS.has(name)) rows.push([name, -1, Math.min(n, 5_000_000)]);
    else if (name.startsWith('Error ')) {
      const type = name.slice(6).replace(/^_/, '');
      if (!ERRORS.has(type)) otherErrors += Math.min(n, 1000);
      else rows.push([`Error ${type}`, -1, Math.min(n, 5_000_000)]);
    }
  }
  if (otherErrors) rows.push(['Error other', -1, otherErrors]);
  for (const name of TIMINGS) {
    if (!Array.isArray(timings[name])) continue;
    const buckets = new Map();
    for (const ms of timings[name].slice(0, 50)) {
      if (!isCount(ms)) continue;
      const bucket = BUCKETS.find((b) => ms <= b) ?? BUCKETS.at(-1);
      buckets.set(bucket, (buckets.get(bucket) ?? 0) + 1);
    }
    for (const [bucket, n] of buckets) rows.push([name, bucket, n]);
  }
  return { platform: report.platform, version, rows };
}

/** Upper bound in ms that a share [q] of the samples stay under. */
export function quantile(buckets, q) {
  const sorted = [...buckets].sort((a, b) => a[0] - b[0]);
  const total = sorted.reduce((sum, [, n]) => sum + n, 0);
  let seen = 0;
  for (const [bucket, n] of sorted) if ((seen += n) >= total * q) return bucket;
  return null;
}

import assert from 'node:assert/strict';
import test from 'node:test';
import { page } from './src/page.mjs';
import { quantile, toRows } from './src/stats.mjs';

const report = (extra) => ({ platform: 'iOS', version: '1.0.2', counts: {}, timings: {}, ...extra });

test('keeps known names and drops everything else', () => {
  const { rows, version } = toRows(report({
    first: true,
    counts: { 'Keys sent': 4, 'Connected, Roku': 1, 'Den TV 192.168.1.2': 9, 'Error _TypeError': 1, 'Error Made<Up>': 2,
      'Apps opened': -3, 'Text typed': 1.5 },
    timings: { 'Key press': [10, 11, 99999], 'My TV': [5] },
  }));
  assert.equal(version, '1.0.2');
  assert.deepEqual(rows, [
    ['Reports', -1, 1], ['Installs', -1, 1], ['Keys sent', -1, 4], ['Connected, Roku', -1, 1],
    ['Error TypeError', -1, 1], ['Error other', -1, 2], ['Key press', 10, 1], ['Key press', 25, 1], ['Key press', 60000, 1],
  ]);
});

test('refuses malformed reports', () => {
  for (const bad of [null, [], 'x', report({ platform: 'web' }), report({ counts: null }), report({ timings: [] })]) {
    assert.equal(toRows(bad), null);
  }
  assert.equal(toRows(report({ version: '<script>' })).version, 'unknown');
});

test('quantile returns the bucket holding that share', () => {
  const buckets = [[500, 1], [50, 8], [100, 1]];
  assert.equal(quantile(buckets, 0.5), 50);
  assert.equal(quantile(buckets, 0.9), 100);
  assert.equal(quantile([], 0.5), null);
});

test('page renders empty and escapes filters', () => {
  const html = page({ rows: [], versions: ['"><script>'], dates: ['2026-12-26'], days: 7,
    ranges: [7], platform: '', version: '' });
  assert.ok(!html.includes('<script>'));
  assert.ok(html.includes('Nothing reported yet.'));
});

import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import test from 'node:test';

import {assess, dataset, filename, modes, period} from '../../docs/codelab-data.mjs';
import {parseCSV} from '../../docs/evidence/csv.mjs';

const evidence = new URL('../../docs/evidence/', import.meta.url);
const read = (file) => parseCSV(readFileSync(new URL(file, evidence), 'utf8'));
const trials = (name) => modes.flatMap((mode) => [1, 2, 3].map((trial) =>
  read(`priority-${name}/${filename(mode, trial)}`)));
const original = dataset(trials('original'), 720);
const rerun = dataset(trials('rerun'), 720);

test('opening requests display the same RTT but different verdicts', () => {
  const a = original.row('fixed', 3, 644);
  const b = original.row('fixed', 3, 345);
  for (const row of [a, b]) assert.equal((row.round_trip_ns / 1e6).toFixed(3), '6.203');
  assert.equal(Math.abs(a.round_trip_ns - b.round_trip_ns), 109);
  assert.deepEqual(assess([a, b]), [b]);
});

test('original and rerun checks recover the recorded counts and matching states', () => {
  for (const data of [original, rerun]) {
    assert.equal(data.stateMatch, true);
    for (const mode of modes) assert.equal(data.timed(mode).length, 1800);
  }
  const originalFixed = original.timed('fixed');
  assert.equal(assess(originalFixed, 'round_trip_ns').length, 0);
  const sorted = originalFixed.map((row) => row.completion_ns).sort((a, b) => a - b);
  assert.equal((sorted[Math.ceil(0.99 * sorted.length) - 1] / 1e6).toFixed(3), '7.788');
  for (const [budget, fixed, inherit] of [[1e7, 0, 0], [period, 5, 0], [8e6, 9, 0], [2e6, 1800, 25]]) {
    assert.equal(assess(originalFixed, 'completion_ns', budget).length, fixed);
    assert.equal(assess(original.timed('inherit'), 'completion_ns', budget).length, inherit);
  }
  const [miss] = assess(rerun.timed('fixed'));
  assert.equal(assess(rerun.timed('fixed')).length, 1);
  assert.equal(assess(rerun.timed('inherit')).length, 0);
  assert.deepEqual([miss.trial, miss.step], [1, 318]);
  assert.deepEqual([miss.dispatch_ns, miss.round_trip_ns, miss.completion_ns, miss.completion_ns - period]
    .map((ns) => (ns / 1e6).toFixed(3)), ['1.915', '6.738', '8.653', '0.320']);
});

test('application markers show the reply order in all 720 requests', () => {
  modes.forEach((mode, index) => {
    const rows = read(`trace/${mode}.csv`);
    assert.equal(rows.length, 360);
    rows.forEach((row, step) => {
      assert.equal(row.step, step);
      assert.ok(row.reply_us >= row.dispatch_us && row.load_us >= row.dispatch_us);
    });
    assert.equal(rows.filter((row) => row.reply_us < row.load_us).length, index * 360);
    const row = rows[100];
    assert.equal(row.reply_us - row.dispatch_us, index ? 272 : 6258);
    assert.equal(row.load_us - row.dispatch_us, index ? 285 : 15);
  });
});

test('invalid evidence is rejected and checker exit codes distinguish the outcomes', () => {
  const copy = trials('original');
  copy[3].splice(120, 1);
  assert.throws(() => dataset(copy, 720), /expected 720 samples/);

  const tool = new URL('check_deadlines.py', import.meta.url);
  const dir = new URL('priority-original/', evidence);
  const check = (path, mode) => spawnSync('python3', [tool.pathname, '--results', path, '--mode', mode], {encoding: 'utf8'});
  assert.equal(check(dir.pathname, 'fixed').status, 3);
  assert.equal(check(dir.pathname, 'inherit').status, 0);
  const temp = mkdtempSync(join(tmpdir(), 'codelab-check-'));
  try {
    cpSync(dir, temp, {recursive: true});
    const file = join(temp, filename('inherit', 1));
    const lines = readFileSync(file, 'utf8').split('\n');
    lines.splice(121, 1);
    writeFileSync(file, lines.join('\n'));
    const result = check(temp, 'inherit');
    assert.equal(result.status, 2);
    assert.match(result.stderr, /INVALID EVIDENCE/);
  } finally {
    rmSync(temp, {recursive: true});
  }
});

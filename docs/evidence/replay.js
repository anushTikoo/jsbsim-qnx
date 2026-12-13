'use strict';

const byId = (id) => document.getElementById(id);
const periodNs = 1e9 / 120;
const strike = 16;

async function csv(path) {
  const result = await fetch(path);
  if (!result.ok) throw new Error(`Missing data: ${path}`);
  const [header, ...lines] = (await result.text()).trim().split(/\r?\n/);
  const keys = header.split(',');
  return lines.map((line) => Object.fromEntries(
    line.split(',').map((value, index) => [keys[index], Number(value)])));
}

function plotClimb(runs, selected) {
  const canvas = byId('climb');
  const ctx = canvas.getContext('2d');
  const left = 80, top = 42, right = 1094, bottom = 360;
  const duration = runs[0].at(-1).Time;
  const x = (time) => left + time / duration * (right - left);
  const peak = Math.ceil(Math.max(...runs.flatMap((run) => run.map((row) => Math.abs(row.climb_ft_s)))) / 10) * 10;
  const y = (rate) => top + (peak - rate) / (2 * peak) * (bottom - top);

  function line(x1, y1, x2, y2, color, width = 1) {
    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.lineTo(x2, y2);
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.stroke();
  }

  ctx.clearRect(0, 0, canvas.width, canvas.height);
  ctx.font = '23px system-ui';
  ctx.fillStyle = '#405664';
  ctx.fillText('Climb rate (ft/s)', left, 27);
  ctx.textAlign = 'right';
  for (let rate = -peak; rate <= peak; rate += 10) {
    line(left, y(rate), right, y(rate), rate === 0 ? '#405664' : '#d6e1e2', 2);
    ctx.fillText(rate, left - 12, y(rate) + 7);
  }
  ctx.textAlign = 'center';
  for (let time = 0; time <= duration; time += 4) {
    ctx.fillText(`${time} s`, x(time), bottom + 35);
  }
  ctx.setLineDash([8, 7]);
  line(x(8), top, x(8), bottom, '#405664', 2);
  line(x(strike), top, x(strike), bottom, '#405664', 2);
  ctx.setLineDash([]);
  line(x(selected.Time), top, x(selected.Time), bottom, '#7b969e', 2);
  runs.forEach((run, index) => {
    ctx.beginPath();
    run.forEach((row, step) => {
      const draw = step === 0 ? ctx.moveTo : ctx.lineTo;
      draw.call(ctx, x(row.Time), y(row.climb_ft_s));
    });
    ctx.strokeStyle = index === 0 ? '#117269' : '#a43f28';
    ctx.lineWidth = 4;
    ctx.stroke();
    const row = run.find(({Time}) => Time === selected.Time);
    ctx.beginPath();
    ctx.arc(x(row.Time), y(row.climb_ft_s), 6, 0, 2 * Math.PI);
    ctx.fillStyle = ctx.strokeStyle;
    ctx.fill();
  });
}

async function start() {
  const [baseline, reduced, ...trials] = await Promise.all([
    csv('climb-baseline/measurements.csv'),
    csv('climb-reduced-throttle/measurements.csv'),
    ...[1, 2, 3].map((trial) => csv(`priority-original/loaded-${trial}-priority-fixed.csv`)),
  ]);

  const slider = byId('sample');
  slider.max = baseline.length - 1;
  function showClimb() {
    const sample = slider.valueAsNumber;
    const {Time} = baseline[sample];
    byId('time').value = `${Time.toFixed(1)} s`;
    for (const [name, row] of [['baseline', baseline[sample]], ['reduced', reduced[sample]]]) {
      const verdict = Time === strike ? (row.climb_ft_s > 0 ? ' · PASS' : ' · FAIL') : '';
      byId(name).textContent = `${row.climb_ft_s.toFixed(2)} ft/s${verdict}`;
      byId(`${name}-agl`).textContent = `${row.agl_ft.toFixed(1)} ft above ground`;
    }
    plotClimb([baseline, reduced], baseline[sample]);
  }

  byId('check').addEventListener('click', () => {
    slider.value = baseline.findIndex(({Time}) => Time === strike);
    showClimb();
  });
  slider.addEventListener('input', showClimb);
  slider.value = baseline.findIndex(({Time}) => Time === strike);
  slider.disabled = byId('check').disabled = false;
  showClimb();

  const misses = trials.flatMap((rows, index) => rows.slice(120)
    .filter(({completion_ns}) => completion_ns > periodNs)
    .map((row) => ({...row, trial: index + 1})));
  const select = byId('miss');
  misses.forEach(({trial, step}, index) => select.add(new Option(`Trial ${trial}, step ${step}`, index)));
  function showMiss() {
    const row = misses[Number(select.value)];
    for (const [field, key] of [['wake', 'dispatch_ns'], ['exchange', 'round_trip_ns'], ['reply', 'completion_ns']]) {
      byId(field).textContent = `${(row[key] / 1e6).toFixed(3)} ms`;
    }
  }
  select.value = misses.findIndex(({trial, step}) => trial === 3 && step === 345);
  select.disabled = false;
  select.addEventListener('change', showMiss);
  showMiss();
}

start().catch((error) => {
  const message = byId('error');
  message.textContent = location.protocol === 'file:'
    ? 'Open the replay through the local HTTP server described in the evidence README.'
    : error.message;
  message.hidden = false;
});

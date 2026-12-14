import {assess, period} from '../codelab-data.mjs';
import {ms} from './deadline-timeline.mjs';

export function sampleGrid(root) {
  root.innerHTML = `<div class="sample-groups">${[1, 2, 3].map((trial) =>
    `<div><small>Trial ${trial} · 600 samples</small><canvas width="450" height="300" aria-hidden="true" data-trial="${trial}"></canvas></div>`).join('')}</div>
    <div class="controls">
      <label>Inspect trial <select name="inspect-trial"><option>1</option><option>2</option><option>3</option></select></label>
      <label>Step <input name="inspect-step" type="number" min="120" max="719" value="120"></label>
      <button type="button" data-miss="-1">Previous miss</button><button type="button" data-miss="1">Next miss</button>
    </div><p class="sample-readout" role="status"></p>
    <details class="sample-distribution" hidden><summary>Inspect the fixed-priority distribution</summary><div></div></details>`;
  const trial = root.querySelector('select');
  const step = root.querySelector('input');
  const output = root.querySelector('.sample-readout');
  const canvases = [...root.querySelectorAll('canvas')];
  const missButtons = [...root.querySelectorAll('[data-miss]')];
  let rows, field, misses;
  function draw() {
    const current = (Number(trial.value) - 1) * 600 + step.valueAsNumber - 120;
    const row = step.validity.valid ? rows[current] : undefined;
    output.textContent = row ? `Trial ${row.trial}, step ${row.step} · Before send ${ms(row.dispatch_ns)} ms · RTT ${ms(row.round_trip_ns)} ms · Completion ${ms(row.completion_ns)} ms · ${misses.includes(row) ? 'LATE' : 'WITHIN SELECTED INTERVAL'}` : 'Choose a timed step from 120 through 719.';
    for (const canvas of canvases) {
      const ctx = canvas.getContext('2d');
      const offset = (Number(canvas.dataset.trial) - 1) * 600;
      ctx.clearRect(0, 0, 450, 300);
      for (let n = 0; n < 600; n++) {
        const index = offset + n;
        const x = n % 30 * 15;
        const y = Math.floor(n / 30) * 15;
        const late = rows[index][field] > period;
        ctx.fillStyle = late ? '#f09571' : '#63988e';
        ctx.fillRect(x + 1, y + 1, 12, 12);
        if (late) {
          ctx.fillStyle = '#341c17';
          ctx.fillRect(x + 6, y + 3, 2, 8);
        }
        if (row && index === current) {
          ctx.strokeStyle = '#ffffff';
          ctx.strokeRect(x + .5, y + .5, 13, 13);
        }
      }
    }
  }
  for (const control of [trial, step]) control.addEventListener('input', draw);
  for (const canvas of canvases) canvas.onclick = (event) => {
    const bounds = canvas.getBoundingClientRect();
    const col = Math.min(29, Math.max(0, Math.floor((event.clientX - bounds.left) / bounds.width * 30)));
    const row = Math.min(19, Math.max(0, Math.floor((event.clientY - bounds.top) / bounds.height * 20)));
    trial.value = canvas.dataset.trial;
    step.value = 120 + row * 30 + col;
    draw();
  };
  for (const button of missButtons) button.onclick = () => {
    const current = rows[(Number(trial.value) - 1) * 600 + +step.value - 120];
    const next = Number(button.dataset.miss) > 0
      ? misses.find((row) => rows.indexOf(row) > rows.indexOf(current)) ?? misses[0]
      : misses.findLast((row) => rows.indexOf(row) < rows.indexOf(current)) ?? misses.at(-1);
    trial.value = next.trial;
    step.value = next.step;
    draw();
  };
  return {
    update(samples, measurement) {
      root.hidden = false;
      rows = samples;
      field = measurement;
      misses = assess(rows, field);
      missButtons.forEach((button) => { button.disabled = !misses.length; });
      draw();
      root.querySelector('.sample-groups').animate([{opacity: .65}, {opacity: 1}],
        {duration: matchMedia('(prefers-reduced-motion: reduce)').matches ? 0 : 420});
    },
    distribution(samples) {
      const sorted = samples.map((row) => row.completion_ns).sort((a, b) => a - b);
      const p99 = sorted[Math.ceil(sorted.length * .99) - 1];
      const x = (index) => 37 + index / (sorted.length - 1) * 663;
      const y = (ns) => 112 - ns / 1e7 * 98;
      const details = root.querySelector('.sample-distribution');
      details.hidden = false;
      details.querySelector('div').innerHTML = `<svg viewBox="0 0 720 135" role="img" aria-label="Sorted completion times. p99 ${ms(p99)} milliseconds. Five samples above deadline.">
        <path d="M37 13V112H700" fill="none" stroke="#71888e"/>
        <path d="M37 ${y(period)}H700" fill="none" stroke="#f6be84" stroke-dasharray="5 4"/>
        <polyline fill="none" stroke="#afd9c5" stroke-width="2" points="${sorted.map((ns, i) => `${x(i).toFixed(2)},${y(ns).toFixed(2)}`).join(' ')}"/>
        <circle cx="${x(Math.ceil(sorted.length * .99) - 1)}" cy="${y(p99)}" r="4" fill="#fff"/>
        <text x="40" y="109" fill="#d7e7e3" font-size="12">0 ms</text><text x="37" y="130" fill="#d7e7e3" font-size="12">Lowest</text>
        <text x="659" y="130" fill="#d7e7e3" font-size="12">Highest</text></svg>
        <p>p99 ${ms(p99)} ms · Deadline ${ms(period)} ms · 5 of 1,800 exceeded the deadline.</p>`;
    },
  };
}

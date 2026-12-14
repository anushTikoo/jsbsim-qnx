import {aircraftView, positions} from './aircraft.mjs';
import {ms, timeline} from './deadline-timeline.mjs';
import {playback} from './motion.mjs';
import {assess, modes, rate} from '../codelab-data.mjs';

export function flightReplay(root, data, {trial, step, budget, onSample}) {
  root.innerHTML = `<div class="replay-layout"><div>
    <div class="replay-aircraft"></div>
    <div class="scrub"><label>Flight time <input type="range" min="0" max="719"></label>
      <button type="button" data-play>Play</button>
      <label>Speed <select name="speed"><option value="1">1×</option><option value=".25">¼×</option></select></label>
      <button type="button" data-signature>Trial 3 · step 345</button>
      <button type="button" data-jump="-1">Previous miss</button><button type="button" data-jump="1">Next miss</button></div>
    <p class="replay-position"></p>
  </div><div class="replay-side">
    <label>Timing display <select name="replay-mode"><option value="both">Compare both modes</option>
      <option value="fixed">Fixed priority</option><option value="inherit">Inheritance</option></select></label>
    <p class="replay-match"></p>
    <dl class="telemetry">${['Airspeed', 'Altitude MSL', 'Roll', 'Pitch', 'Heading', 'Controller time'].map((label) => `<div><dt>${label}</dt><dd></dd></div>`).join('')}</dl>
    <div class="instrument"><div class="replay-timing"></div>
      <div class="timing-key"><span><i class="before"></i>Before send</span><span><i></i>Round trip</span><span><i class="late"></i>Over deadline</span></div></div>
  </div></div>`;
  const viewport = aircraftView(root.querySelector('.replay-aircraft'));
  const range = root.querySelector('input[type=range]');
  const mode = root.querySelector('[name=replay-mode]');
  const speed = root.querySelector('[name=speed]');
  const values = root.querySelectorAll('dd');
  const buttons = [...root.querySelectorAll('[data-jump]')];
  let cache = '';
  let track = [];
  let misses = [];
  let previousBudget;
  let updateKey;
  let fractional = 0;

  function seek(index) {
    step.value = index;
    onSample();
  }
  const pause = playback(root, (elapsed) => {
    fractional += elapsed * rate * +speed.value / 1000;
    const delta = Math.floor(fractional);
    fractional -= delta;
    if (delta) seek(Math.min(719, +range.value + delta));
    return +range.value < 719;
  }, 32);
  root.querySelector('[data-play]').addEventListener('click', () => {
    if (root.dataset.playing === 'true' && +range.value === 719) seek(0);
  });
  range.addEventListener('input', () => { pause(); seek(+range.value); });
  mode.addEventListener('change', () => { pause(); onSample(); });
  root.querySelector('[data-signature]').onclick = () => { pause(); trial.value = 3; seek(345); };
  for (const button of buttons) button.onclick = () => {
    pause();
    const current = +step.value;
    const next = Number(button.dataset.jump) > 0
      ? misses.find((index) => index > current) ?? misses[0]
      : misses.findLast((index) => index < current) ?? misses.at(-1);
    seek(next);
  };
  return {
    pause,
    update() {
      const trialNumber = +trial.value;
      const stepNumber = step.valueAsNumber;
      const selection = mode.value === 'both' ? modes : [mode.value];
      const flightMode = data.stateMatch ? 'fixed' : selection[0];
      const key = flightMode + trialNumber;
      if (key !== cache) {
        cache = key;
        const rows = Array.from({length: 720}, (_, i) => data.row(flightMode, trialNumber, i));
        track = positions(rows);
        viewport.path(track, Math.min(...track.map((point) => point[1])) - 8, (index) => { pause(); seek(index); });
      }
      const row = data.row(flightMode, trialNumber, stepNumber);
      const fixed = data.row('fixed', trialNumber, stepNumber);
      const inherit = data.row('inherit', trialNumber, stepNumber);
      const flight = [row.airspeed_kt.toFixed(2) + ' kt', row.altitude_ft.toFixed(2) + ' ft',
        row.roll_deg.toFixed(2) + '°', row.pitch_deg.toFixed(2) + '°', row.heading_deg.toFixed(2) + '°',
        (mode.value === 'inherit' ? ms(inherit.completion_ns) : ms(fixed.completion_ns)) + ' ms'];
      values.forEach((item, i) => { item.textContent = flight[i]; });
      range.value = stepNumber;
      range.setAttribute('aria-valuetext', `Step ${stepNumber}, ${row.time_s.toFixed(3)} seconds`);
      root.querySelector('.replay-position').textContent =
        `Trial ${trialNumber} · step ${stepNumber} · ${row.time_s.toFixed(3)} s · ${stepNumber < 120 ? 'Warm-up' : 'Timed sample'}`;
      root.querySelector('.replay-match').textContent = data.stateMatch ? 'MATCH · Identical recorded aircraft state' : 'DIFFERS · Recorded aircraft states';
      const marksKey = trialNumber + mode.value;
      if (previousBudget !== budget() || marksKey !== updateKey) {
        previousBudget = budget();
        updateKey = marksKey;
        misses = [...new Set(selection.flatMap((configuration) =>
          assess(Array.from({length: 600}, (_, i) => data.row(configuration, trialNumber, i + 120)), 'completion_ns', budget())
            .map((miss) => miss.step)))].sort((a, b) => a - b);
        buttons.forEach((button) => { button.disabled = !misses.length; });
      }
      viewport.sample(row, track[stepNumber]);
      viewport.marks(misses);
      timeline(root.querySelector('.replay-timing'), selection.map((m) => m === 'fixed' ? fixed : inherit), {
        labels: selection.map((m) => m === 'fixed' ? 'Fixed priority' : 'Inheritance'),
        budget: budget(),
      });
    },
  };
}

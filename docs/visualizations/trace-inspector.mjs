import {playback} from './motion.mjs';

const modes = ['Fixed priority', 'Inheritance'];
const marks = [['dispatch_us', 'Dispatch', 'dispatch'], ['reply_us', 'Reply', 'reply'], ['load_us', 'Competing marker', 'competing']];
const toMicros = (parts) => +parts[1] * 1e6 + +parts[2] * 1e3 + +parts[3];
const timestamp = /^t:(\d+)\.(\d+)\.(\d+)us/;

export function parseScheduler(text) {
  const rows = text.trim().split('\n').filter((line) => timestamp.test(line));
  const client = rows.find((line) => line.includes('THREPLY'))?.match(/pid:(\d+)/)?.[1];
  const start = toMicros(rows[0].match(timestamp));
  return rows.map((line) => {
    const elapsed = toMicros(line.match(timestamp)) - start;
    const state = line.match(/THREAD:(\w+)\s+pid:(\d+) tid:(\d+) priority:(\d+)/);
    const event = line.match(/EVENT:(70[013])/);
    let description;
    if (state) {
      const [, action, pid, id, priority] = state;
      const thread = pid === client ? 'Controller' : id === '2' ? 'Competing task' : 'JSBSim server';
      description = `${thread} · P${priority} · ${action}`;
    } else {
      description = {'700': 'Controller dispatch', '701': 'Controller received reply', '703': 'Competing task marker'}[event?.[1]];
    }
    return {elapsed, line, description};
  });
}

export function traceInspector(root, trials, selectStep) {
  root.innerHTML = `<div class="instrument">
    <div class="trace-overview"></div>
    <div class="trace-lens">
      <div class="controls"><label>Magnify <select aria-label="Trace configuration to magnify"><option value="1">Inheritance</option><option value="0">Fixed priority</option></select></label>
      <button type="button" data-lens-step="-1">Previous event</button><button type="button" data-lens-step="1">Next event</button>
      <button type="button" data-reset-lens>Fit end markers</button></div>
      <label>Move inspection window <input type="range" min="0" step="1" aria-label="Trace window center"></label>
      <div class="trace-detail"></div>
    </div>
  </div><details class="trace-scheduler" hidden><summary>Inspect the recorded scheduler events at step 100</summary>
    <div class="instrument recorded-events"></div></details>`;
  const overview = root.querySelector('.trace-overview');
  const detail = root.querySelector('.trace-detail');
  const mode = root.querySelector('select');
  const center = root.querySelector('input[type=range]');
  const scheduler = root.querySelector('.trace-scheduler');
  let rows, dial, centerValue, span;
  let active = 1;
  let traceInitialized = false;

  const markerSet = (row) => marks.map(([key, name, type]) => ({name, type, value: row[key] - row.dispatch_us}));
  const axis = (events, low, high) => `<div class="trace-axis">${events.filter(({value}) => value >= low && value <= high)
    .map(({name, type, value}) => `<button type="button" class="trace-pin ${type}" data-event="${value}" title="${name} +${value} µs"
      aria-label="${name} plus ${value} microseconds" style="left:${(value - low) / (high - low) * 100}%"></button>`).join('')}</div>`;
  function drawDetail() {
    const current = markerSet(rows[active]);
    const low = Math.max(0, centerValue - span / 2);
    const high = Math.max(low + span, centerValue + span / 2);
    const inside = current.map(({value}) => value >= low && value <= high);
    const relative = (value) => 100 * value / Number(center.max);
    const viewport = overview.querySelector(`[data-lane="${active}"] .trace-axis`);
    overview.querySelectorAll('.trace-window').forEach((region) => region.remove());
    viewport?.insertAdjacentHTML('beforeend', `<span class="trace-window" aria-hidden="true"
      style="left:${relative(low)}%;width:${relative(Math.max(0, Math.min(Number(center.max), high) - low))}%"></span>`);
    detail.innerHTML = `<strong>${modes[active]} · magnified</strong>${axis(current, low, high)}
      <div class="trace-event-key">${current.map(({name, type, value}, i) => inside[i]
        ? `<span><i class="${type}"></i>${name} +${value} µs</span>` : '').join('')}</div>
      <div class="timing-scale"><span>+${low} µs</span><span>${span} µs window</span><span>+${high} µs</span></div>
      <small>${current.slice(1).map(({name, value}) => name + ' +' + value + ' µs').join(' · ')} · ${Math.abs(current[2].value - current[1].value)} µs apart</small>`;
    center.value = centerValue;
    center.setAttribute('aria-valuetext', `Centered near ${centerValue} microseconds`);
  }
  function fit() {
    const current = markerSet(rows[active]);
    const ends = current.slice(1).map(({value}) => value);
    const separation = Math.abs(ends[0] - ends[1]);
    span = 2 * Math.ceil((Math.max(80, separation * 1.28)) / 2);
    centerValue = Math.round((ends[0] + ends[1]) / 2);
    dial = 1;
    drawDetail();
  }
  function focusEvent(index) {
    active = index;
    mode.value = index;
  }
  overview.addEventListener('click', (event) => {
    const pin = event.target.closest('[data-event]');
    if (!pin) return;
    focusEvent(+pin.closest('[data-lane]').dataset.lane);
    span = 80;
    centerValue = +pin.dataset.event;
    drawDetail();
    detail.querySelector(`[data-event="${centerValue}"]`)?.focus({preventScroll: true});
  });
  detail.addEventListener('click', (event) => {
    if (!event.target.matches('[data-event]')) return;
    span = 80;
    centerValue = +event.target.dataset.event;
    drawDetail();
    detail.querySelector(`[data-event="${centerValue}"]`)?.focus();
  });
  mode.onchange = () => { focusEvent(+mode.value); fit(); };
  center.oninput = () => { centerValue = +center.value; drawDetail(); };
  root.querySelector('[data-reset-lens]').onclick = fit;
  for (const button of root.querySelectorAll('[data-lens-step]')) button.onclick = () => {
    const ordered = markerSet(rows[active]).sort((a, b) => a.value - b.value);
    dial = (dial + +button.dataset.lensStep + ordered.length) % ordered.length;
    centerValue = ordered[dial].value;
    span = 80;
    drawDetail();
  };

  scheduler.addEventListener('toggle', async () => {
    if (!scheduler.open || traceInitialized) return;
    traceInitialized = true;
    const panel = scheduler.querySelector('.recorded-events');
    try {
      const events = await Promise.all(['fixed', 'inherit'].map(async (name) => {
        const response = await fetch(new URL(`../evidence/trace/step-100-${name}.txt`, import.meta.url));
        if (!response.ok) throw new Error('The step-100 scheduler excerpt could not be loaded.');
        return parseScheduler(await response.text());
      }));
      panel.innerHTML = `<div class="controls"><label>Trace <select><option value="0">Fixed priority</option><option value="1">Inheritance</option></select></label>
        <button type="button" data-play>Play</button><button type="button" data-next>Next scheduler event</button><button type="button" data-reset>Reset</button></div>
        <p aria-live="polite"></p><input type="range" aria-label="Recorded scheduler event" min="0" value="0">
        <pre class="trace-raw" tabindex="0"></pre><small>Step 100 · CPU 1 · Selected scheduler and application events · Event-based playback</small>`;
      const controls = panel.querySelector('select');
      const slider = panel.querySelector('input');
      const raw = panel.querySelector('pre');
      function draw() {
        const rows = events[+controls.value];
        const index = +slider.value;
        const current = rows[index];
        panel.querySelector('p').textContent = `+${current.elapsed} µs · ${current.description}`;
        raw.querySelector('.active')?.classList.remove('active');
        raw.children[index].classList.add('active');
      }
      function reset() {
        const rows = events[+controls.value];
        raw.replaceChildren(...rows.map(({line}) => {
          const span = document.createElement('span');
          span.textContent = line;
          return span;
        }));
        slider.max = rows.length - 1;
        slider.value = 0;
        draw();
      }
      function advance() {
        slider.stepUp();
        draw();
        return +slider.value < +slider.max;
      }
      const pause = playback(panel, advance, 750);
      panel.querySelector('[data-play]').addEventListener('click', () => {
        if (+slider.value === +slider.max) reset();
      });
      for (const event of [controls, panel.querySelector('[data-reset]')]) {
        const resetView = () => { pause(); reset(); };
        if (event === controls) event.onchange = resetView;
        else event.onclick = resetView;
      }
      panel.querySelector('[data-next]').onclick = () => { pause(); advance(); };
      slider.oninput = () => { pause(); draw(); };
      reset();
    } catch (error) { panel.textContent = error.message; }
  });

  return {
    update(index) {
      rows = trials.map((run) => run[index]);
      const max = Math.ceil(Math.max(...rows.flatMap((row) => markerSet(row).map((m) => m.value))) * 1.055);
      center.max = max;
      overview.innerHTML = rows.map((row, i) => `<div data-lane="${i}"><strong>${modes[i]}</strong>
        ${axis(markerSet(row), 0, max)}
        <small>${markerSet(row).map(({name, value}) => `${name} +${value} µs`).join(' · ')}</small></div>`).join('')
        + `<div class="timing-scale"><span>0 µs</span><span>Common scale</span><span>${max} µs</span></div>`;
      fit();
      scheduler.hidden = index !== 100;
    },
    summary(container, index) {
      container.innerHTML = `<div class="trace-strips">${trials.map((run, mode) =>
        `<label>${modes[mode]} · <strong>${run.filter((row) => row.reply_us < row.load_us).length}/${run.length}</strong> replies before competing marker
          <canvas width="720" height="15" data-mode="${mode}" aria-hidden="true"></canvas></label>`).join('')}</div>
        <small>Select a point in either strip or use the trace step control to inspect it.</small>`;
      for (const canvas of container.querySelectorAll('canvas')) {
        const ctx = canvas.getContext('2d');
        trials[+canvas.dataset.mode].forEach((row, i) => {
          ctx.fillStyle = row.reply_us < row.load_us ? '#3b8a77' : '#ae593b';
          ctx.fillRect(i * 2, 0, 2, 15);
        });
        ctx.fillStyle = '#152932';
        ctx.fillRect(index * 2, 0, 3, 15);
        canvas.onclick = (event) => {
          const area = canvas.getBoundingClientRect();
          selectStep(Math.min(359, Math.floor((event.clientX - area.left) / area.width * 360)));
        };
      }
    },
  };
}

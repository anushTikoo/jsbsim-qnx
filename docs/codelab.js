import {parseCSV, readCSV} from './evidence/csv.mjs';
import {assess, dataset, fields, filename, loadArchive, modes, period, timings} from './codelab-data.mjs';

import {climbComparison} from './visualizations/climb-comparison.mjs';
import {scheduler} from './visualizations/scheduler.mjs';
import {traceInspector} from './visualizations/trace-inspector.mjs';
import {sampleGrid} from './visualizations/sample-grid.mjs';
import {flightReplay} from './visualizations/flight-replay.mjs';
import {aircraftView} from './visualizations/aircraft.mjs';
import {ms, timeline} from './visualizations/deadline-timeline.mjs';
import {playback, reducedMotion} from './visualizations/motion.mjs';

const $ = (selector, root = document) => root.querySelector(selector);
const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
const modeNames = ['Fixed priority', 'Message-driven inheritance'];
const budgets = '<option value="10000000">10 ms</option><option value="period" selected>8.333 ms (120 Hz)</option><option value="8000000">8 ms</option><option value="2000000">2 ms</option>';
const budgetOf = (select) => select.value === 'period' ? period : Number(select.value);

const heading = $('#lesson h1');
const sections = [];
let section;
for (const node of [...heading.parentElement.children]) {
  if (node.tagName === 'H2') {
    section = document.createElement('section');
    section.className = 'lesson';
    section.dataset.anchor = node.id;
    node.textContent = node.textContent.replace(/^\d+\. /, '');
    node.tabIndex = -1;
    node.before(section);
    sections.push(section);
  }
  section?.append(node);
}
const time = [2, 2, 3, 3, 2, 3, 4, 5];
const graded = [0, 2, 4, 5, 6, 7];
const key = 'jsbsim-qnx-codelab-v2';
let progress = {};
try {
  progress = JSON.parse(localStorage.getItem(key)) || {};
} catch {
  // The codelab remains usable when browser storage is disabled.
}
function save() {
  try { localStorage.setItem(key, JSON.stringify(progress)); } catch { /* Session-only progress. */ }
}
let current;
const nav = $('#navigation nav');
const titleOf = (index) => $('h2', sections[index]).textContent;
const links = sections.map((panel, index) => {
  const link = document.createElement('a');
  link.href = '#' + panel.dataset.anchor;
  link.textContent = titleOf(index);
  nav.append(link);
  const footer = document.createElement('div');
  footer.className = 'pager';
  for (const [next, label] of [[index - 1, 'Previous'], [index + 1, 'Next']]) {
    if (!sections[next]) continue;
    const jump = document.createElement('a');
    jump.href = '#' + sections[next].dataset.anchor;
    jump.textContent = label + ' — ' + titleOf(next);
    footer.append(jump);
  }
  panel.append(footer);
  return link;
});
function updateProgress() {
  const count = graded.filter((index) => progress[index]).length;
  $('#toolbar-progress').value = count;
  $('#progress-label').textContent = current < 8
    ? `Step ${current + 1} of 8 · ${time[current]} min · ${count}/${graded.length} checks`
    : `Lesson navigation · ${count}/${graded.length} checks`;
  links.forEach((link, index) => {
    link.dataset.done = !!progress[index];
    link.setAttribute('aria-current', current === index ? 'step' : 'false');
    const label = index < 8 ? (index + 1) + '. ' + titleOf(index) : titleOf(index);
    link.setAttribute('aria-label', progress[index] ? label + ', completed' : label);
  });
}
function complete(index, value = true) {
  progress[index] = value;
  save();
  updateProgress();
}
function openSection(initial) {
  const hash = location.hash.slice(1);
  const target = hash && document.getElementById(hash);
  const index = sections.findIndex((panel) => target && panel.contains(target));
  current = index >= 0 ? index : (initial && !hash && sections[progress.last] ? progress.last : 0);
  sections.forEach((panel, i) => {
    panel.hidden = i !== current;
    panel.classList.toggle('entering', i === current && !initial);
  });
  if (!mounted.has(current)) {
    mounted.add(current);
    lessons[current]?.();
  }
  progress.last = current;
  save();
  updateProgress();
  if (!initial || target) {
    (target || $('h2', sections[current])).scrollIntoView();
    if (!initial && target?.matches('h2, h3, h4')) {
      target.tabIndex = -1;
      target.focus({preventScroll: true});
    }
  }
  if (matchMedia('(max-width: 760px)').matches) $('#navigation details').open = false;
}
$('#navigation').hidden = false;
matchMedia('(max-width: 760px)').addEventListener('change', (event) => {
  $('#navigation details').open = !event.matches;
});
addEventListener('hashchange', () => {
  if (document.startViewTransition && !reducedMotion.matches) document.startViewTransition(() => openSection(false));
  else openSection(false);
});
$('#restart').addEventListener('click', () => {
  if (!confirm('Clear your local progress and restart the tutorial?')) return;
  progress = {};
  save();
  history.replaceState(null, '', '#' + sections[0].dataset.anchor);
  location.reload();
});
$$('pre').forEach((pre) => {
  const label = pre.previousElementSibling;
  if (!label?.matches('p') || !/^(Linux host|QNX guest)/.test(label.textContent)) return;
  label.classList.add('command-label');
  if (!navigator.clipboard) return;
  const button = document.createElement('button');
  button.textContent = 'Copy';
  button.type = 'button';
  button.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(pre.textContent);
      button.textContent = 'Copied';
    } catch {
      button.textContent = 'Select commands to copy';
    }
    setTimeout(() => { button.textContent = 'Copy'; }, 1800);
  });
  label.append(button);
});

function mount(index, HTML, anchor) {
  const box = document.createElement('div');
  box.className = 'exercise';
  box.innerHTML = HTML;
  (anchor || $('h2', sections[index])).after(box);
  return box;
}
function resetButton(box, index, reset) {
  const button = document.createElement('button');
  button.textContent = 'Reset exercise';
  button.type = 'button';
  button.className = 'quiet';
  button.addEventListener('click', () => { complete(index, false); reset(); });
  box.append(button);
}
function feedback(node, text, kind = '') {
  node.textContent = text;
  node.dataset.verdict = kind;
}
function question(root, prompt, answers, expected, onCorrect, rejected) {
  const buttons = answers.map((answer, i) => `<button type="button" value="${i}">${answer}</button>`).join('');
  root.innerHTML = `<p><strong>${prompt}</strong></p><div class="answers">${buttons}</div><p role="status"></p>`;
  $$('button', root).forEach((button) => {
    button.addEventListener('click', () => {
      if (+button.value !== expected) {
        feedback($('[role=status]', root), rejected, 'fail');
        return;
      }
      onCorrect();
    });
  });
}

const cached = new Map();
function archive(name) {
  if (!cached.has(name)) {
    cached.set(name, loadArchive(name).catch((error) => { cached.delete(name); throw error; }));
  }
  return cached.get(name);
}
function showError(box, error) {
  const message = document.createElement('p');
  message.setAttribute('role', 'alert');
  feedback(message, error.message, 'fail');
  box.append(message);
}
function original(box, render) {
  archive('original').then(render).catch((error) => showError(box, error));
}

function opening() {
  let openingTrial;
  const box = mount(0, `<div class="instrument">
      <div class="opening-timeline"></div>
      <div class="timing-key" hidden><span><i class="before"></i>Before send</span><span><i></i>Send → reply</span><span class="overrun-key" hidden><i class="late"></i>Over deadline</span></div>
    </div><div class="prediction"></div><div class="followup" hidden></div>
    <div class="opening-controls" hidden>
      <div class="controls"><label>Measurement <select class="measure"><option value="completion_ns">Release → reply</option><option value="round_trip_ns">Send → reply</option></select></label>
        <label>Deadline <select class="budget">${budgets}</select></label>
        <button type="button" class="replay-reveal">Replay reveal</button></div>
      <p class="small">Changing the deadline rechecks these recorded observations. The original run remains at 120 Hz.</p>
      <details><summary>Magnify the round trips</summary><div class="magnification"></div></details>
    </div>`, $('h2 + p', sections[0]));
  const prediction = $('.prediction', box);
  const followup = $('.followup', box);
  const options = $('.opening-controls', box);
  const graph = $('.opening-timeline', box);
  const answers = ['Both met the deadline', 'Only request A', 'Only request B', 'Insufficient information'];
  const labels = ['Request A', 'Request B'];
  const budget = $('.budget', box);
  const field = $('.measure', box);
  let rows = Array.from({length: 2}, () => ({round_trip_ns: 6203000, completion_ns: 6203000}));
  let solved = false;
  let generation = 0;

  function draw(reveal) {
    timeline(graph, rows, {labels, reveal, verdict: solved && reveal, field: reveal ? field.value : 'round_trip_ns', budget: budgetOf(budget)});
    $('.timing-key', box).hidden = !reveal;
    $('.overrun-key', box).hidden = !solved;
  }
  function finish(announce) {
    solved = true;
    options.hidden = false;
    followup.hidden = false;
    const lateness = rows[1].completion_ns - period;
    followup.innerHTML = `<p role="status" data-verdict="pass">A met the deadline. B was about ${ms(lateness)} ms late. These are trial 3, steps 644 and 345.</p>`;
    const exact = rows.map((row) => row.round_trip_ns);
    const start = Math.floor(exact[0] / 100) * 100;
    const range = Math.ceil((exact[1] - start) / 100) * 100;
    $('.magnification', box).innerHTML = `<p>A <strong>${exact[0].toLocaleString('en-US')} ns</strong> · B <strong>${exact[1].toLocaleString('en-US')} ns</strong> · Difference <strong>${exact[1] - exact[0]} ns</strong></p>
      <div class="instrument"><div class="trace-axis">${exact.map((ns, i) =>
        `<span class="trace-pin ${i ? 'competing' : ''}" style="left:${100 * (ns - start) / range}%" title="Request ${i ? 'B' : 'A'}"></span>`).join('')}</div>
      <div class="timing-scale"><span>${start.toLocaleString('en-US')} ns</span><span>${range} ns window</span><span>${(start + range).toLocaleString('en-US')} ns</span></div></div>`;
    draw(true);
    if (announce) {
      const status = $('[role=status]', followup);
      status.tabIndex = -1;
      status.focus();
      complete(0);
    }
  }
  function reveal(restore = false) {
    const pending = generation;
    openingTrial ??= readCSV(new URL('evidence/priority-original/loaded-3-priority-fixed.csv', import.meta.url));
    openingTrial.then((trial) => {
      if (pending !== generation) return;
      rows = [trial[644], trial[345]];
      if (restore) return finish(false);
      draw(true);
      followup.hidden = false;
      question(followup, 'Now which request met the deadline?', answers, 1, () => finish(true),
        'Add the time before send and the round trip, then compare each total with 8.333 ms.');
      $('button', followup).focus();
    }).catch((error) => {
      openingTrial = undefined;
      if (pending === generation) {
        start();
        feedback($('[role=status]', prediction), error.message, 'fail');
      }
    });
  }
  function start() {
    generation++;
    solved = false;
    field.selectedIndex = 0;
    budget.value = 'period';
    options.hidden = followup.hidden = true;
    draw(false);
    question(prediction, 'Can you tell which replies arrived on time?', answers, 3, () => {
      prediction.innerHTML = '<p role="status" data-verdict="pass">Correct. You also need the time before each send.</p>';
      reveal();
    }, 'The round trip starts at send. What do you know about the scheduled release?');
  }
  for (const control of [field, budget]) control.addEventListener('change', () => draw(true));
  $('.replay-reveal', box).onclick = () => {
    const pending = generation;
    field.selectedIndex = 0;
    budget.value = 'period';
    graph.classList.add('no-motion');
    draw(false);
    requestAnimationFrame(() => requestAnimationFrame(() => {
      if (pending !== generation) return;
      graph.classList.remove('no-motion');
      draw(true);
    }));
  };
  start();
  if (progress[0]) {
    prediction.replaceChildren();
    reveal(true);
  }
  resetButton(box, 0, () => { graph.classList.remove('no-motion'); start(); });
}

function clockLesson() {
  const box = mount(1, `<p class="source">Recorded QNX experiment · fixed-priority trial 3</p>
    <div class="instrument">
      <div class="clock-values"><span>Simulation time <strong data-sim></strong></span><span>Elapsed controller time <strong data-wall></strong></span></div>
      <div class="clock-layers" data-exploded="true"></div>
      <div class="timing-scale"><span>0 ms</span><span data-clock-scale></span></div>
    </div><div class="controls"><button type="button" class="explode" aria-pressed="true">Exploded view</button>
      <label>Recorded step <input type="range" min="336" max="356" value="345"></label></div>`);
  original(box, (data) => {
    const input = $('input', box);
    const layers = $('.clock-layers', box);
    const names = ['dispatch_ns', 'round_trip_ns', 'completion_ns'];
    let active = 2;
    layers.innerHTML = names.map((name, i) => `<div class="clock-interval"><button type="button" value="${i}">${name}</button>
      <span></span><div class="timing-track"><i class="timing-wait"></i><i class="timing-rtt"></i></div></div>`).join('');
    const items = $$('.clock-interval', layers);
    function draw() {
      const row = data.row('fixed', 3, +input.value);
      $('[data-sim]', box).textContent = row.time_s.toFixed(4) + ' s';
      $('[data-wall]', box).textContent = ms(row.completion_ns) + ' ms';
      const scale = Math.max(10e6, row.completion_ns);
      $('[data-clock-scale]', box).textContent = ms(scale) + ' ms';
      items.forEach((item, i) => {
        item.classList.toggle('active', i === active);
        $('span', item).textContent = ' ' + ms(row[names[i]]) + ' ms';
        item.style.setProperty('--wait', (i === 1 ? 0 : row.dispatch_ns / scale * 100) + '%');
        item.style.setProperty('--round-trip', (i === 0 ? 0 : row.round_trip_ns / scale * 100) + '%');
        $('button', item).setAttribute('aria-pressed', String(i === active));
      });
      input.setAttribute('aria-valuetext', `Step ${row.step}, model time ${row.time_s.toFixed(4)} seconds`);
    }
    const table = $('table', sections[1]);
    const tableRows = $$('tbody tr', table);
    tableRows.forEach((row, i) => {
      const cell = row.firstElementChild;
      const button = document.createElement('button');
      button.type = 'button';
      button.append(...cell.childNodes);
      cell.append(button);
      button.onclick = () => { active = i; draw(); };
    });
    items.forEach((item, i) => { $('button', item).onclick = () => { active = i; draw(); }; });
    $('.explode', box).onclick = (event) => {
      layers.dataset.exploded = String(layers.dataset.exploded !== 'true');
      event.currentTarget.setAttribute('aria-pressed', layers.dataset.exploded);
      event.currentTarget.textContent = layers.dataset.exploded === 'true' ? 'Exploded view' : 'Flat view';
    };
    input.addEventListener('input', draw);
    draw();
  });
}

function faultyCheck() {
  const box = mount(2, `<form>
    <label>Timing field <select name="field">
      <option>round_trip_ns</option><option>dispatch_ns</option><option>completion_ns</option>
    </select></label>
    <label>Recorded mode <select name="mode"><option value="fixed">Fixed priority</option><option value="inherit">Inheritance</option></select></label>
    <pre><code></code></pre><button>Run checker</button></form>
    <p role="status"></p><div class="recording-grid instrument" hidden></div><div class="percentile" hidden></div>`);
  const form = $('form', box);
  const expression = () => {
    const metric = document.createElement('mark');
    metric.textContent = form.field.value;
    $('code', box).replaceChildren('if ', metric, ' * 120 > 1_000_000_000:\n    missed_deadlines += 1');
  };
  const output = $('[role=status]', box);
  const check = $('.percentile', box);
  const gridRoot = $('.recording-grid', box);
  const grid = sampleGrid(gridRoot);
  function percentile(rows) {
    check.hidden = false;
    question(check, 'In the original fixed-priority experiment, release-to-reply p99 was 7.788 ms. Did every reply meet its 8.333 ms deadline?',
      ['Yes', 'No'], 1, () => {
        feedback($('[role=status]', check), 'Correct. Five out of 1,800 replies (0.28%) can exceed the deadline while p99 stays below it.', 'pass');
        grid.distribution(rows);
        complete(2);
      }, 'p99 describes a percentile. Compare the five late samples to the whole set.');
  }
  form.field.addEventListener('change', expression);
  form.addEventListener('submit', (event) => {
    event.preventDefault();
    const field = form.field.value;
    const mode = form.mode.value;
    original(box, (data) => {
      const rows = data.timed(mode);
      const missed = assess(rows, field).length;
      const note = field !== 'completion_ns'
        ? ' This checker measures only part of the time budget. Try scheduled release to reply.'
        : mode === 'fixed' ? ' The corrected check finds late replies. Run it again with inheritance.' : '';
      feedback(output, `${rows.length} samples · ${missed} misses · ${missed ? 'FAIL' : 'PASS'}${note}`,
        field !== 'completion_ns' ? 'partial' : missed ? 'fail' : 'pass');
      grid.update(rows, field);
      if (field === 'completion_ns' && mode === 'fixed') percentile(rows);
    });
  });
  resetButton(box, 2, () => { form.reset(); expression(); feedback(output, ''); check.hidden = true; gridRoot.hidden = true; $('.sample-distribution', box).hidden = true; });
  expression();
}

function thresholdCheck() {
  const box = mount(3, `<p class="source">Recorded QNX experiment · original trials</p>
    <div class="controls"><label>Deadline <select class="budget">${budgets}</select></label>
    <label>Trial <select class="trial"><option>1</option><option>2</option><option selected>3</option></select></label>
    <label>Sample step <input class="step" type="number" min="0" max="719" value="644"></label></div>
    <p class="step-error" data-verdict="fail" role="status" hidden>Choose a step from 0 through 719.</p>
    <div class="counts" role="status"></div><div class="replay"></div><details><summary>Raw aircraft state</summary><div class="state"></div></details>
    <p class="small">Hypothetical acceptance threshold on the original 120 Hz run. What happens at 2 ms?</p>`);
  original(box, (data) => {
    const budget = $('.budget', box);
    const trial = $('.trial', box);
    const step = $('.step', box);
    const replay = flightReplay($('.replay', box), data, {trial, step, budget: () => budgetOf(budget), onSample: show});
    let previousBudget;
    function show() {
      if (budgetOf(budget) !== previousBudget) {
        $('.counts', box).innerHTML = modes.map((mode, i) => {
          const rows = data.timed(mode);
          const n = assess(rows, 'completion_ns', budgetOf(budget)).length;
          return `<p><strong>${n} / ${rows.length}</strong> misses · ${modeNames[i]}</p>`;
        }).join('');
        previousBudget = budgetOf(budget);
      }
      const error = $('.step-error', box);
      error.hidden = step.validity.valid && step.value !== '';
      if (!error.hidden) return;
      replay.update();
      if (!$('.state', box).parentElement.open) return;
      const rows = modes.map((mode) => data.row(mode, +trial.value, +step.value));
      $('.state', box).innerHTML = `<p>Recorded aircraft state across all six trials: <strong>${data.stateMatch ? 'MATCH' : 'DIFFERS'}</strong></p>
      <div class="table-scroll"><table><thead><tr><th scope="col">Sample field</th><th scope="col">Fixed priority</th><th scope="col">Inheritance</th></tr></thead><tbody>
      ${fields.slice(1).map((field) => `<tr><th scope="row"><code>${field}</code></th>${rows.map((row) => `<td>${row[field].toFixed(4)}</td>`).join('')}</tr>`).join('')}
      </tbody></table></div>`;
    }
    for (const control of [budget, trial, step]) control.addEventListener('input', () => { replay.pause(); show(); });
    $('.state', box).parentElement.addEventListener('toggle', show);
    show();
  });
}

function scheduling() {
  const box = mount(4, '<div class="prediction"></div><div class="answer" hidden></div>', $('h2 + p', sections[4]));
  const answer = $('.answer', box);
  function start() {
    answer.hidden = true;
    question($('.prediction', box), 'After MsgSend blocks, who runs first in fixed / default mode?',
      ['P16 task / P12 server at P20', 'P12 server / P16 task', 'P16 task in both'],
      0, () => {
        $('.answer', box).hidden = false;
        if (!answer.firstElementChild) {
          answer.innerHTML = `<p role="status" data-verdict="pass">Fixed: controller blocks → contender runs → server replies.<br>
          Default: controller blocks → server inherits P20 and replies → contender runs.</p>
          <pre><code>transport.open(fixed ? _NTO_CHF_FIXED_PRIORITY : 0)</code></pre><div class="scheduler"></div>`;
          scheduler($('.scheduler', box));
        }
        complete(4);
      }, 'Compare the contender at P16 with the server’s effective priority in each mode.');
  }
  start();
  resetButton(box, 4, start);
}

function trace() {
  const box = mount(5, `<p class="source">Recorded QNX experiment · application markers</p>
    <label>Trace step <input class="step" type="number" min="0" max="359" value="100"></label>
    <div class="markers"></div><div class="prediction"></div>
    <div class="order" hidden></div>
    <details><summary>Raw CSV rows</summary><pre class="raw"></pre></details>`);
  Promise.all(modes.map((mode) => readCSV(`evidence/trace/${mode}.csv`))).then((trials) => {
    const step = $('.step', box);
    const chosen = $('.order', box);
    const inspector = traceInspector($('.markers', box), trials, (index) => {
      step.value = index;
      render(!chosen.hidden);
    });
    function render(showSummary = false) {
      chosen.hidden = !showSummary;
      if (!step.validity.valid || step.value === '') return;
      const index = step.valueAsNumber;
      const rows = trials.map((run) => run[index]);
      inspector.update(index);
      $('.raw', box).textContent = 'step,dispatch_us,reply_us,load_us\n'
        + rows.map((row, i) => modeNames[i] + ': ' + Object.values(row).join(',')).join('\n');
      if (showSummary) inspector.summary(chosen, index);
    }
    function start() {
      step.value = 100;
      render();
      question($('.prediction', box), 'Which mode records the reply before the competing task?',
        ['Fixed priority', 'Inheritance', 'Both'], 1, () => {
          render(true);
          complete(5);
        }, 'Compare the reply and competing-marker elapsed times on each lane.');
    }
    step.addEventListener('input', () => render(!chosen.hidden));
    start();
    if (progress[5]) render(true);
    resetButton(box, 5, start);
  }).catch((error) => showError(box, error));
}

function regression() {
  const box = mount(6, `<div class="prediction"></div><div class="evidence-gap" hidden></div>
    <details><summary>Check your own QNX CSVs in this browser</summary>
    <p>Select the six CSV files from one priority run. The browser reads them locally.</p>
    <form>
    <label>Seconds per trial <input name="seconds" type="number" min="2" step="1" value="6" required></label>
    <label>Trial CSVs <input name="files" type="file" accept=".csv,text/csv" multiple required></label>
    <button>Validate files</button></form><div class="file-slots"></div><p class="import-result" role="status"></p></details>
    <p><a href="https://raw.githubusercontent.com/anushTikoo/jsbsim-qnx/main/demo/tools/check_deadlines.py" download>Python checker source</a>
    · <a href="https://raw.githubusercontent.com/anushTikoo/jsbsim-qnx/main/demo/tools/summarize_ipc.py">Shared CSV validator</a></p>
    <div class="exit-states"><div><strong data-verdict="pass">✓ 0</strong> PASS</div>
      <div><strong data-verdict="partial">! 2</strong> INVALID EVIDENCE</div>
      <div><strong data-verdict="fail">× 3</strong> TIMING VIOLATION</div></div>`);
  function start() {
    question($('.prediction', box), 'One sample is missing. No remaining sample is late. What should CI report?',
      ['PASS (0)', 'Invalid evidence (2)', 'Timing violation (3)'], 1, () => {
        feedback($('.prediction [role=status]', box), 'Correct. A missing sample breaks the evidence contract.', 'pass');
        const gap = $('.evidence-gap', box);
        gap.hidden = false;
        gap.innerHTML = '<div class="gap-sequence" aria-label="Step 120, 121, missing 122, step 123"><span>120</span><span>121</span><span class="missing">122 missing</span><span>123</span></div><p>Exit 2 · Invalid evidence</p>';
        complete(6);
      }, 'Can the checker evaluate an update it never observed?');
  }
  const form = $('form', box);
  const output = $('.import-result', box);
  const names = modes.flatMap((mode) => [1, 2, 3].map((trial) => filename(mode, trial)));
  const slots = $('.file-slots', box);
  let generation = 0;
  function showFiles() {
    const selected = [...form.files.files];
    slots.innerHTML = names.map((name, i) => {
      const present = selected.some((file) => file.name === name);
      return `<div data-selected="${present}"><strong>${modeNames[Math.floor(i / 3)]}</strong><br>Trial ${i % 3 + 1} · ${present ? 'Selected' : 'Missing'}</div>`;
    }).join('');
  }
  form.files.onchange = () => { generation++; showFiles(); feedback(output, ''); };
  form.seconds.oninput = () => { generation++; showFiles(); feedback(output, ''); };
  showFiles();
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    const request = ++generation;
    const expected = Number(form.seconds.value) * 120;
    const files = [...form.files.files];
    showFiles();
    try {
      if (files.length !== 6 || names.some((name) => !files.some((f) => f.name === name))) {
        for (const slot of slots.querySelectorAll('[data-selected=false]')) slot.dataset.invalid = true;
        throw new Error('Select all six loaded priority trial CSVs from one run.');
      }
      const ordered = await Promise.all(names.map(async (name, index) => {
        try {
          return parseCSV(await files.find((f) => f.name === name).text());
        } catch (error) {
          if (request === generation) slots.children[index].dataset.invalid = true;
          throw new Error(`${name}: ${error.message}`);
        }
      }));
      if (request !== generation) return;
      const data = dataset(ordered, expected);
      const misses = modes.map((mode) => assess(data.timed(mode)).length);
      feedback(output, `Your imported experiment · ${data.timed('fixed').length} timed updates per mode · Fixed: ${misses[0]} misses · Inheritance: ${misses[1]} misses · Flight state ${data.stateMatch ? 'MATCH' : 'DIFFERS'}`, misses.some(Boolean) ? 'fail' : 'pass');
    } catch (error) {
      if (request !== generation) return;
      const index = names.findIndex((name) => error.message.startsWith(name + ':'));
      if (index >= 0) slots.children[index].dataset.invalid = true;
      feedback(output, 'INVALID EVIDENCE: ' + error.message, 'fail');
    }
  });
  start();
  resetButton(box, 6, () => { generation++; start(); form.reset(); showFiles(); $('.evidence-gap', box).hidden = true; feedback(output, ''); });
}

function challenge() {
  const questions = [
    ['Timed updates per mode', 'number', 'samples'],
    ['Fixed-priority misses', 'number', 'fixed'],
    ['Inheritance misses', 'number', 'inherit'],
    ['Trial containing the violation', 'number', 'trial'],
    ['Step containing the violation', 'number', 'step'],
    ['Before send (ms)', 'number', 'dispatch'],
    ['Round trip (ms)', 'number', 'rtt'],
    ['Release to reply (ms)', 'number', 'completion'],
    ['How late was the reply (ms)?', 'number', 'late'],
  ];
  const box = mount(7, `<p class="source">Recorded QNX experiment · rerun trials</p>
    <p><a href="https://github.com/anushTikoo/jsbsim-qnx/tree/main/docs/evidence/priority-rerun">Open the six recorded trial files</a>, or inspect them here.</p>
    <div class="investigation-layout"><details class="investigate" open><summary>Inspect the recorded rows</summary>
      <p>Warm-up rows are excluded. Try sorting by one timing field and see what it tells you.</p>
      <div class="controls">
        <label>Mode <select name="mode"><option value="fixed">Fixed priority</option><option value="inherit">Inheritance</option></select></label>
        <label>Trial <select name="trial"><option value="">All trials</option><option>1</option><option>2</option><option>3</option></select></label>
        <label>Sort <select name="order"><option value="">Trial and step</option><option value="round_trip_ns">Round trip (longest first)</option><option value="dispatch_ns">Before send (longest first)</option><option value="completion_ns">Release to reply (longest first)</option></select></label>
      </div>
      <label><input type="checkbox"> Only rows that exceed the period in the selected timing field</label>
      <div class="rerun-table"></div><div class="rerun-timing instrument" hidden></div>
      <button type="button" class="compare-state">Compare aircraft state across trials</button>
      <p class="rerun-state" role="status"></p>
    </details>
    <form><div class="challenge-fields">
    ${questions.map(([label, type, name]) => `<label>${label}<input required name="${name}" type="${type}" min="0" step="any" aria-describedby="answer-${name}">
      <small id="answer-${name}"></small></label>`).join('')}
    <label>Recorded aircraft state<select required name="state" aria-describedby="answer-state"><option value="">Choose…</option><option>Match</option><option>Differs</option></select>
      <small id="answer-state"></small></label></div>
    <label>What does the comparison establish?
      <select required name="conclusion" aria-describedby="answer-conclusion"><option value="">Choose…</option>
      <option value="guarantee">Inheritance guarantees every deadline.</option>
      <option value="separate">Matching flight states can coexist with different deadline results.</option>
      <option value="rtt">A round trip within budget establishes that the deadline was met.</option></select>
      <small id="answer-conclusion"></small></label>
    <button>Verify answers</button></form></div>
    <p class="verification-result" role="status"></p>
    <details><summary>Hint 1 · Find the timed samples</summary><p>Discard one second of warm-up per trial before counting.</p></details>
    <details><summary>Hint 2 · Find the late reply</summary><p>Sort by release to reply in each mode, or run the Python checker and find the reported trial and step in its CSV.</p></details>
    <details><summary>Hint 3 · Measure lateness</summary><p>Subtract the exact 120 Hz period from the completion time.</p></details>
    <div class="report" hidden><div class="report-summary"></div><label>Your findings (optional)<textarea rows="3"></textarea></label>
      <button type="button">Export my investigation</button></div>`);
  const form = $('form', box);
  const output = $('.verification-result', box);
  const report = $('.report', box);
  const inspect = $('.investigate', box);
  function inspectRows() {
    archive('rerun').then((data) => {
      const mode = $('[name=mode]', inspect);
      const trial = $('[name=trial]', inspect);
      const order = $('[name=order]', inspect);
      const onlyLate = $('[type=checkbox]', inspect);
      function render() {
        const rows = data.timed(mode.value).filter((row) => !trial.value || row.trial === Number(trial.value));
        const field = order.value || 'completion_ns';
        const result = onlyLate.checked ? assess(rows, field) : rows;
        if (order.value) result.sort((a, b) => b[field] - a[field]);
        const timing = $('.rerun-timing', inspect);
        timing.hidden = true;
        const table = $('.rerun-table', inspect);
        table.innerHTML = `<p role="status">${result.length} rows selected · showing up to 8</p>
          <div class="table-scroll"><table><thead><tr>${['Trial', 'Step', 'Before send (ms)', 'RTT (ms)', 'Completion (ms)']
          .map((label) => `<th scope="col">${label}</th>`).join('')}</tr></thead><tbody>
          ${result.slice(0, 8).map((row) => `<tr><td>${row.trial}</td><td><button type="button" aria-label="Inspect trial ${row.trial}, step ${row.step}">${row.step}</button></td>${timings
          .map((key) => `<td>${ms(row[key])}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`;
        $$('button', table).forEach((button, i) => {
          button.onclick = () => {
            const row = result[i];
            timing.hidden = false;
            timeline(timing, [row], {labels: [`Trial ${row.trial} · step ${row.step}`], verdict: false});
          };
        });
      }
      for (const control of [mode, trial, order, onlyLate]) control.addEventListener('change', render);
      $('.compare-state', inspect).addEventListener('click', () => {
        $('.rerun-state', inspect).textContent = data.stateMatch
          ? 'MATCH · The aircraft state fields agree at every recorded step across all six trials.'
          : 'DIFFERS · At least one recorded step has different aircraft state fields.';
      });
      render();
    }).catch((error) => showError(inspect, error));
  }
  inspectRows();

  form.addEventListener('input', () => { report.hidden = true; });
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    try {
      const data = await archive('rerun');
      const timed = data.timed('fixed');
      const fixed = assess(timed);
      const inherit = assess(data.timed('inherit'));
      const miss = fixed[0];
      const known = {
        samples: timed.length, fixed: fixed.length, inherit: inherit.length,
        trial: miss.trial, step: miss.step, dispatch: miss.dispatch_ns / 1e6,
        rtt: miss.round_trip_ns / 1e6, completion: miss.completion_ns / 1e6,
        late: (miss.completion_ns - period) / 1e6,
        state: data.stateMatch ? 'Match' : 'Differs', conclusion: 'separate',
      };
      const failures = Object.entries(known).filter(([name, expected]) => {
        const control = form.elements.namedItem(name);
        const correct = typeof expected === 'number'
          ? Math.abs(Number(control.value) - expected) <= (['dispatch', 'rtt', 'completion', 'late'].includes(name) ? 0.01 : 0)
          : control.value === expected;
        control.setAttribute('aria-invalid', String(!correct));
        feedback($(`#answer-${name}`, box), correct ? 'Correct' : 'Check this answer', correct ? 'pass' : 'fail');
        return !correct;
      });
      feedback(output, failures.length ? `${failures.length} ${failures.length === 1 ? 'answer needs' : 'answers need'} another look.`
        : 'Investigation complete. You can export the findings below.', failures.length ? 'fail' : 'pass');
      report.hidden = !!failures.length;
      if (failures.length) return;
      complete(7);
      $('.report-summary', report).innerHTML = `<div class="report-title"><img src="assets/aircraft/c172-plan.svg" alt="" width="44" height="38"><h3>Deadline investigation</h3></div>
        <p>Flight state <strong>${known.state.toUpperCase()}</strong> · Fixed ${known.fixed} miss · Inheritance ${known.inherit} misses · ${known.samples} updates per mode</p>
        <div class="report-timing instrument"></div>`;
      timeline($('.report-timing', report), [miss], {labels: [`Trial ${miss.trial} · step ${miss.step}`]});
      if (!reducedMotion.matches) report.animate([{opacity: .5, transform: 'translateY(6px)'}, {opacity: 1}], {duration: 280});
      $('button', report).onclick = () => {
        const body = `# JSBSim on QNX 8.0 — deadline investigation

Dataset: Recorded QNX priority rerun
Target: QNX 8.0.0 x86_64, QEMU/KVM
Release rate: 120 Hz
Deadline: 1/120 s (${ms(period)} ms)

- Fixed priority: ${timed.length} timed samples, ${fixed.length} missed deadline.
- Inheritance: ${known.samples} timed samples, ${inherit.length} missed deadlines.
- Recorded aircraft state: ${known.state.toUpperCase()}.

Trial ${miss.trial}, step ${miss.step}: ${ms(miss.dispatch_ns)} ms before send + ${ms(miss.round_trip_ns)} ms RTT = ${ms(miss.completion_ns)} ms completion, ${known.late.toFixed(3)} ms late.

${$('textarea', report).value.trim()}
`;
        const url = URL.createObjectURL(new Blob([body], {type: 'text/markdown;charset=utf-8'}));
        const link = document.createElement('a');
        link.href = url;
        link.download = 'jsbsim-deadline-investigation.md';
        link.click();
        setTimeout(() => URL.revokeObjectURL(url), 1000);
      };
    } catch (error) {
      feedback(output, error.message, 'fail');
    }
  });
  resetButton(box, 7, () => {
    form.reset();
    for (const message of $$('small[id]', form)) feedback(message, '');
    for (const control of $$('[aria-invalid]', form)) control.removeAttribute('aria-invalid');
    feedback(output, '');
    $('textarea', report).value = '';
    report.hidden = true;
  });
}

function flight() {
  const box = mount(8, `<p class="source">Recorded QNX experiment · climb requirements</p>
    <div class="controls"><label>Climb threshold (ft/s) <input class="climb-budget" type="range" min="0" max="10" value="0"></label><output>0 ft/s</output></div>
    <div class="climb-replay"></div><div class="climb-chart"></div><div class="climb-result" role="status"></div>`, $('h3', sections[8]));
  Promise.all(['baseline', 'reduced-throttle'].map((name) =>
    readCSV(`evidence/climb-${name}/measurements.csv`))).then((runs) => {
    const chart = $('.climb-chart', box);
    const input = $('input', box);
    let cursor = 0;
    function draw() {
      const threshold = Number(input.value);
      $('output', box).value = threshold + ' ft/s';
      const x = (time) => 24 + time * 29;
      const y = (rate) => 125 - 5 * rate;
      chart.innerHTML = `<svg viewBox="0 0 516 220" role="img" aria-label="Climb rate from 0 to 16 seconds for the baseline and reduced-throttle aircraft">
        <path d="M 24 24 V 197 H 488 M 24 125 H 488" fill="none" stroke="#89999b"/>
        <path d="M 24 ${y(threshold)} H 488" fill="none" stroke="#73541d" stroke-dasharray="7 4"/>
        ${runs.map((rows, i) => `<polyline points="${rows.map((row) => `${x(row.Time)},${y(row.climb_ft_s)}`).join(' ')}"
          fill="none" stroke="${i ? '#ad423a' : '#00746d'}" stroke-width="2" ${i ? 'stroke-dasharray="5 3"' : ''}/>`).join('')}
        <path d="M ${x(cursor)} 24 V 197" fill="none" stroke="#526873" stroke-dasharray="3 3"/>
        ${runs.map((rows, i) => `<circle cx="${x(cursor)}" cy="${y(rows.find((row) => row.Time === cursor).climb_ft_s)}" r="4" fill="${i ? '#aa482f' : '#185d52'}"/>`).join('')}
        <text x="24" y="215">0 s</text><text x="242" y="215">8 s</text><text x="459" y="215">16 s</text>
        <text x="30" y="115">0 ft/s</text></svg>`;
      $('.climb-result', box).innerHTML = runs.map((rows, i) => {
        const end = rows.find((row) => row.Time === 16);
        const mid = rows.find((row) => row.Time === 8);
        const pass = end.climb_ft_s > threshold;
        return `<p><strong>${i ? 'Reduced throttle (dashed)' : 'Baseline (solid)'}</strong> · <span data-verdict="${pass ? 'pass' : 'fail'}">${pass ? 'PASS' : 'FAIL'}</span><br>
          Climb at 16 s: ${end.climb_ft_s.toFixed(2)} ft/s · Altitude at 8 s and 16 s: ${mid.agl_ft.toFixed(1)} → ${end.agl_ft.toFixed(1)} ft AGL</p>`;
      }).join('');
    }
    input.addEventListener('input', draw);
    climbComparison($('.climb-replay', box), runs, (time) => { cursor = time; draw(); });
  }).catch((error) => showError(box, error));
}

let printDetails = [];
addEventListener('beforeprint', () => {
  printDetails = $$('main details:not([open])');
  printDetails.forEach((item) => { item.open = true; });
});
addEventListener('afterprint', () => {
  printDetails.forEach((item) => { item.open = false; });
});
const routes = document.createElement('div');
routes.className = 'routes';
routes.innerHTML = `<a href="#${sections[0].dataset.anchor}">Recorded experiments</a><a href="#${sections[3].dataset.anchor}">Run on QNX</a>`;
$('a:last-child', routes).addEventListener('click', () => { $('details', sections[3]).open = true; });
const hero = document.createElement('div');
hero.className = 'lab-hero';
hero.innerHTML = '<div></div><div class="aircraft-view"></div>';
const subtitle = heading.nextElementSibling;
hero.firstElementChild.append(heading, subtitle, routes);
sections[0].prepend(hero);
aircraftView($('.aircraft-view', hero), {inspection: true, label: 'Inspect the C172 N208QX aircraft'});
const lessons = [opening, clockLesson, faultyCheck, thresholdCheck, scheduling, trace, regression, challenge, flight];
const mounted = new Set();
$('#toolbar-progress').hidden = false;
openSection(true);

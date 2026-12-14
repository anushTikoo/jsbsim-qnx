import {playback} from './motion.mjs';

const start = ['Controller running', 'Controller', 'Running', 'Ready', 'Receive-blocked', 12];
const send = ['MsgSend · Controller blocks waiting for the reply', '', 'Blocked', 'Ready', 'Ready', 12, 'send'];
const fixed = [
  start, send,
  ['Competing task runs ahead of JSBSim', 'Competing task', 'Blocked', 'Running', 'Ready', 12],
  ['MsgReceive · JSBSim receives the request', 'JSBSim server', 'Blocked', 'Finished', 'Running', 12],
  ['MsgReply · JSBSim sends the aircraft state', 'JSBSim server', 'Ready', 'Finished', 'Running', 12, 'reply'],
  ['Controller resumes', 'Controller', 'Running', 'Finished', 'Ready', 12],
];
const inherit = [
  start, send,
  ['MsgReceive · JSBSim runs at the inherited priority', 'JSBSim server', 'Blocked', 'Ready', 'Running', 20],
  ['MsgReply · JSBSim sends the aircraft state', 'JSBSim server', 'Ready', 'Ready', 'Running', 20, 'reply'],
  ['Controller resumes', 'Controller', 'Running', 'Ready', 'Ready', 20],
  ['Competing task runs after the reply', 'Competing task', 'Waiting', 'Running', 'Receive-blocked', 20],
];

export function scheduler(root) {
  root.innerHTML = `<div class="instrument scheduler-board">
    <div class="controls"><label>Channel <select><option value="fixed">Fixed priority</option><option value="inherit">Inheritance</option></select></label>
      <button type="button" data-play>Play</button><button type="button" data-next>Next event</button><button type="button" data-replay>Replay</button></div>
    <div class="scheduler-grid">
      <div class="cpu-rack">${['Controller', 'Competing task', 'JSBSim server'].map((name) => `<div><strong>${name}</strong><span></span></div>`).join('')}</div>
      <div class="cpu-slot"></div>
    </div>
    <div class="scheduler-message" aria-hidden="true"></div>
    <p class="small" aria-live="polite"></p>
    <small>Conceptual event sequence on guest CPU 1. The playback speed is independent of recorded execution times.</small>
  </div>`;
  const select = root.querySelector('select');
  const cards = [...root.querySelectorAll('.cpu-rack > div')];
  let index = 0;
  const scenario = () => select.value === 'fixed' ? fixed : inherit;
  function draw() {
    const [description, cpu, controller, load, server, priority, packet] = scenario()[index];
    const states = [controller, load, server];
    cards.forEach((card, i) => {
      card.dataset.state = states[i];
      card.querySelector('span').textContent = `P${[20, 16, priority][i]} · ${states[i]}`;
      card.style.gridRow = [1, 2, priority === 20 ? 1 : 3][i];
      card.style.gridColumn = i === 2 && priority === 20 ? '2' : '1 / -1';
      if (i === 0 && priority === 20) card.style.gridColumn = '1';
    });
    root.querySelector('.cpu-slot').textContent = `CPU 1 · ${cpu || 'dispatching next thread'}`;
    root.querySelector('[aria-live]').textContent = `Event ${index + 1}/${scenario().length} · ${description}`;
    const message = root.querySelector('.scheduler-message');
    delete message.dataset.message;
    if (packet) {
      void message.offsetWidth;
      message.dataset.message = packet;
    }
  }
  function advance() {
    index = Math.min(index + 1, scenario().length - 1);
    draw();
    return index < scenario().length - 1;
  }
  const pause = playback(root, advance, 930);
  select.onchange = () => { pause(); index = 0; draw(); };
  root.querySelector('[data-next]').onclick = () => { pause(); advance(); };
  root.querySelector('[data-replay]').onclick = () => {
    pause(); index = 0; draw();
    root.querySelector('[data-play]').click();
  };
  root.querySelector('[data-play]').addEventListener('click', () => {
    if (index === scenario().length - 1) { index = 0; draw(); }
  });
  draw();
}

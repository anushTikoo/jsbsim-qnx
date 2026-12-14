import {assess, period} from '../codelab-data.mjs';

export const ms = (ns) => (ns / 1e6).toFixed(3);

export function timeline(root, rows, {field = 'completion_ns', budget = period, labels, reveal = true, verdict = true} = {}) {
  if (!root.firstElementChild || root.querySelectorAll('.timing-lane').length !== rows.length) {
    root.innerHTML = rows.map((_, i) => `<div class="timing-lane">
      <div class="timing-label"><strong>${labels[i]}</strong><span></span></div>
      <div class="timing-track" aria-hidden="true">
        <i class="timing-wait"></i><i class="timing-rtt"></i><i class="timing-over"></i><i class="timing-deadline"></i><b class="timing-bracket"></b>
      </div><p class="timing-excess" hidden></p>
    </div>`).join('') + '<div class="timing-scale"><span>0 ms</span><span></span><span></span></div>';
  }
  const scale = Math.max(10.5e6, budget, ...rows.map((row) => row.completion_ns * 1.08));
  root.dataset.revealed = reveal;
  const pct = (value) => value / scale * 100 + '%';
  root.style.setProperty('--deadline', pct(budget));
  root.querySelectorAll('.timing-lane').forEach((lane, i) => {
    const row = rows[i];
    const wait = reveal && field === 'completion_ns' ? row.dispatch_ns : 0;
    const late = verdict && assess([row], field, budget).length;
    const total = field === 'completion_ns' ? wait + row.round_trip_ns : row[field];
    lane.style.setProperty('--wait', pct(wait));
    lane.style.setProperty('--round-trip', pct(row.round_trip_ns));
    lane.style.setProperty('--overrun', pct(late ? total - budget : 0));
    lane.dataset.late = Boolean(late);
    const overrun = lane.querySelector('.timing-excess');
    overrun.hidden = !late;
    overrun.textContent = late ? `+${ms(total - budget)} ms over deadline` : '';
    const text = lane.querySelector('.timing-label span');
    text.textContent = verdict ? `${late ? 'LATE' : 'ON TIME'} · ${ms(total)} ms` :
      reveal ? `${ms(wait)} ms before send + ${ms(row.round_trip_ns)} ms RTT` : `${ms(total)} ms · Send → reply`;
  });
  const axis = root.querySelector('.timing-scale');
  axis.children[1].textContent = reveal ? `Deadline ${ms(budget)} ms` : '';
  axis.children[2].textContent = `${Number((scale / 1e6).toFixed(2))} ms`;
}

import {aircraftView} from './aircraft.mjs';
import {playback} from './motion.mjs';

export function climbComparison(root, runs, redraw) {
  root.innerHTML = `<div class="climb-pair">${['Baseline', 'Reduced throttle'].map((label) =>
    `<div><h4>${label}</h4><div class="climb-aircraft"></div><p class="climb-caption"></p></div>`).join('')}</div>
    <p class="small">Altitude versus time from the recorded samples. The reference plane marks the reduced-throttle aircraft’s altitude at 8 s.</p>
    <div class="scrub"><label>Recorded time <input type="range" min="0" max="${runs[0].length - 1}" value="0"></label>
      <button type="button" data-play>Play</button>
      <button type="button" data-time="8">8 s · Throttle cut</button>
      <button type="button" data-time="13.1">13.1 s · First descent</button>
      <button type="button" data-time="16">16 s · Requirement</button></div>`;
  const range = root.querySelector('input');
  const captions = [...root.querySelectorAll('.climb-caption')];
  const tracks = runs.map((rows) => rows.map((row) => [(row.Time - 8) * 5, row.agl_ft * .3048, 0]));
  const reference = runs[1].find((row) => row.Time === 8).agl_ft * .3048;
  const scenes = [...root.querySelectorAll('.climb-aircraft')].map((view, i) => {
    const scene = aircraftView(view, {climb: true, label: i ? 'Reduced-throttle climb profile' : 'Baseline climb profile'});
    scene.path(tracks[i], reference, seek);
    return scene;
  });
  function seek(index) {
    range.value = index;
    scenes.forEach((scene, i) => {
      const row = runs[i][index];
      scene.sample(row, tracks[i][index]);
      const direction = row.climb_ft_s < 0 ? '↓ Descending' : '↑ Climbing';
      captions[i].textContent = `${row.Time.toFixed(1)} s · ${row.agl_ft.toFixed(1)} ft AGL · ${direction} · ${row.climb_ft_s.toFixed(2)} ft/s · Pitch ${row.pitch_deg.toFixed(1)}°`;
    });
    range.setAttribute('aria-valuetext', runs[0][index].Time.toFixed(1) + ' seconds');
    redraw(runs[0][index].Time);
  }
  const pause = playback(root, () => {
    seek(Math.min(+range.max, +range.value + 1));
    return +range.value < +range.max;
  }, 100);
  range.oninput = () => { pause(); seek(+range.value); };
  root.querySelector('[data-play]').addEventListener('click', () => {
    if (root.dataset.playing === 'true' && +range.value === +range.max) seek(0);
  });
  for (const button of root.querySelectorAll('[data-time]')) button.onclick = () => {
    pause();
    seek(runs[0].findIndex((row) => row.Time === +button.dataset.time));
  };
  seek(0);
}

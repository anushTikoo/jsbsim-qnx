const plan = new URL('../assets/aircraft/c172-plan.svg', import.meta.url);
const radians = Math.PI / 180;

// Same local tangent frame and YXZ attitude convention as the QNX viewer.
export function positions(rows) {
  const first = rows[0];
  const radius = 6378137;
  return rows.map((row) => [
    (row.longitude_deg - first.longitude_deg) * radians * radius * Math.cos(first.latitude_deg * radians),
    row.altitude_ft * 0.3048,
    -(row.latitude_deg - first.latitude_deg) * radians * radius,
  ]);
}

export function aircraftView(host, {inspection = false, climb = false, label = 'Recorded aircraft attitude'} = {}) {
  host.innerHTML = `<div class="aircraft-stage" aria-label="${label}">
    <svg class="aircraft-fallback" viewBox="0 0 600 270" role="img" aria-label="Technical aircraft view">
      <path class="fallback-ground" fill="none" stroke="#5c7f86" stroke-dasharray="3 5"/>
      <path class="fallback-path" fill="none" stroke="#afd9c5" stroke-width="2"/>
      <g class="fallback-misses"></g>
      <path class="fallback-drop" fill="none" stroke="#c4934b" stroke-dasharray="4 5"/>
      <g class="fallback-plane"><image href="${plan}" x="-72" y="-60" width="144" height="120"/></g>
    </svg>
    <span class="view-label">${inspection ? 'C172 · N208QX' : 'Recorded aircraft state'}</span>
    <span class="view-type">Technical view</span>
    <button type="button" class="expand-aircraft" aria-label="Expand aircraft view" title="Expand aircraft view">⤢</button>
    ${inspection || climb ? '' : '<div class="aircraft-compass" aria-hidden="true"><i>↑</i><span></span></div>'}
  </div>
  <div class="view-controls" aria-label="Aircraft camera">
    <label>Camera <select>
      ${inspection ? '<option value="iso">Three-quarter</option><option value="front">Front</option><option value="side">Side</option>' :
        '<option value="iso">Isometric</option><option value="chase">Chase</option>'}<option value="top">Top</option>
    </select></label>
    <button type="button" data-orbit="-1" aria-label="Rotate camera left">↶</button>
    <button type="button" data-orbit="1" aria-label="Rotate camera right">↷</button>
    <button type="button" data-reset-view>Reset view</button>
    ${inspection ? '<label class="wireframe-control" hidden><input type="checkbox" data-wireframe> Wireframe</label>' : ''}
  </div>`;
  const stage = host.querySelector('.aircraft-stage');
  const controls = host.querySelector('.view-controls');
  const expand = host.querySelector('.expand-aircraft');
  const select = controls.querySelector('select');
  const wireframeControl = controls.querySelector('.wireframe-control');
  expand.onclick = () => {
    const dialog = document.createElement('dialog');
    dialog.className = 'aircraft-dialog';
    dialog.setAttribute('aria-label', label);
    const close = document.createElement('button');
    close.type = 'button';
    close.textContent = 'Close aircraft view';
    close.onclick = () => dialog.close();
    dialog.append(close, stage, controls);
    document.body.append(dialog);
    dialog.addEventListener('close', () => {
      host.append(stage, controls);
      dialog.remove();
      expand.focus({preventScroll: true});
    }, {once: true});
    dialog.showModal();
  };
  const plane = host.querySelector('.fallback-plane');
  const compass = stage.querySelector('.aircraft-compass');
  let path = [];
  let ground = 0;
  let point = [0, 0, 0];
  let sample;
  let azimuth = 0;
  let elevation = 0;
  let wireframe = false;
  let render3D;
  let attempted = false;
  let pick;
  let viewVisible = false;
  let previousPath;
  let previousProjection;
  let projectedPoints;
  let marked = [];
  let shownMarks;
  let projectionChanged = true;

  function fallback() {
    const camera = select.value;
    const top = camera === 'top';
    const angle = (camera === 'front' ? Math.PI : camera === 'side' ? Math.PI / 2 : camera === 'chase' ? 0 : -0.78) + azimuth;
    const tilt = top ? 1 : Math.max(.22, Math.min(.88, .48 + elevation));
    const project = ([x, y, z]) => {
      const u = x * Math.cos(angle) - z * Math.sin(angle);
      const v = x * Math.sin(angle) + z * Math.cos(angle);
      return [u, top ? v : v * tilt - y * Math.sqrt(1 - tilt * tilt)];
    };
    const projectKey = [camera, azimuth, elevation].join(',');
    if (path !== previousPath || projectKey !== previousProjection) {
      const points = (path.length ? path : [point]).map(project);
      const floor = path.map(([x, , z]) => project([x, ground, z]));
      const xs = [...points, ...floor].map((p) => p[0]);
      const ys = [...points, ...floor].map((p) => p[1]);
      const scale = Math.min(465 / Math.max(1, Math.max(...xs) - Math.min(...xs)),
        188 / Math.max(1, Math.max(...ys) - Math.min(...ys)));
      const midX = (Math.min(...xs) + Math.max(...xs)) / 2;
      const midY = (Math.min(...ys) + Math.max(...ys)) / 2;
      projectedPoints = {points, floor, fit: ([x, y]) => [300 + (x - midX) * scale, 133 + (y - midY) * scale]};
      for (const [selector, track] of [['.fallback-path', points], ['.fallback-ground', floor]]) {
        stage.querySelector(selector).setAttribute('d', track.length ? 'M' + track.map(projectedPoints.fit).join('L') : '');
      }
      previousPath = path;
      previousProjection = projectKey;
      projectionChanged = true;
    }
    const {fit, points} = projectedPoints;
    if (shownMarks !== marked || projectionChanged) {
      stage.querySelector('.fallback-misses').innerHTML = marked.filter((index) => points[index]).map((index) => {
        const [x, y] = fit(points[index]);
        return `<circle cx="${x}" cy="${y}" r="3" fill="#f09571"/>`;
      }).join('');
      shownMarks = marked;
      projectionChanged = false;
    }
    const [px, py] = path.length ? fit(project(point)) : [300, 133];
    const base = path.length ? fit(project([point[0], ground, point[2]])) : [300, 202];
    stage.querySelector('.fallback-drop').setAttribute('d', `M${px},${py}L${base}`);
    const heading = sample?.heading_deg ?? 0;
    const angleDeg = heading + angle / radians;
    const roll = sample?.roll_deg ?? 0;
    const pitch = sample?.pitch_deg ?? 0;
    plane.setAttribute('transform', `translate(${px},${py}) rotate(${angleDeg}) scale(${path.length ? .48 : 1.45} ${path.length ? .39 : 1.15}) skewX(${roll * .37}) skewY(${pitch * .42})`);
  }

  function draw() {
    if (!viewVisible || document.hidden) return;
    if (render3D) {
      render3D.draw({path, ground, point, sample, camera: select.value, azimuth, elevation, wireframe});
    } else {
      fallback();
    }
  }

  function useFallback() {
    render3D = undefined;
    stage.querySelector('canvas')?.remove();
    stage.classList.remove('rendered');
    if (wireframeControl) wireframeControl.hidden = true;
    stage.querySelector('.view-type').textContent = 'Technical view';
    fallback();
  }

  new IntersectionObserver(async ([entry]) => {
    viewVisible = entry.isIntersecting;
    if (!viewVisible) return;
    draw();
    if (attempted || !window.WebGL2RenderingContext) return;
    attempted = true;
    // Keep the technical view visible throughout loading and context failures.
    try {
      const canvas = document.createElement('canvas');
      const context = canvas.getContext('webgl2', {antialias: true});
      if (!context) return;
      const {modelRenderer} = await import('./aircraft-renderer.mjs');
      const renderer = await modelRenderer(canvas, context, useFallback, {inspection, climb});
      stage.prepend(canvas);
      render3D = renderer;
      stage.classList.add('rendered');
      if (wireframeControl) wireframeControl.hidden = false;
      stage.querySelector('.view-type').textContent = inspection || climb ? '3D view' : '3D view · aircraft enlarged';
      draw();
      render3D.marks(marked);
      draw();
    } catch (error) {
      console.warn('Aircraft 3D view unavailable', error);
      useFallback();
    }
  }).observe(stage);
  new ResizeObserver(draw).observe(stage);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) draw(); });
  select.addEventListener('change', () => { azimuth = elevation = 0; draw(); });
  host.querySelector('[data-reset-view]').onclick = () => {
    select.selectedIndex = 0;
    azimuth = elevation = 0;
    draw();
  };
  for (const button of host.querySelectorAll('[data-orbit]')) {
    button.onclick = () => { azimuth += Number(button.dataset.orbit) * .27; draw(); };
  }
  host.querySelector('[data-wireframe]')?.addEventListener('change', (event) => {
    wireframe = event.target.checked;
    draw();
  });
  let pointer;
  stage.addEventListener('pointerdown', (event) => {
    if (!event.isPrimary || event.button !== 0 || event.target.closest('button')) return;
    stage.setPointerCapture(event.pointerId);
    pointer = {x: event.clientX, y: event.clientY, moved: false};
  });
  stage.addEventListener('pointermove', (event) => {
    if (!event.isPrimary || !pointer) return;
    const dx = event.clientX - pointer.x;
    const dy = event.clientY - pointer.y;
    if (!pointer.moved && Math.hypot(dx, dy) < 4) return;
    azimuth -= dx * .009;
    elevation = Math.min(.75, Math.max(-.25, elevation + dy * .009));
    pointer = {x: event.clientX, y: event.clientY, moved: true};
    draw();
  });
  stage.addEventListener('pointercancel', () => { pointer = undefined; });
  stage.addEventListener('pointerup', (event) => {
    if (!event.isPrimary || !pointer) return;
    if (!pointer.moved && pick && path.length) {
      let index;
      if (render3D) index = render3D.nearest(event);
      else {
        const svg = stage.querySelector('svg');
        const pos = new DOMPoint(event.clientX, event.clientY).matrixTransform(svg.getScreenCTM().inverse());
        const {points, fit} = projectedPoints;
        let minimum = Infinity;
        points.forEach((p, i) => {
          const [x, y] = fit(p);
          const distance = Math.hypot(x - pos.x, y - pos.y);
          if (distance < minimum) { minimum = distance; index = i; }
        });
        if (minimum > 26) index = undefined;
      }
      if (index !== undefined) pick(index);
    }
    pointer = undefined;
  });
  return {
    path(points, floor, onPick) { path = points; ground = floor; pick = onPick; },
    sample(row, position) {
      if (row === sample && position === point) return;
      sample = row;
      point = position;
      if (compass) {
        const heading = row.heading_deg;
        compass.firstElementChild.style.transform = `rotate(${heading}deg)`;
        compass.lastElementChild.textContent = heading.toFixed(0) + '° HDG';
      }
      draw();
    },
    marks(indices) {
      if (marked === indices) return;
      marked = indices;
      render3D?.marks(marked);
      draw();
    },
  };
}

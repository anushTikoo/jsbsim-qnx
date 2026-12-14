export const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');

export function playback(root, advance, interval) {
  let frame = 0;
  let last = 0;
  let visible = false;
  const play = root.querySelector('[data-play]');
  function pause() {
    cancelAnimationFrame(frame);
    frame = 0;
    last = 0;
    play.textContent = 'Play';
    play.setAttribute('aria-pressed', 'false');
    root.dataset.playing = 'false';
  }
  function tick(now) {
    if (!visible || document.hidden || !root.getClientRects().length) return pause();
    if (!last) last = now;
    const elapsed = now - last;
    if (elapsed >= interval) {
      last = now;
      if (!advance(Math.min(elapsed, 200))) return pause();
    }
    frame = requestAnimationFrame(tick);
  }
  play.setAttribute('aria-pressed', 'false');
  play.addEventListener('click', () => {
    if (frame) return pause();
    play.textContent = 'Pause';
    play.setAttribute('aria-pressed', 'true');
    root.dataset.playing = 'true';
    frame = requestAnimationFrame(tick);
  });
  new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    if (!visible) pause();
  }).observe(root);
  document.addEventListener('visibilitychange', () => { if (document.hidden) pause(); });
  return pause;
}

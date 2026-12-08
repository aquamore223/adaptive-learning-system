// Small motion helpers: scroll reveal + animated counters.
// Both respect the user's reduced-motion preference.

const reduced = () =>
  typeof window !== 'undefined' &&
  window.matchMedia &&
  window.matchMedia('(prefers-reduced-motion: reduce)').matches;

/** use:reveal — fade/slide an element in the first time it enters the viewport. */
export function reveal(node, options = {}) {
  if (reduced() || typeof IntersectionObserver === 'undefined') {
    node.classList.add('reveal', 'is-in');
    return {};
  }

  const { delay = 0, y = 18 } = options;
  node.classList.add('reveal');
  node.style.setProperty('--reveal-delay', `${delay}ms`);
  node.style.setProperty('--reveal-y', `${y}px`);

  const io = new IntersectionObserver(
    (entries) => {
      for (const entry of entries) {
        if (entry.isIntersecting) {
          node.classList.add('is-in');
          io.disconnect();
          break;
        }
      }
    },
    { threshold: 0.14, rootMargin: '0px 0px -8% 0px' }
  );

  io.observe(node);
  return { destroy: () => io.disconnect() };
}

/** use:countUp={{ to: 29, duration: 1100, suffix: '+' }} */
export function countUp(node, options = {}) {
  let current = { to: 0, duration: 1000, suffix: '', prefix: '' };
  let frame = 0;

  const update = (opts) => {
    current = { ...current, ...opts };
    cancelAnimationFrame(frame);

    if (reduced()) {
      node.textContent = `${current.prefix}${current.to}${current.suffix}`;
      return;
    }

    const start = performance.now();
    const from = 0;

    const tick = (now) => {
      const t = Math.min(1, (now - start) / Math.max(1, current.duration));
      const eased = 1 - Math.pow(1 - t, 3);
      const value = Math.round(from + (current.to - from) * eased);
      node.textContent = `${current.prefix}${value}${current.suffix}`;
      if (t < 1) frame = requestAnimationFrame(tick);
    };

    frame = requestAnimationFrame(tick);
  };

  update(options);
  return { update, destroy: () => cancelAnimationFrame(frame) };
}

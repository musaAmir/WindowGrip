// Interactive WindowGrip preview. It mirrors the app's behaviour: hold a shortcut and
// move the pointer (no click), resize from the nearest edge or corner, optional snap zones.
(() => {
  const scene = document.getElementById('demo');
  if (!scene) return;
  const desktop = scene.querySelector('[data-desktop]');
  const preview = scene.querySelector('[data-preview]');
  const status = scene.querySelector('[data-status]');
  const windows = [...scene.querySelectorAll('[data-window]')];
  const keycaps = [...document.querySelectorAll('kbd')];
  const symbols = { '⌃': 'ctrl', '⌥': 'alt', '⇧': 'shift', '⌘': 'meta' };
  const idleText = status.innerHTML;
  const DISTANCE = 20;                       // The app's default snap distance.
  const CORNER = Math.max(28, DISTANCE + 24); // SnapEdge.cornerSize(for:)
  const MIN = { w: 180, h: 120 };

  let keys = { ctrl: false, alt: false, shift: false, meta: false };
  let dragMode = 'move';
  let snapping = true;
  let pointer = null;
  let gesture = null;

  const size = () => ({ w: desktop.clientWidth, h: desktop.clientHeight });
  const frameOf = (el) => ({ x: el.offsetLeft, y: el.offsetTop, w: el.offsetWidth, h: el.offsetHeight });
  const title = (el) => el.querySelector('.titlebar span:last-child').textContent;

  function place(el, f) {
    const s = size();
    el.style.left = `${(f.x / s.w) * 100}%`;
    el.style.top = `${(f.y / s.h) * 100}%`;
    el.style.width = `${(f.w / s.w) * 100}%`;
    el.style.height = `${(f.h / s.h) * 100}%`;
  }

  function chord() {
    const { ctrl, alt, shift, meta } = keys;
    if (meta && ctrl && !alt && !shift) return 'move';
    if (meta && alt && !ctrl && !shift) return 'resize';
    return null;
  }

  function windowAt(p) {
    for (let i = windows.length - 1; i >= 0; i--) {
      const f = frameOf(windows[i]);
      if (p.x >= f.x && p.x <= f.x + f.w && p.y >= f.y && p.y <= f.y + f.h) return windows[i];
    }
    return null;
  }

  // ResizeAnchor: thirds of the window decide which edges follow; the middle means bottom-right.
  function anchorFor(p, f) {
    const side = (v, start, len) => (v < start + len / 3 ? -1 : v > start + (len * 2) / 3 ? 1 : 0);
    let sx = side(p.x, f.x, f.w), sy = side(p.y, f.y, f.h);
    if (sx === 0 && sy === 0) { sx = 1; sy = 1; }
    return { sx, sy };
  }

  function zoneAt(p) {
    const { w, h } = size();
    const left = p.x <= CORNER, right = p.x >= w - CORNER, top = p.y <= CORNER, bottom = p.y >= h - CORNER;
    if (top && left) return ['Upper-left quarter', { x: 0, y: 0, w: w / 2, h: h / 2 }];
    if (top && right) return ['Upper-right quarter', { x: w / 2, y: 0, w: w / 2, h: h / 2 }];
    if (bottom && left) return ['Lower-left quarter', { x: 0, y: h / 2, w: w / 2, h: h / 2 }];
    if (bottom && right) return ['Lower-right quarter', { x: w / 2, y: h / 2, w: w / 2, h: h / 2 }];
    if (p.y <= DISTANCE) return ['Fill', { x: 0, y: 0, w, h }];
    if (p.x <= DISTANCE) return ['Left half', { x: 0, y: 0, w: w / 2, h }];
    if (p.x >= w - DISTANCE) return ['Right half', { x: w / 2, y: 0, w: w / 2, h }];
    if (p.y >= h - DISTANCE) return ['Bottom half', { x: 0, y: h / 2, w, h: h / 2 }];
    return null;
  }

  function say(html) { status.innerHTML = html; }

  function start(mode, p, source) {
    const el = windowAt(p);
    if (!el) return false;
    const frame = frameOf(el);
    gesture = { mode, el, source, start: p, frame, anchor: mode === 'resize' ? anchorFor(p, frame) : null, zone: null };
    el.classList.remove('snapping');
    el.classList.add('grabbed');
    say(`${mode === 'move' ? 'Moving' : 'Resizing'} “${title(el)}”`);
    return true;
  }

  function update(p) {
    const g = gesture, f = g.frame, s = size();
    const dx = p.x - g.start.x, dy = p.y - g.start.y;
    let next;
    if (g.mode === 'move') {
      next = { x: f.x + dx, y: f.y + dy, w: f.w, h: f.h };
      next.x = Math.min(Math.max(next.x, 60 - f.w), s.w - 60);
      next.y = Math.min(Math.max(next.y, 0), s.h - 34);
    } else {
      const { sx, sy } = g.anchor;
      next = { ...f };
      if (sx === -1) { next.w = Math.max(MIN.w, f.w - dx); next.x = f.x + f.w - next.w; }
      if (sx === 1) next.w = Math.max(MIN.w, f.w + dx);
      if (sy === -1) { next.h = Math.max(MIN.h, f.h - dy); next.y = f.y + f.h - next.h; }
      if (sy === 1) next.h = Math.max(MIN.h, f.h + dy);
    }
    place(g.el, next);
    g.zone = g.mode === 'move' && snapping ? zoneAt(p) : null;
    if (g.zone) {
      const [name, z] = g.zone;
      Object.assign(preview.style, { left: `${z.x}px`, top: `${z.y}px`, width: `${z.w}px`, height: `${z.h}px` });
      preview.hidden = false;
      say(`Let go to snap: ${name}`);
    } else {
      preview.hidden = true;
      if (g.mode === 'move') say(`Moving “${title(g.el)}”`);
    }
  }

  function end() {
    const g = gesture;
    if (!g) return;
    gesture = null;
    g.el.classList.remove('grabbed');
    preview.hidden = true;
    if (g.zone) {
      g.el.classList.add('snapping');
      place(g.el, g.zone[1]);
      g.el.addEventListener('transitionend', () => g.el.classList.remove('snapping'), { once: true });
    }
    say(idleText);
  }

  function local(e) {
    const r = desktop.getBoundingClientRect();
    return { x: e.clientX - r.left, y: e.clientY - r.top, inside: e.clientX >= r.left && e.clientX <= r.right && e.clientY >= r.top && e.clientY <= r.bottom };
  }

  function syncKeys(e) {
    keys = { ctrl: e.getModifierState('Control'), alt: e.getModifierState('Alt'), shift: e.getModifierState('Shift'), meta: e.getModifierState('Meta') };
    keycaps.forEach((k) => k.classList.toggle('on', !!keys[symbols[k.textContent]]));
    const mode = chord();
    if (gesture && gesture.source === 'keys' && gesture.mode !== mode) end();
    if (mode && !gesture && pointer && pointer.inside) start(mode, pointer, 'keys');
  }

  document.addEventListener('keydown', syncKeys);
  document.addEventListener('keyup', syncKeys);
  window.addEventListener('blur', () => {
    keys = { ctrl: false, alt: false, shift: false, meta: false };
    keycaps.forEach((k) => k.classList.remove('on'));
    if (gesture && gesture.source === 'keys') end();
  });

  document.addEventListener('pointermove', (e) => {
    pointer = local(e);
    if (gesture) { update(pointer); return; }
    const mode = chord();
    if (mode && pointer.inside) start(mode, pointer, 'keys');
  });

  // Without a keyboard: the chosen mode applies while dragging a window.
  desktop.addEventListener('pointerdown', (e) => {
    if (gesture || e.button > 0) return;
    const p = local(e);
    if (start(dragMode, p, 'pointer')) {
      desktop.setPointerCapture(e.pointerId);
      e.preventDefault();
    }
  });
  const release = () => { if (gesture && gesture.source === 'pointer') end(); };
  desktop.addEventListener('pointerup', release);
  desktop.addEventListener('pointercancel', release);

  scene.querySelectorAll('[data-mode]').forEach((button) => {
    button.addEventListener('click', () => {
      dragMode = button.dataset.mode;
      scene.querySelectorAll('[data-mode]').forEach((b) => b.setAttribute('aria-pressed', String(b === button)));
    });
  });
  const snapButton = scene.querySelector('[data-snap]');
  snapButton.addEventListener('click', () => {
    snapping = !snapping;
    snapButton.setAttribute('aria-pressed', String(snapping));
  });

  // Section entrances, staggered. Content stays visible when this can't run.
  const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (reduce || !('IntersectionObserver' in window)) return;
  const groups = document.querySelectorAll('.section-heading, .feature-layout, .snap-inner, .philosophy-inner, .questions, .download-panel');
  const observer = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (!entry.isIntersecting) return;
      entry.target.querySelectorAll('.reveal').forEach((el) => el.classList.add('shown'));
      observer.unobserve(entry.target);
    });
  }, { rootMargin: '0px 0px -12% 0px' });
  groups.forEach((group) => {
    const parts = group.querySelectorAll(':scope > *, .feature-list article, .snap-points li, .principles article, .faq-list details');
    parts.forEach((el, i) => {
      el.classList.add('reveal');
      el.style.transitionDelay = `${Math.min(i, 8) * 70}ms`;
    });
    observer.observe(group);
  });
})();

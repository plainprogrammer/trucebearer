// SPDX-License-Identifier: AGPL-3.0-or-later
// (C) 2026 James Thompson. License text: /assets/js/LICENSE.txt
// The home page: scrolling plays the game on the map, and the demo plays in its frame.
{
  const $ = id => document.getElementById(id);
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const clamp01 = x => Math.max(0, Math.min(1, x)), lerp = (a, b, p) => a + (b - a) * p;
  const h = html => { const d = document.createElement('div'); d.innerHTML = html; return d.firstElementChild; };

  // ---- The map: scroll position picks the moment of a 60-second game ----
  const FROM = 1.3, TO = 54.4;   // first arrows drawn, to the last board before it resets
  const box = $('map'), film = $('film');
  let draw, W0 = 0, H0 = 0, now = calm ? FROM : 0, busy = false, last = 0;
  const build = () => {
    const w = box.clientWidth, H = box.clientHeight;
    if (w === W0 && Math.abs(H - H0) < 2) return;
    W0 = w; H0 = H; box.textContent = '';
    const r = H / w, p = clamp01((r - .5625) / 1.215);   // 0 wide, 1 tall
    draw = TBMap().game({ stage: box, h, W: w, H }, {
      w: [Math.min(880, 844 / r), Math.min(960, 915 / r)], pull: [lerp(1.6, 2.6, p), lerp(2.4, .6, p)], at: [lerp(0, 20, p), lerp(20, 0, p)] });
    draw(now);
  };
  const aim = () => {
    if (calm) return FROM;
    const y = scrollY, vh = innerHeight, top = film.offsetTop, hid = Math.max(0, film.offsetHeight - vh);
    const span = document.documentElement.scrollHeight - vh - hid;   // no game time passes behind the demo
    return lerp(FROM, TO, clamp01((y - Math.max(0, Math.min(hid, y - top))) / span));
  };
  const step = ts => {
    const dt = Math.max(0, Math.min(.05, (ts - last) / 1000)); last = ts;
    const to = aim(), gap = to - now;
    now = Math.abs(gap) < .004 ? to : now + gap * (1 - Math.exp(-dt * 7));
    draw(now);
    if (now !== to) requestAnimationFrame(step); else busy = false;
  };
  const wake = () => { if (!busy) { busy = true; last = performance.now(); requestAnimationFrame(step); } };
  build(); wake();
  addEventListener('scroll', wake, { passive: true });

  // ---- The demo: the "Join a game and take a turn" film, drawn live ----
  const stage = $('stage'), screen = $('screen'), W = {}, ease = { eio: x => x < .5 ? 4 * x ** 3 : 1 - (2 - 2 * x) ** 3 / 2, eo: x => 1 - (1 - x) ** 3 };
  let scale = 1, narrow = false;
  TBFilm.kit(W);
  const card = W.card, captions = W.captions;
  W.captions = (kit, list) => { kit.caps = list; return captions(kit, list); };
  const rect = el => { const a = el.getBoundingClientRect(), s = stage.getBoundingClientRect(); return { x: (a.left - s.left) / scale, y: (a.top - s.top) / scale, w: a.width / scale, h: a.height / scale }; };
  let made = {};
  const scene = i => {
    const [id, dur] = TBFilm.scenes[i];
    if (made[id]) return made[id];
    const root = h('<div class="scene"></div>'); stage.append(root);
    const kit = { ...ease, clamp01, lerp, seg: (t, a, b) => clamp01((t - a) / (b - a)), stage: root, h, dur, W: 1920, H: 1080, srect: rect,
      center: el => () => { const r = rect(el); return [r.x + r.w / 2, r.y + r.h / 2]; } };
    // on a phone the view is 600 units wide, so a wide card stacks and shrinks to fit
    W.card = (k, html, s, width = 390, x = 960) => {
      if (!narrow) return card(k, html, s, width, x);
      const thin = Math.min(width, 400), c = card(k, html, Math.min(s, 560 / thin), thin, 960);
      c.el.querySelectorAll('.kit-pair').forEach(e => { e.style.flexDirection = 'column'; });
      return c; };
    let def; kit.scene = (_, d) => { def = d; };
    TBFilm.make[id](kit, W); def.init(kit);
    return made[id] = { root, kit, def };
  };
  const STEPS = [['Join', 'scan'], ['Order', 'move'], ['Submit', 'submit'], ['Reveal', 'reveal'], ['Board', 'board']];
  const starts = []; let LEN = 0;
  TBFilm.scenes.forEach(([, d]) => { starts.push(LEN); LEN += d; });
  const marks = STEPS.map(([, id]) => starts[TBFilm.scenes.findIndex(s => s[0] === id)]);
  const tabs = STEPS.map(([word], n) => { const b = h('<button type="button"><i></i></button>'); b.append(word); $('bar').append(b); b.onclick = () => { T = marks[n]; paint(); go(true); }; return b; });
  let T = 0, on = false, stopped = calm, tick = 0, shown = -1;
  const paint = () => {
    let i = starts.length - 1; while (starts[i] > T) i--;
    const s = scene(i), t = T - starts[i];
    if (shown !== i) { shown = i; Object.values(made).forEach(m => { m.root.style.display = m === s ? '' : 'none'; }); }
    s.def.render(t, s.kit);
    const cap = (s.kit.caps || []).find(([a, b]) => t >= a && t < b);
    if (cap && $('say').textContent !== cap[2]) $('say').textContent = cap[2];
    tabs.forEach((b, n) => { const end = marks[n + 1] ?? LEN, here = T >= marks[n] && T < end;
      here ? b.setAttribute('aria-current', 'step') : b.removeAttribute('aria-current'); b.firstChild.style.width = 100 * clamp01((T - marks[n]) / (end - marks[n])) + '%'; });
  };
  const run = ts => { if (!on) return; T += Math.max(0, Math.min(.1, (ts - tick) / 1000)); tick = ts; if (T >= LEN) T = 0; paint(); requestAnimationFrame(run); };
  const go = yes => { stopped = !yes; $('play').textContent = yes ? 'Pause' : 'Play'; if (yes && !on) { on = true; tick = performance.now(); requestAnimationFrame(run); } if (!yes) on = false; };
  $('play').onclick = () => go(!on);
  const fit = () => {
    const was = narrow; narrow = matchMedia('(max-width: 960px)').matches;
    scale = screen.clientWidth / (narrow ? 600 : 1920);
    stage.style.transform = 'scale(' + scale + ')' + (narrow ? ' translate(-660px, -4px)' : '');
    if (was !== narrow) { stage.textContent = ''; made = {}; shown = -1; }
    if (shown >= 0 || was !== narrow) paint();
  };
  fit();
  const seen = new IntersectionObserver(([e]) => { if (e.isIntersecting) { if (shown < 0) paint(); if (!stopped) go(true); } else if (on) { on = false; } }, { threshold: .35 });
  const near = new IntersectionObserver(([e]) => { if (e.isIntersecting) { if (shown < 0) paint(); near.disconnect(); } }, { rootMargin: '600px' });
  seen.observe(screen); near.observe(screen);
  addEventListener('resize', () => { build(); fit(); wake(); });
}

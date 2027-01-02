// SPDX-License-Identifier: AGPL-3.0-or-later
// (C) 2026 James Thompson. License text: /assets/js/LICENSE.txt
// A whole game on the map, as a function of time: nothing is kept between two moments, so scrolling back works.
// Shapes: assets/data/map.js. The game: assets/data/game.js. Pieces and colors: assets/data/pieces.js.
window.TBMap = () => { const W = {};

W.plan = TBGame;
W.POS = TBMapData.positions;
W.NEUTRAL = TBMapData.neutral;
W.AREAS = TBMapData.areas;

const NS = 'http://www.w3.org/2000/svg';
const el = (tag, at, into) => { const e = document.createElementNS(NS, tag); for (const k in at) e.setAttribute(k, at[k]); if (into) into.append(e); return e; };
const c01 = x => x < 0 ? 0 : x > 1 ? 1 : x, seg = (t, a, b) => c01((t - a) / (b - a)), io = x => x * x * x * (x * (6 * x - 15) + 10);
const lerp = (a, b, p) => a + (b - a) * p, mix = (a, b, p) => [lerp(a[0], b[0], p), lerp(a[1], b[1], p)];
const set = (e, k, v) => { if (e['_' + k] !== v) { e['_' + k] = v; e.setAttribute(k, v); } };
W.POWER = TBPieces.colors;
W.LOOK = { sea: '#2b3a44', land: '#4c6573', off: '#364954', swiss: '#3d515d', line: '#22262b', edge: '#a7c4d4', tint: .62 };
const ARMY = TBPieces.army.body;
const FLEET = TBPieces.fleet.body;
const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const blend = (a, b, p) => { const x = rgb(a), y = rgb(b); return '#' + x.map((v, i) => Math.round(lerp(v, y[i], p)).toString(16).padStart(2, '0')).join(''); };

// the whole game on the map, as a pure function of t. cam: {w: [narrow, wide], pull: [x, y]}
W.game = (kit, cam) => {
  const { beats, units, len } = W.plan, K = W.LOOK, P = W.POS, ratio = kit.H / kit.W;
  const root = kit.h('<div class="ground"><svg width="' + kit.W + '" height="' + kit.H + '"></svg></div>');
  kit.stage.append(root);
  const svg = root.firstChild, land = {};
  el('path', { d: W.NEUTRAL, fill: K.off, stroke: K.line, 'stroke-width': .5 }, svg);
  for (const [id, kind, d] of W.AREAS) {
    const e = el('path', { d, 'fill-rule': 'evenodd', fill: kind === 's' ? K.sea : kind === 'i' ? K.swiss : K.land, stroke: kind === 's' ? '#3d515d' : K.line, 'stroke-width': kind === 's' ? .7 : .9, 'stroke-linejoin': 'round' }, svg);
    if (kind === 'l') land[id] = e;
  }
  const arrows = el('g', {}, svg), pieces = el('g', {}, svg);

  // tint of each home and conquered center, beat by beat
  const color = (b, id) => { const o = beats[b].own[id]; return o ? blend(K.land, W.POWER[o], K.tint) : K.land; };
  const centers = [...new Set(beats.flatMap(b => Object.keys(b.own)))].filter(id => land[id]);
  const tint = (b, u) => { for (const id of centers) {
    let c = color(b, id), from = b ? color(b - 1, id) : c;
    if (from !== c) c = blend(from, c, io(seg(u, 0, 1)));
    if (beats[b].k === 'z') { const home = color(0, id); if (home !== c) c = blend(c, home, io(seg(u, 1.7, 3.3))); }
    set(land[id], 'fill', c);
  } };

  // where every unit stands at the start of each beat, and how far a crowded-out unit sits from the middle
  const where = units.map(u => { let at = u.at, off = null, gone = false; return beats.map((_, b) => {
    const e = u.ev[b], s = { on: b >= u.born && !gone, at, off, e };
    if (e && e.k === 'move') at = e.to;
    if (e && e.k === 'ret') { at = e.to; off = null; }
    if (e && e.k === 'die') gone = true;
    if (e && e.out) { const a = P[units[e.by].ev[b].to], q = P[W.atBeat(units[e.by], b)], l = Math.hypot(a[0] - q[0], a[1] - q[1]) || 1; off = [(a[0] - q[0]) / l * 21, (a[1] - q[1]) / l * 21]; }
    return s; }); });
  const byProv = beats.map((_, b) => { const m = {}; units.forEach((u, i) => { const s = where[i][b]; if (s.on && !s.off) m[s.at.slice(0, 3)] = i; }); return m; });

  // one piece per unit
  const G = units.map(u => {
    const g = el('g', {}, pieces);
    g.innerHTML = '<circle r="13.5" fill="' + K.line + '" opacity=".38"/><g><circle r="13" fill="' + W.POWER[u.p] + '" stroke="' + K.edge + '" stroke-width="1.5"/><path fill="#dde8ee" transform="' +
      (u.y === 'A' ? 'translate(-7.5,-10.1) scale(.65)' : 'translate(-9.8,-6.8) scale(.61)') + '" d="' + (u.y === 'A' ? ARMY : FLEET) + '"/></g>';
    return { g, sh: g.children[0], body: g.children[1] };
  });
  const put = (i, x, y, lift, show, size = 1) => { const o = G[i];
    set(o.g, 'opacity', show.toFixed(3)); if (show <= 0) return;
    set(o.g, 'transform', 'translate(' + x.toFixed(2) + ' ' + y.toFixed(2) + ') scale(' + size.toFixed(3) + ')');
    set(o.sh, 'transform', 'translate(' + (1.6 + 5 * lift).toFixed(2) + ' ' + (2 + 7 * lift).toFixed(2) + ')');
    set(o.body, 'transform', 'translate(0 ' + (-4 * lift).toFixed(2) + ') scale(' + (1 + .14 * lift).toFixed(3) + ')'); };

  // the path of an order: straight, or bent through the fleet that carries it
  const route = (a, b, via) => { const c = via ? via.map(v => P[v]).reduce((s, q) => [s[0] + q[0] / via.length, s[1] + q[1] / via.length], [0, 0]) : null;
    if (!c) return p => mix(a, b, p);
    const m = [2 * c[0] - (a[0] + b[0]) / 2, 2 * c[1] - (a[1] + b[1]) / 2];
    return p => mix(mix(a, m, p), mix(m, b, p), p); };
  const slow = (a, b) => 1.1 + .7 * c01(Math.hypot(a[0] - b[0], a[1] - b[1]) / 260);   // long moves take longer
  const lag = i => (i * 7 % 11) / 11;   // a steady scatter, so that pieces don't move as one block

  // a pool of arrows, reused by every movement beat
  const orders = beats.map((B, b) => B.k !== 'm' ? [] : units.flatMap((u, i) => {
    const s = where[i][b], e = s.e; if (!s.on || !e) return [];
    const a = P[s.at];
    if (e.k === 'move' || e.k === 'bounce') return [{ i, color: W.POWER[u.p], path: route(a, P[e.to], e.via), len: Math.hypot(a[0] - P[e.to][0], a[1] - P[e.to][1]), go: true, stop: e.k === 'bounce' }];
    if (e.k === 'sup') { const j = byProv[b][e.a], x = P[where[j][b].at], y = e.b ? mix(x, P[where[j][b].e.to && where[j][b].e.to.slice(0, 3) === e.b ? where[j][b].e.to : e.b], .5) : x;
      return [{ i, color: W.POWER[u.p], path: route(a, y), len: Math.hypot(a[0] - y[0], a[1] - y[1]), dash: true, cut: e.cut, near: e.b ? 3 : 16 }]; }
    return []; }));
  const pool = Array.from({ length: Math.max(...orders.map(o => o.length)) }, () => { const g = el('g', {}, arrows);
    return { g, under: el('path', { fill: 'none', stroke: K.edge, 'stroke-width': 5.4, 'stroke-linecap': 'round' }, g), line: el('path', { fill: 'none', 'stroke-width': 3.4, 'stroke-linecap': 'round' }, g), tip: el('path', { stroke: K.edge, 'stroke-width': 1, 'stroke-linejoin': 'round' }, g) }; });
  const drawOrders = (b, u) => pool.forEach((A, n) => {
    const o = orders[b][n]; let show = 0, p = 0;
    if (o) { const l = lag(o.i) * .5; p = io(seg(u, .15 + l, 1.05 + l)); show = p > .01 ? 1 - seg(u, (o.cut ? 2.1 : 3.4) + l, (o.cut ? 2.5 : 4.2) + l) : 0; }
    set(A.g, 'opacity', (show * (o && o.dash ? .7 : .9)).toFixed(3)); if (show <= 0) return;
    const t0 = Math.min(.35, 15 / o.len), t1 = 1 - Math.min(.35, (o.dash ? o.near : 11) / o.len), end = lerp(t0, t1, p), pts = [];
    for (let k = 0; k <= 12; k++) pts.push(o.path(lerp(t0, end, k / 12)).map(v => v.toFixed(1)).join(' '));
    const d = 'M' + pts.join('L');
    set(A.line, 'd', d); set(A.line, 'stroke', o.color); set(A.line, 'opacity', o.dash ? 0 : 1);
    set(A.under, 'd', d); set(A.under, 'stroke-width', o.dash ? 1.9 : 5.4); set(A.under, 'stroke-dasharray', o.dash ? '5 5.5' : 'none');
    const e = o.path(end), f = o.path(Math.max(0, end - .04)), an = Math.atan2(e[1] - f[1], e[0] - f[0]), C = Math.cos(an), S = Math.sin(an);
    set(A.tip, 'opacity', o.dash ? 0 : 1); set(A.tip, 'fill', o.color);
    set(A.tip, 'd', 'M' + [[7, 0], [-4.5, -6], [-4.5, 6]].map(([x, y]) => (e[0] + x * C - y * S).toFixed(1) + ' ' + (e[1] + x * S + y * C).toFixed(1)).join('L') + 'Z');
  });

  const drawUnits = (b, u) => units.forEach((un, i) => {
    const s = where[i][b], e = s.e, k = beats[b].k, l = lag(i);
    if (k === 'z' && i < 22) {   // the board is set up again for the next game
      const p = io(seg(u, 2.6 + l * .8, 3.4 + l * .8)), h = P[un.at];
      if (p > 0) return put(i, h[0], h[1], 1 - p, p, 1 + .25 * (1 - p)); }
    if (!s.on) return put(i, 0, 0, 0, 0);
    let [x, y] = P[s.at], lift = 0, show = 1, size = 1;
    if (s.off) { x += s.off[0]; y += s.off[1]; }
    if (k === 'z') { const p = io(seg(u, 1 + l * .6, 1.8 + l * .6)); show = 1 - p; size = 1 - .25 * p; }
    if (k === 'a' && un.born === b) { const p = io(seg(u, .2 + l * .6, .9 + l * .6)); show = p; lift = 1 - p; size = 1 + .25 * (1 - p); }
    if (e) {
      const go = 1.55 + l * .6;
      if (e.k === 'move') { const p = io(seg(u, go, go + slow(P[s.at], P[e.to]))); [x, y] = route(P[s.at], P[e.to], e.via)(p); lift = Math.sin(Math.PI * p); }
      if (e.k === 'bounce') { const p = .44 * (io(seg(u, go, go + .85)) - io(seg(u, go + 1, go + 1.85))); [x, y] = route(P[s.at], P[e.to], e.via)(p); lift = Math.min(1, p * 4); }
      if (e.k === 'ret') { const p = io(seg(u, .1, 1)), q = P[e.to]; x = lerp(x, q[0], p); y = lerp(y, q[1], p); lift = Math.sin(Math.PI * p); }
      if (e.k === 'die') { const p = io(seg(u, .15, .85)); show = 1 - p; size = 1 - .35 * p; }
      if (e.out) { const g = 1.55 + lag(e.by) * .6, p = io(seg(u, g + .6, g + 1.15)), o = where[i][b + 1].off; x += o[0] * p; y += o[1] * p; }
    }
    put(i, x, y, lift, show, size);
  });

  // a drifting camera that leans toward the fighting and ends where it began
  const keys = beats.filter(b => b.k === 'm' || b.k === 'z').map((b, n) => ({ t: b.t + 1.8, x: 500 + (b.c[0] - 540) * cam.pull[0] + cam.at[0], y: 480 + (b.c[1] - 566) * cam.pull[1] + cam.at[1], w: cam.w[n % 2] }));
  const N = keys.length, key = n => { const k = keys[(n % N + N) % N]; return { ...k, t: k.t + Math.floor(n / N) * len }; };
  const view = t => { let n = -1; while (key(n + 1).t <= t) n++;
    const [a, b, c, d] = [key(n - 1), key(n), key(n + 1), key(n + 2)], h = c.t - b.t, p = (t - b.t) / h;
    const f = q => { const m0 = (c[q] - a[q]) / (c.t - a.t) * h, m1 = (d[q] - b[q]) / (d.t - b.t) * h, p2 = p * p, p3 = p2 * p; return (2 * p3 - 3 * p2 + 1) * b[q] + (p3 - 2 * p2 + p) * m0 + (3 * p2 - 2 * p3) * c[q] + (p3 - p2) * m1; };
    const w = f('w'), v = w * ratio, soft = (x, lo, hi) => Math.max(lo, Math.min(hi, x));
    set(svg, 'viewBox', [soft(f('x'), w / 2 + 2, 998 - w / 2) - w / 2, soft(f('y'), v / 2 + 2, 935 - v / 2) - v / 2, w, v].map(z => z.toFixed(3)).join(' ')); };

  return t => { t = ((t % len) + len) % len; let b = beats.length - 1; while (beats[b].t > t) b--; const u = t - beats[b].t; view(t); tint(b, u); drawOrders(b, u); drawUnits(b, u); };
};
// where a unit stood when a beat began
W.atBeat = (u, b) => { let at = u.at; for (let n = u.born; n < b; n++) { const e = u.ev[n]; if (e && (e.k === 'move' || e.k === 'ret')) at = e.to; } return at; };

return W; };

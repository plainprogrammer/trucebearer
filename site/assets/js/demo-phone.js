// SPDX-License-Identifier: AGPL-3.0-or-later
// (C) 2026 James Thompson. License text: /assets/js/LICENSE.txt
// "Join a game and take a turn", drawn live: the phone it plays on, and what moves around it (taps, cards, captions).
// The screens are in demo-screens.js, the scenes in demo-scenes.js. home.js plays them.
window.TBFilm = {
  scenes: [["scan", 6], ["power", 3.5], ["seat", 5], ["move", 6], ["support", 8], ["submit", 5], ["change", 8], ["waiting", 6.5], ["reveal", 6], ["results", 8.5], ["board", 5.5]],
  make: {},   // demo-scenes.js
  kit: W => { TBFilm.phone(W); TBFilm.screens(W); }
};

TBFilm.phone = W => {

// "Friday Night": England hosts, the viewer is France, Spring 1901. Every move checked with the trucebearer-adjudicator rules.
W.plan = { phoneLeft: 960 - 418 * 1.2 / 2, phoneTop: 24, scale: 1.2 };

{
const ramp = (t, a, d = .25) => Math.max(0, Math.min(1, (t - a) / d));
W.ramp = ramp;
// one generic phone, always in the same place; screens stack inside it
W.phone = (kit, screens) => {
  const root = kit.h('<div class="kit-phone">' +
    '<div class="kit-body"></div>' +
    '<div class="kit-ear"></div>' +
    '<div class="kit-screen"></div></div>');
  Object.assign(root.style, { left: W.plan.phoneLeft + 'px', top: W.plan.phoneTop + 'px', transform: 'scale(' + W.plan.scale + ')' });
  kit.stage.append(root);
  const screen = root.querySelector('.kit-screen');
  const layers = screens.map(html => { const d = kit.h('<div class="kit-layer">' + html + '</div>'); d.querySelector('.tb').style.height = '712px'; screen.append(d); return d; });
  return { root, layers,
    // times: [[t, index]], the first one on at the start
    show(t, times) { let k = 0; times.forEach((e, i) => { if (t >= e[0]) k = i; });
      const cur = times[k][1], prev = k ? times[k - 1][1] : cur, p = k ? ramp(t, times[k][0], .2) : 1;
      layers.forEach((l, i) => { l.style.opacity = i === cur ? p : (i === prev && p < 1 ? 1 : 0); l.style.zIndex = i === cur ? 2 : 1; }); } };
};
// a long page scrolls as a whole, as the app's does: to an element's top, starting from another's or the page's
W.scroll = (layer, to, p = 1, from) => {
  const app = layer.firstElementChild, top = el => el ? el.offsetTop - app.offsetTop - 12 : 0;
  app.scrollTop = top(from) + (top(to) - top(from)) * p;
};
// a tap: a ring closes on the control, the control takes its pressed look, the ring lets go
W.tap = (kit, el, at) => {
  const ring = kit.h('<div class="kit-tap"><div></div></div>');
  kit.stage.append(ring);
  return t => {
    const u = t - at, on = u > -.45 && u < .5;
    el.toggleAttribute('data-press', u > -.05 && u < .3);
    ring.style.opacity = on ? (u < 0 ? ramp(t, at - .45, .2) : 1 - ramp(t, at + .2, .3)) : 0;
    if (!on) return;
    const [x, y] = kit.center(el)(), s = u < 0 ? 1.7 - .7 * ramp(t, at - .45, .45) : 1 + .35 * ramp(t, at + .1, .4);
    ring.style.transform = 'translate(' + x + 'px,' + y + 'px) scale(' + s + ')';
  };
};
// a large copy of one card, which takes the phone's place
W.card = (kit, html, scale, width = 390, x = 960) => {
  const d = kit.h('<div class="kit-card"><div class="tb card">' + html + '</div></div>');
  d.style.left = x + 'px'; d.firstChild.style.width = width + 'px';
  kit.stage.append(d);
  return { el: d, set(p) { d.style.opacity = p; d.style.transform = 'translate(-50%,-50%) scale(' + scale * (.94 + .06 * p) + ')'; } };
};
W.lift = (t, phone, card, t0, t1 = 1e9) => {
  const out = ramp(t, t0, .2), back = ramp(t, t1 + .2, .2);
  phone.root.style.opacity = 1 - out * (1 - back);
  card.set(ramp(t, t0 + .15, .3) * (1 - ramp(t, t1, .2)));
};
// the caption strip along the bottom: [[from, to, words]]
W.captions = (kit, list) => {
  const els = list.map(([, , words]) => { const d = kit.h('<div class="kit-cap"><p></p></div>'); d.firstChild.textContent = words; kit.stage.append(d); return d; });
  return t => list.forEach(([a, b], i) => { els[i].style.opacity = (a <= 0 ? 1 : ramp(t, a, .2)) * (b >= kit.dur ? 1 : 1 - ramp(t, b - .2, .2)); });
};
// which step we are on, and whose phone this is
W.chapter = (kit, word, who) => {
  const d = kit.h('<div class="kit-chap"><p class="kit-chap-word"></p><p class="kit-chap-who"></p></div>');
  d.children[0].textContent = word; d.children[1].textContent = who || ''; kit.stage.append(d);
  return d;
};
W.ground = (kit, color) => { const d = kit.h('<div class="ground"></div>'); if (color) d.style.background = color; kit.stage.append(d); };
}
};

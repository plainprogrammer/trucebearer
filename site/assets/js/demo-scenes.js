// SPDX-License-Identifier: AGPL-3.0-or-later
// (C) 2026 James Thompson. License text: /assets/js/LICENSE.txt
// The demo's eleven scenes. Each has init, which builds it once, and render, which draws its moment t.
Object.assign(TBFilm.make, {
scan: (kit, W) => {
const { seg, eio, clamp01 } = kit;
kit.scene('scan', {
  init(kit) {
    W.ground(kit);
    // England hosts and has joined; nobody else has yet
    this.phone = W.phone(kit, [W.ui.host({ austria: -1, france: -1, germany: -1, italy: -1, russia: -1, turkey: -1 }), W.ui.join('')]);
    this.chap = W.chapter(kit, 'Join', 'The host’s phone');
    this.code = this.phone.layers[1].querySelector('[data-v=code]');
    this.host = this.phone.layers[0].querySelector('[data-v=host]');
    this.qr = this.phone.layers[0].querySelector('.qr-card__code');
    this.corners = [[0, 0], [1, 0], [0, 1], [1, 1]].map(([i, j]) => { const d = kit.h('<div class="kit-corner"></div>'); d.style.borderWidth = (j ? 0 : 8) + 'px ' + (i ? 8 : 0) + 'px ' + (j ? 8 : 0) + 'px ' + (i ? 0 : 8) + 'px'; kit.stage.append(d); return d; });
    this.tap = W.tap(kit, this.phone.layers[1].querySelector('[data-v=join]'), 4.9);
    this.cap = W.captions(kit, [[0, 6, 'Scan the host’s QR code, or type the code at /join']]);
  },
  render(t, kit) {
    this.phone.show(t, [[0, 0], [2.6, 1]]);
    W.scroll(this.phone.layers[0], this.host);
    this.chap.children[1].textContent = t < 2.7 ? 'The host’s phone' : 'Your phone';
    const r = kit.srect(this.qr), grow = 30 * (1 - eio(seg(t, .5, 1.3))) + 6;
    this.corners.forEach((d, k) => { const i = k % 2, j = k > 1 ? 1 : 0;
      d.style.left = (i ? r.x + r.w - 56 + grow : r.x - grow) + 'px'; d.style.top = (j ? r.y + r.h - 56 + grow : r.y - grow) + 'px';
      d.style.opacity = W.ramp(t, .5, .2) * (1 - W.ramp(t, 2.4, .2)); });
    this.code.textContent = 'AX4 XM4'.slice(0, Math.floor(clamp01(seg(t, 3.0, 4.3)) * 7 + .001)) || ' ';
    this.tap(t);
    this.cap(t);
  },
});

},
power: (kit, W) => {
kit.scene('power', {
  init(kit) {
    W.ground(kit);
    this.phone = W.phone(kit, [W.ui.powers()]);
    W.chapter(kit, 'Join', 'Your phone');
    this.tap = W.tap(kit, this.phone.layers[0].querySelector('[data-v=p-france]'), 1.7);
    this.cap = W.captions(kit, [[0, 3.5, 'Tap your power']]);
  },
  render(t) { this.phone.show(t, [[0, 0]]); this.tap(t); this.cap(t); },
});

},
seat: (kit, W) => {
kit.scene('seat', {
  init(kit) {
    W.ground(kit);
    this.phone = W.phone(kit, [W.ui.seat('turn', { austria: -1, germany: -1, italy: -1, russia: -1, turkey: -1 })]);
    W.chapter(kit, 'Join', 'Your phone');
    const q = v => this.phone.layers[0].querySelector('[data-v=' + v + ']');
    this.card = W.card(kit, q('turn').outerHTML, 2.3);
    this.tap = W.tap(kit, q('enter'), 4.3);
    this.cap = W.captions(kit, [[0, 5, 'This is your seat. It says what to do next.']]);
  },
  render(t) {
    this.phone.show(t, [[0, 0]]);
    W.lift(t, this.phone, this.card, 1.1, 3.3);
    this.tap(t);
    this.cap(t);
  },
});

},
move: (kit, W) => {
kit.scene('move', {
  init(kit) {
    W.ground(kit);
    this.phone = W.phone(kit, [W.ui.orders({}), W.ui.picker('par'), W.ui.orders({ par: 1 })]);
    W.chapter(kit, 'Order', 'Your phone');
    const q = (i, v) => this.phone.layers[i].querySelector('[data-v=' + v + ']');
    this.taps = [W.tap(kit, q(0, 'u-par'), .9), W.tap(kit, q(1, 'c-bur'), 2.9)];
    this.card = W.card(kit, '<ul class="list"><li>' + q(2, 'u-par').outerHTML + '</li></ul>', 2.3);
    this.cap = W.captions(kit, [[0, 6, 'Tap a unit, then where it should go']]);
  },
  render(t) {
    this.phone.show(t, [[0, 0], [1.15, 1], [3.15, 2]]);
    W.lift(t, this.phone, this.card, 4.0);
    this.taps.forEach(f => f(t));
    this.cap(t);
  },
});

},
support: (kit, W) => {
kit.scene('support', {
  init(kit) {
    W.ground(kit);
    this.phone = W.phone(kit, [W.ui.orders({ par: 1 }), W.ui.picker('mar'), W.ui.picker('marWho'), W.ui.picker('marHow'), W.ui.orders({ par: 1, mar: 1 })]);
    W.chapter(kit, 'Order', 'Your phone');
    const q = (i, v) => this.phone.layers[i].querySelector('[data-v=' + v + ']');
    this.taps = [W.tap(kit, q(0, 'u-mar'), .8), W.tap(kit, q(1, 'c-support'), 2.1), W.tap(kit, q(2, 'c-par'), 3.4), W.tap(kit, q(3, 'c-bur'), 4.7)];
    this.card = W.card(kit, '<ul class="list"><li>' + q(4, 'u-mar').outerHTML + '</li><li>' + q(4, 'u-par').outerHTML + '</li></ul>', 2.3);
    this.cap = W.captions(kit, [[0, 5.4, 'Or support another unit’s move'], [5.4, 8, 'Fleets at sea can also convoy']]);
  },
  render(t) {
    this.phone.show(t, [[0, 0], [1.05, 1], [2.35, 2], [3.65, 3], [4.95, 4]]);
    W.lift(t, this.phone, this.card, 5.6);
    this.taps.forEach(f => f(t));
    this.cap(t);
  },
});

},
submit: (kit, W) => {
kit.scene('submit', {
  init(kit) {
    W.ground(kit);
    this.phone = W.phone(kit, [W.ui.orders({ par: 1, mar: 1 }), W.ui.seat('waiting', { france: 1 })]);
    W.chapter(kit, 'Submit', 'Your phone');
    this.tap = W.tap(kit, this.phone.layers[0].querySelector('[data-v=submit]'), 1.6);
    this.card = W.card(kit, this.phone.layers[1].querySelector('[data-v=turn]').outerHTML, 2.3);
    this.cap = W.captions(kit, [[0, 5, 'Brest has no order, so it would hold. Tap Submit']]);
  },
  render(t) {
    this.phone.show(t, [[0, 0], [1.85, 1]]);
    W.lift(t, this.phone, this.card, 2.8);
    this.tap(t);
    this.cap(t);
  },
});

},
change: (kit, W) => {
kit.scene('change', {
  init(kit) {
    W.ground(kit);
    const two = { par: 1, mar: 1 }, all = { par: 1, mar: 1, bre: 1 }, sent = W.ui.seat('waiting', { france: 1 });
    this.phone = W.phone(kit, [sent, W.ui.orders(two, true), W.ui.picker('bre'), W.ui.orders(all), sent]);
    W.chapter(kit, 'Submit', 'Your phone');
    const q = (i, v) => this.phone.layers[i].querySelector('[data-v=' + v + ']');
    this.taps = [W.tap(kit, q(0, 'change'), .8), W.tap(kit, q(1, 'u-bre'), 1.9), W.tap(kit, q(2, 'c-mao'), 3.1), W.tap(kit, q(3, 'submit'), 6.7)];
    this.card = W.card(kit, '<div class="stack"><ul class="list"><li>' + q(3, 'u-bre').outerHTML + '</li></ul>' + q(3, 'bar').outerHTML + '</div>', 2.0);
    this.cap = W.captions(kit, [[0, 6.1, 'Change an order and you’re no longer submitted'], [6.1, 8, 'So submit again']]);
  },
  render(t) {
    this.phone.show(t, [[0, 0], [1.05, 1], [2.15, 2], [3.35, 3], [6.95, 4]]);
    W.lift(t, this.phone, this.card, 3.9, 5.8);
    this.taps.forEach(f => f(t));
    this.cap(t);
  },
});

},
waiting: (kit, W) => {
// France has just submitted; the others follow one at a time
const AT = { france: -1, england: 1.7, turkey: 2.15, italy: 2.6, germany: 3.05, austria: 3.5, russia: 3.95 };
kit.scene('waiting', {
  init(kit) {
    W.ground(kit);
    const all = Object.fromEntries(Object.keys(AT).map(p => [p, 1]));
    this.phone = W.phone(kit, [W.ui.seat('waiting', { france: 1 }), W.ui.seat('all', all)]);
    W.chapter(kit, 'Submit', 'Your phone');
    this.card = W.card(kit, '<div class="stack"><h2>Who has submitted</h2>' + W.ui.statusList({ france: 1 }) + '</div>', 1.95);
    this.rows = [this.phone.layers[0], this.card.el].map(root => Object.keys(AT).map(p => ({ at: AT[p], el: root.querySelector('[data-v=row-' + p + '] .seat-status__state') })));
    this.cap = W.captions(kit, [[0, 6.5, 'The table sees who has submitted, never what']]);
  },
  render(t) {
    this.phone.show(t, [[0, 0], [4.2, 1]]);
    this.rows.forEach(list => list.forEach(r => { r.el.innerHTML = W.ui.state(t >= r.at ? 1 : 0); }));
    W.lift(t, this.phone, this.card, 1.0, 4.5);
    this.cap(t);
  },
});

},
reveal: (kit, W) => {
kit.scene('reveal', {
  init(kit) {
    W.ground(kit);
    const all = { austria: 1, england: 1, france: 1, germany: 1, italy: 1, russia: 1, turkey: 1 };
    this.phone = W.phone(kit, [W.ui.host(all, true), W.ui.confirm()]);
    W.chapter(kit, 'Reveal', 'The host’s phone');
    this.taps = [W.tap(kit, this.phone.layers[0].querySelector('[data-v=review]'), 1.7), W.tap(kit, this.phone.layers[1].querySelector('[data-v=confirm]'), 4.9)];
    this.card = W.card(kit, '<div class="stack">' + this.phone.layers[1].querySelector('.stack').innerHTML + '</div>', 2.2);
    this.cap = W.captions(kit, [[0, 6, 'The host reveals when the table is ready']]);
  },
  render(t) {
    this.phone.show(t, [[0, 0], [1.95, 1]]);
    W.lift(t, this.phone, this.card, 2.4, 4.2);
    this.taps.forEach(f => f(t));
    this.cap(t);
  },
});

},
results: (kit, W) => {
const { eio, seg } = kit;
kit.scene('results', {
  init(kit) {
    W.ground(kit);
    this.phone = W.phone(kit, [W.ui.results()]);
    W.chapter(kit, 'Reveal', 'Your phone');
    const q = s => this.phone.layers[0].querySelector(s);
    this.results = q('[data-v=results]');
    this.others = q('[data-v=others]');
    this.germany = q('[data-v=others] .power-badge--germany').closest('section');
    this.tap = W.tap(kit, this.others.firstChild, 4.2);
    // your own results first, then, once the others are open, the one that bounced
    this.mine = W.card(kit, '<div class="stack"><h2>Results: Spring 1901 · Movement</h2>' + W.ui.group('france') + '<details class="fold fold--box">' + W.ui.others + '</details></div>', 1.65);
    this.theirs = W.card(kit, W.ui.group('germany'), 2.0);
    this.tags = [...this.mine.el.querySelectorAll('[data-v=tag]')];
    this.cap = W.captions(kit, [[0, 3.7, 'Every phone shows what happened'], [3.7, 8.5, 'Tap to read the other powers']]);
  },
  render(t) {
    this.phone.show(t, [[0, 0]]);
    this.others.open = t >= 4.35;
    const page = this.phone.layers[0], down = eio(seg(t, 4.7, 5.5));
    if (down) W.scroll(page, this.germany, down, this.results);
    else W.scroll(page, this.results, eio(seg(t, .1, .9)));
    const own = t < 5.5;
    (own ? this.theirs : this.mine).set(0);
    W.lift(t, this.phone, own ? this.mine : this.theirs, own ? 1.0 : 5.9, own ? 3.4 : undefined);
    this.tags.forEach((el, i) => { el.style.opacity = W.ramp(t, 1.6 + i * .45, .2); });
    this.tap(t);
    this.cap(t);
  },
});

},
board: (kit, W) => {
const { seg, eio, lerp } = kit;
const COL = TBPieces.colors;
const ARMY = TBPieces.army.body;
const FLEET = TBPieces.fleet.body;
// the board: the map's shapes in pale colors
const shape = (id, fill, width, d) => '<path ' + id + 'fill="' + fill + '" stroke="#22262b" stroke-width="' + width + '" stroke-linejoin="round" fill-rule="evenodd" d="' + d + '"/>';
const FILL = { s: '#a7c4d4', l: '#dde8ee', i: '#c4cfd6' };
W.MAP = '<rect x="0" y="0" width="1000" height="937.5" fill="#a7c4d4"/>' + shape('', '#eef3f6', '0.3', TBMapData.neutral) +
  TBMapData.areas.map(([id, kind, d]) => shape('data-a=' + id + ' ', FILL[kind], kind === 's' ? '0.4' : '0.6', d)).join('');
W.UNITS = TBMapData.positions;
kit.scene('board', {
  init(kit) {
    W.ground(kit, '#8a6446');
    const planks = '<div class="kit-plank"></div>'.repeat(4);
    const board = kit.h('<div class="kit-board">' +
      '<svg width="1572" height="844" viewBox="0 0 1000 537" preserveAspectRatio="xMidYMid slice">' + W.MAP + '<g class="board-pieces"></g></svg></div>');
    kit.stage.append(kit.h('<div>' + planks + '</div>'), board);
    this.svg = board.querySelector('svg');
    const layer = board.querySelector('.board-pieces'), NS = 'http://www.w3.org/2000/svg';
    let n = 0;
    this.pieces = W.turn.map(([power, type, from, ordered, result]) => {
      const to = result ? '' : ordered;   // a bounced or supporting unit stays where it stood
      const g = document.createElementNS(NS, 'g');
      g.innerHTML = '<ellipse rx="14" ry="14" fill="#22262b" opacity=".35"/><g><circle r="14" fill="' + COL[power] + '" stroke="#fff" stroke-width="1.8"/><path fill="#fff" transform="' +
        (type === 'A' ? 'translate(-8,-10.9) scale(.7)' : 'translate(-10.4,-7.4) scale(.65)') + '" d="' + (type === 'A' ? ARMY : FLEET) + '"/></g>';
      layer.append(g);
      const moveAt = to ? (power === 'france' ? (from === 'par' ? 1.3 : 2.3) : 3.2 + (n++ % 5) * .12) : 0;
      return { g, shadow: g.children[0], body: g.children[1], a: W.UNITS[from], b: to ? W.UNITS[to] : null, at: moveAt };
    });
    this.cap = W.captions(kit, [[0, 5.5, 'Now move the pieces on your real board to match']]);
  },
  render(t) {
    // the view closes on the west, where France is
    const p = eio(seg(t, 0, 1.2));
    this.svg.setAttribute('viewBox', [lerp(0, 30, p), lerp(190, 318, p), lerp(1000, 640, p), lerp(537, 344, p)].map(v => v.toFixed(1)).join(' '));
    for (const m of this.pieces) {
      let [x, y] = m.a, lift = 0;
      if (m.b) {
        const k = eio(seg(t, m.at, m.at + .8));
        x = lerp(m.a[0], m.b[0], k); y = lerp(m.a[1], m.b[1], k);
        lift = seg(t, m.at - .3, m.at) * (1 - seg(t, m.at + .8, m.at + 1.05));
      }
      m.g.setAttribute('transform', 'translate(' + x.toFixed(1) + ' ' + y.toFixed(1) + ')');
      m.shadow.setAttribute('transform', 'translate(' + (2 + 7 * lift) + ' ' + (2.5 + 9 * lift) + ')');
      m.body.setAttribute('transform', 'translate(0 ' + (-5 * lift) + ') scale(' + (1 + .28 * lift) + ')');
    }
    this.cap(t);
  },
});

},
});

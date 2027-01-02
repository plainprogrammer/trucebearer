// SPDX-License-Identifier: AGPL-3.0-or-later
// (C) 2026 James Thompson. License text: /assets/js/LICENSE.txt
// The app's screens, rebuilt by hand from web/app/views with the same elements, classes and words (docs/page.md, "The demo").
// The five glyphs in GL are from Tabler Icons: TABLER-LICENSE.txt.
TBFilm.screens = W => {
const POW = { austria: 'Austria', england: 'England', france: 'France', germany: 'Germany', italy: 'Italy', russia: 'Russia', turkey: 'Turkey' };
const IDS = Object.keys(POW);
const ICON = Object.fromEntries(['army', 'fleet'].map(type => [type, '<path fill="currentColor" d="' + TBPieces[type].body + '"/><g fill="#fff">' + TBPieces[type].marks + '</g>']));
const icon = (power, type) => '<svg class="unit-icon unit-icon--' + power + '" viewBox="0 0 32 32" width="32" height="32">' + ICON[type] +
  '<g><rect class="unit-icon__tag-tile" x="20.75" y="20.75" width="10.5" height="10.5" stroke-width="1.5"/><text class="unit-icon__tag-initial mono" x="26" y="28.8" text-anchor="middle" font-size="8">' + POW[power][0] + '</text></g></svg>';
const GL = {
  succeeded: '<path d="M5 12l5 5l10 -10"/>',
  bounced: '<path d="M10 18h4"/><path d="M3 8a9 9 0 0 1 9 9v1l1.428 -4.285a12 12 0 0 1 6.018 -6.938l.554 -.277"/><path d="M15 6h5v5"/>',
  submitted: '<path d="M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0"/><path d="M9 12l2 2l4 -4"/>',
  open: '<path d="M8.56 3.69a9 9 0 0 0 -2.92 1.95"/><path d="M3.69 8.56a9 9 0 0 0 -.69 3.44"/><path d="M3.69 15.44a9 9 0 0 0 1.95 2.92"/><path d="M8.56 20.31a9 9 0 0 0 3.44 .69"/><path d="M15.44 20.31a9 9 0 0 0 2.92 -1.95"/><path d="M20.31 15.44a9 9 0 0 0 .69 -3.44"/><path d="M20.31 8.56a9 9 0 0 0 -1.95 -2.92"/><path d="M15.44 3.69a9 9 0 0 0 -3.44 -.69"/>',
  absent: '<path d="M8.18 8.189a4.01 4.01 0 0 0 2.616 2.627m3.507 -.545a4 4 0 1 0 -5.59 -5.552"/><path d="M6 21v-2a4 4 0 0 1 4 -4h4c.412 0 .81 .062 1.183 .178m2.633 2.618c.12 .38 .184 .785 .184 1.204v2"/><path d="M3 3l18 18"/>'
};
const glyph = n => '<svg class="glyph" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' + GL[n] + '</svg>';
const badge = p => '<span class="power-badge power-badge--' + p + '">' + POW[p] + '</span>';
const NAME = { alb: 'Albania', ank: 'Ankara', apu: 'Apulia', ber: 'Berlin', bla: 'Black Sea', bot: 'Gulf of Bothnia', bre: 'Brest', bud: 'Budapest', bul: 'Bulgaria', bur: 'Burgundy',
  con: 'Constantinople', edi: 'Edinburgh', eng: 'English Channel', gal: 'Galicia', gas: 'Gascony', ion: 'Ionian Sea', kie: 'Kiel', lon: 'London', lvp: 'Liverpool', mao: 'Mid-Atlantic Ocean',
  mar: 'Marseilles', mos: 'Moscow', mun: 'Munich', nap: 'Naples', nth: 'North Sea', nwg: 'Norwegian Sea', par: 'Paris', pic: 'Picardy', pie: 'Piedmont', rom: 'Rome', ser: 'Serbia',
  sev: 'Sevastopol', smy: 'Smyrna', spa: 'Spain', stp: 'St Petersburg', tri: 'Trieste', ukr: 'Ukraine', ven: 'Venice', vie: 'Vienna', war: 'Warsaw', yor: 'Yorkshire' };
// "Paris (PAR)"; a coast follows its province, as in "stp-sc"
const at = where => { const [id, coast] = where.split('-'); return NAME[id] + ' (<span class="mono">' + id.toUpperCase() + '</span>)' + (coast ? ', south coast' : ''); };
const unit = (type, id) => (type === 'A' ? 'Army' : 'Fleet') + ' in ' + at(id);
const TYPE = { A: 'army', F: 'fleet' };

// Spring 1901 as it was revealed, in the app's row order, for the results and the board:
// [power, army or fleet, where it stood, where it was ordered, what happened if not "Succeeded" or "Held"]
W.turn = [
  ['austria', 'A', 'bud', 'ser'], ['austria', 'F', 'tri', 'alb'], ['austria', 'A', 'vie', 'tri'],
  ['england', 'F', 'edi', 'nwg'], ['england', 'F', 'lon', 'nth'], ['england', 'A', 'lvp', 'yor'],
  ['france', 'F', 'bre', 'mao'], ['france', 'A', 'mar', '', 'Given'], ['france', 'A', 'par', 'bur'],
  ['germany', 'A', 'mun', 'bur', 'Bounced'], ['germany', 'A', 'ber'], ['germany', 'F', 'kie'],
  ['italy', 'F', 'nap', 'ion'], ['italy', 'A', 'rom', 'apu'], ['italy', 'A', 'ven'],
  ['russia', 'A', 'mos', 'ukr'], ['russia', 'F', 'sev', 'bla'], ['russia', 'F', 'stp-sc', 'bot'], ['russia', 'A', 'war', 'gal'],
  ['turkey', 'A', 'con', 'bul'], ['turkey', 'A', 'smy', 'con'], ['turkey', 'F', 'ank']];

const header = (title, p) => '<div class="phase-header"><p class="phase-header__title mono">' + title + '</p>' + (p ? badge(p) : '') + '</div>';
const SPRING = 'Spring 1901 · Movement';
const link = (words, data, secondary) => '<a class="button' + (secondary ? ' button--secondary' : '') + '"' + (data ? ' data-v="' + data + '"' : '') + '>' + words + '</a>';

// one phone screen: the layout's header, main, footer and sticky actions. A long page scrolls as a whole; who says "Account" once signed in
const page = (main, actions, long, who = 'Sign in') => '<div class="tb app' + (long ? ' app--scrolls' : '') + '"><header class="app-header"><div class="app-column"><a class="app-header__name">Trucebearer</a><a class="app-header__link">' + who + '</a></div></header>' +
  '<main class="app-main app-column"><div class="stack">' + main + '</div></main>' +
  '<footer class="app-footer"><div class="app-column"><a>About this instance</a></div></footer>' +
  (actions ? '<div class="app-actions"><div class="app-actions__inner app-column">' + actions + '</div></div>' : '') + '</div>';

// a power's state: 1 has submitted, 0 has not, -1 has not joined
const state = s => s > 0 ? glyph('submitted') + 'Submitted' : s < 0 ? glyph('absent') + 'Not joined' : glyph('open') + 'Not submitted';
const statusList = states => '<ul class="seat-status">' + IDS.map(p => '<li class="seat-status__row" data-v="row-' + p + '">' + badge(p) +
  ' <span class="seat-status__state' + (states[p] < 0 ? ' seat-status__absent' : '') + '">' + state(states[p] || 0) + '</span></li>').join('') + '</ul>';

const turnBlock = (heading, line, button) => '<section class="turn-block stack" data-v="turn"><h2>' + heading + '</h2><p>' + line + '</p>' + button + '</section>';
const YOUR_TURN = turnBlock('Your turn to order', 'Order your units, then submit. 0 of 3 ordered.', link('Enter orders', 'enter'));
const change = link('Change orders', 'change', true);
const ASK = {
  turn: YOUR_TURN,
  waiting: turnBlock('Orders submitted', 'Waiting for the others. You can change your orders until the host reveals. <a>See who has submitted.</a>', change),
  all: turnBlock('Everyone has submitted', 'Waiting for the host to reveal.', change)
};
// what lies below the screen's edge and is never scrolled to is left out, here and on the host's page
const seat = (ask, states) => page('<h1>You hold France</h1>' + header(SPRING, 'france') + ASK[ask] + '<h2>Who has submitted</h2>' + statusList(states), '', true);

const row = (p, type, place, order, kind) => '<li class="result-row">' + icon(p, TYPE[type]) + '<span class="result-row__body"><span class="result-row__unit">' + unit(type, place) +
  '</span><span class="result-row__order">' + order + '</span>' + (kind === 'Held' ? '<span class="result-row__note">No order, so it held</span>' : '') + '</span><span class="result-row__tags" data-v="tag"><span class="outcome-tag mono">' +
  ({ Succeeded: glyph('succeeded'), Bounced: glyph('bounced') }[kind] || '') + kind + '</span></span></li>';
const group = p => '<section class="result-group"><h3 class="result-group__title">' + badge(p) + '</h3><ul class="list result-group__rows">' +
  W.turn.filter(r => r[0] === p).map(([, type, from, to, kind = to ? 'Succeeded' : 'Held']) =>
    row(p, type, from, kind === 'Given' ? 'Support ' + at('par') + ' to ' + at('bur') : to ? 'Move to ' + at(to) : 'Hold', kind)).join('') + '</ul></section>';
const others = '<summary><h3>The other powers</h3> <span>6 powers, 19 orders</span></summary>';
const results = () => page('<h1>You hold France</h1>' + header('Fall 1901 · Movement', 'france') + YOUR_TURN +
  '<section class="results stack" data-v="results"><h2>Results: ' + SPRING + '</h2>' + group('france') +
  '<details class="fold fold--box" data-v="others">' + others + '<div class="stack">' + IDS.filter(p => p !== 'france').map(group).join('') + '</div></details></section>' +
  '<h2>Who has submitted</h2>' + statusList({}), '', true);

const ORDER = { par: 'Move to ' + at('bur'), mar: 'Support ' + at('par') + ' to ' + at('bur'), bre: 'Move to ' + at('mao') };
const unitRow = (id, type, order) => '<li><a class="list__row unit-row" data-v="u-' + id + '">' + icon('france', TYPE[type]) + '<span class="unit-row__body"><span class="unit-row__unit">' +
  unit(type, id) + '</span><span class="unit-row__order' + (order ? '' : ' unit-row__order--none') + '">' + (order || 'holds') + '</span></span></a></li>';
const rows = have => '<ul class="list">' + [['bre', 'F'], ['mar', 'A'], ['par', 'A']].map(([id, type]) => unitRow(id, type, have[id] && ORDER[id])).join('') + '</ul>';

const saved = words => '<p class="save-status"><span class="save-status__rest">' + words + '</span></p>';
const submitBar = (n, submitted) => {
  const count = n + ' of 3 ordered', back = link('Back to your seat', '', true);
  return '<div class="submit-bar" data-v="bar">' + saved(submitted ? 'Submitted · ' + count + '. If you change an order, submit again.' : 'Saved, not submitted yet') + (submitted ? back
    : '<div class="submit-bar__actions"><button class="button submit-bar__button" data-v="submit">Submit orders <span class="submit-bar__count">' + count + '</span></button>' + back + '</div>') + '</div>';
};
const orders = (have, submitted) => page('<h1>Your orders</h1>' + header(SPRING, 'france') + '<p>Tap a unit to give it an order, then submit. A unit with no order holds.</p>' +
  '<a class="button button--secondary board-map-link">See the board map</a>' + rows(have), submitBar(Object.keys(have).length, submitted));

const choice = (key, words, note) => '<li><a class="list__row" data-v="c-' + key + '"><span class="picker__choice">' + words + '</span>' + (note ? '<span class="picker__note">' + note + '</span>' : '') + '</a></li>';
const list = choices => '<ul class="list">' + choices.map(c => choice(...c)).join('') + '</ul>';
// one part of a unit's screen: a heading, when it has one, over a list of choices
const part = (choices, heading) => '<div>' + (heading ? '<h2 class="result-group__title">' + heading + '</h2>' : '') + list(choices) + '</div>';
// the first screen of a unit: what it can be told to do, and every place it can go
const first = places => '<div class="confirm__actions">' + link('Hold', '', true) + link('Support', 'c-support', true) + '</div>' +
  part(places.map(id => [id, at(id)]), 'Move to');
const STEPS = {
  par: ['What should it do?', 'par', '', first(['bre', 'bur', 'gas', 'pic'])],
  mar: ['What should it do?', 'mar', '', first(['bur', 'gas', 'pie', 'spa'])],
  marWho: ['Support which unit?', 'mar', 'Support', part([['bre', unit('F', 'bre'), 'France'], ['mun', unit('A', 'mun'), 'Germany'], ['par', unit('A', 'par'), 'France'], ['ven', unit('A', 'ven'), 'Italy']])],
  marHow: ['Support it how?', 'mar', 'Support → ' + unit('A', 'par'), part([['bur', 'Move to ' + at('bur')], ['gas', 'Move to ' + at('gas')]])],
  bre: ['What should it do?', 'bre', '', first(['eng', 'gas', 'mao', 'pic'])]
};
const picker = step => { const [title, id, trail, body] = STEPS[step], type = id === 'bre' ? 'F' : 'A';
  return page('<h1>' + title + '</h1>' + header(SPRING, 'france') + '<div class="picker__draft"><p class="picker__unit">' + icon('france', TYPE[type]) + ' ' + unit(type, id) + '</p>' +
    (trail ? '<p class="picker__trail">' + trail + '</p>' : '') + '</div>' + body,
    saved('Saves when you pick') + link('Back', '', true)); };

const ALREADY = "<p>Already playing this game in another browser or app? Don't join again here. Claim your seat there, then sign in here.</p>";
const tiles = '<ul class="power-tiles">' + IDS.map(p => p === 'england' ? '<li><div class="power-tile power-tile--taken">' + badge(p) + '<span>Taken</span></div></li>'
  : '<li><button class="power-tile" data-v="p-' + p + '">' + badge(p) + '</button></li>').join('') + '</ul>';

// a QR-like picture, deliberately not a working code
const qr = () => { let d = '', s = 7; const n = 29, finder = (x, y) => 'M' + x + ' ' + y + 'h7v7h-7zM' + (x + 1) + ' ' + (y + 1) + 'v5h5v-5zM' + (x + 2) + ' ' + (y + 2) + 'h3v3h-3z';
  for (let y = 0; y < 25; y++) for (let x = 0; x < 25; x++) { s = (s * 73 + 29) % 251; const f = (x < 8 && y < 8) || (x > 16 && y < 8) || (x < 8 && y > 16);
    if (!f && s % 2) d += 'M' + (x + 2) + ' ' + (y + 2) + 'h1v1h-1z'; }
  return '<svg class="qr-card__code" viewBox="0 0 ' + n + ' ' + n + '"><path fill-rule="evenodd" d="' + finder(2, 2) + finder(20, 2) + finder(2, 20) + d + '"/></svg>'; };
const qrCard = '<div class="qr-card" data-v="qr">' + qr() + '<div class="qr-card__caption"><p class="join-code mono">AX4 XM4</p></div><p class="qr-card__link">https://play.example.org/join/AX4XM4</p></div>';

// the host's page: while joining is open it ends with the join code, and once all are in it says so at the top
const joining = '<section class="host-section stack" data-v="host"><h2>Host</h2>' + link('Game history', '', true) + qrCard +
  '<p>Joining is open. Players scan the code or type the join code at <strong>https://play.example.org/join</strong>.</p>' + link('Close joining', '', true) + '</section>';
const host = (states, waiting) => page('<h1>Your game</h1><p><strong>Friday Night</strong></p><p class="text-muted">Started 1 Jan 2027</p>' + header(SPRING) +
  (waiting ? turnBlock('The table is waiting for you', 'No one is left to submit.', link('Review and reveal', 'review')) : '') + link('Your own seat', '', true) +
  '<section class="host-section stack"><h2>Reveal</h2><h3>Who has submitted</h3>' + statusList(states) + link('Reveal orders') + '</section>' +
  (waiting ? '' : joining), '', true, 'Account');

const confirm = '<h1>Reveal ' + SPRING + '?</h1><p>Orders for ' + SPRING + ' are locked and adjudicated. Until the next reveal, you can reopen this phase to correct it.</p><p>Every power has submitted.</p>' +
  '<div class="confirm__actions"><button class="button" data-v="confirm">Reveal orders</button>' + link('Back', '', true) + '</div>';

W.ui = {
  statusList, state, group, others, host, seat, orders, picker, results,
  join: code => page('<h1>Join a game</h1>' + ALREADY + '<div class="stack"><div class="field"><label class="field__label">Game code</label><div class="control mono" data-v="code">' + code + '</div></div><button class="button" data-v="join">Join</button></div>'),
  powers: () => page('<h1>Pick a power</h1>' + ALREADY + '<div class="stack">' + tiles + '</div>'),
  confirm: () => page(confirm, '', false, 'Account')
};
};

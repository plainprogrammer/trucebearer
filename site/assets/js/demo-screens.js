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
  info: '<path d="M3 12a9 9 0 1 0 18 0a9 9 0 0 0 -18 0"/><path d="M12 9h.01"/><path d="M11 12h1v4h1"/>'
};
const glyph = n => '<svg class="glyph" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' + GL[n] + '</svg>';
const badge = p => '<span class="power-badge power-badge--' + p + '">' + POW[p] + '</span>';
const prov = (name, ab) => name + ' (<span class="mono">' + ab + '</span>)';
const PAR = prov('Paris', 'PAR'), BUR = prov('Burgundy', 'BUR'), MAR = prov('Marseilles', 'MAR'), BRE = prov('Brest', 'BRE'), MAO = prov('Mid-Atlantic Ocean', 'MAO');
const header = (title, p) => '<div class="phase-header"><p class="phase-header__title mono">' + title + '</p>' + (p ? badge(p) : '') + '</div>';
const SPRING = 'Spring 1901 · Movement';

// one phone screen: the layout's header, main, footer and sticky actions
const page = (main, actions, scroll) => '<div class="tb app"><header class="app-header"><div class="app-column"><a class="app-header__name">Trucebearer</a><a class="app-header__link">Sign in</a></div></header>' +
  '<main class="app-main app-column"><div class="stack"' + (scroll ? ' data-v="scroll"' : '') + '>' + main + '</div></main>' +
  '<footer class="app-footer"><div class="app-column"><a>About this instance</a></div></footer>' +
  (actions ? '<div class="app-actions"><div class="app-actions__inner app-column">' + actions + '</div></div>' : '') + '</div>';

const statusList = states => '<ul class="seat-status">' + IDS.map(p => '<li class="seat-status__row" data-v="row-' + p + '">' + badge(p) +
  ' <span class="seat-status__state">' + (states[p] ? glyph('submitted') + 'Submitted' : glyph('open') + 'Not submitted') + '</span></li>').join('') + '</ul>';

const unitRow = (key, type, place, order) => '<li><a class="list__row unit-row" data-v="u-' + key + '">' + icon('france', type) + '<span class="unit-row__body"><span class="unit-row__unit">' +
  (type === 'army' ? 'Army' : 'Fleet') + ' in ' + place + '</span><span class="unit-row__order' + (order ? '' : ' unit-row__order--none') + '">' + (order || 'holds') + '</span></span></a></li>';
const ORDER = { par: 'Move to ' + BUR, mar: 'Support ' + PAR + ' to ' + BUR, bre: 'Move to ' + MAO };
const rows = have => '<ul class="list">' + unitRow('bre', 'fleet', BRE, have.bre && ORDER.bre) + unitRow('mar', 'army', MAR, have.mar && ORDER.mar) + unitRow('par', 'army', PAR, have.par && ORDER.par) + '</ul>';

const submitBar = (n, submitted) => '<div class="submit-bar" data-v="bar"><p class="save-status"><span class="save-status__rest">Saved</span></p>' + (submitted
  ? '<p class="submit-bar__state" data-v="state">Submitted · ' + n + ' of 3 ordered</p><a class="button button--secondary">Back to your seat</a>'
  : '<p class="submit-bar__state" data-v="state">Not submitted</p><div class="submit-bar__actions"><button class="button submit-bar__button" data-v="submit">Submit orders <span class="submit-bar__count">' + n + ' of 3 ordered</span></button><a class="button button--secondary">Back to your seat</a></div>') + '</div>';

const ordersBody = (have, banner) => (banner ? '<p class="banner banner--info">' + glyph('info') + 'Submitted.</p>' : '') + '<h1>Your orders</h1>' + header(SPRING, 'france') +
  '<p>Tap a unit to give it an order. A unit with no order holds.</p>' + rows(have);

const choice = (key, words, note) => '<li><a class="list__row" data-v="c-' + key + '"><span class="picker__choice">' + words + '</span>' + (note ? '<span class="picker__note">' + note + '</span>' : '') + '</a></li>';
const UNIT = { par: ['army', PAR], mar: ['army', MAR], bre: ['fleet', BRE] };
const STEPS = {
  parAct: ['What should it do?', 'par', '', [['hold', 'Hold'], ['move', 'Move'], ['support', 'Support']]],
  parWhere: ['Move where?', 'par', 'Move', [['bre', BRE], ['bur', BUR], ['gas', prov('Gascony', 'GAS')], ['pic', prov('Picardy', 'PIC')]]],
  marAct: ['What should it do?', 'mar', '', [['hold', 'Hold'], ['move', 'Move'], ['support', 'Support']]],
  marWho: ['Support which unit?', 'mar', 'Support', [['bre', 'Fleet in ' + BRE, 'France'], ['mun', 'Army in ' + prov('Munich', 'MUN'), 'Germany'], ['par', 'Army in ' + PAR, 'France'], ['ven', 'Army in ' + prov('Venice', 'VEN'), 'Italy']]],
  marHow: ['Support it how?', 'mar', 'Support → Army in ' + PAR, [['bur', 'Move to ' + BUR], ['gas', 'Move to ' + prov('Gascony', 'GAS')]]],
  breAct: ['What should it do?', 'bre', '', [['hold', 'Hold'], ['move', 'Move'], ['support', 'Support']]],
  breWhere: ['Move where?', 'bre', 'Move', [['eng', prov('English Channel', 'ENG')], ['gas', prov('Gascony', 'GAS')], ['mao', MAO], ['pic', prov('Picardy', 'PIC')]]]
};
const pickerBody = id => { const [title, u, trail, list] = STEPS[id]; return '<h1>' + title + '</h1>' + header(SPRING, 'france') +
  '<div class="picker__draft"><p class="picker__unit">' + icon('france', UNIT[u][0]) + ' ' + (UNIT[u][0] === 'army' ? 'Army' : 'Fleet') + ' in ' + UNIT[u][1] + '</p>' + (trail ? '<p class="picker__trail">' + trail + '</p>' : '') + '</div>' +
  '<ul class="list">' + list.map(c => choice(c[0], c[1], c[2])).join('') + '</ul>'; };
const pickerBar = '<p class="save-status"><span class="save-status__rest">Saves when you pick</span></p><a class="button button--secondary">Back</a>';

const tile = (p, taken) => taken ? '<li><div class="power-tile power-tile--taken">' + badge(p) + '<span>Taken</span></div></li>'
  : '<li><button class="power-tile" data-v="p-' + p + '">' + badge(p) + '</button></li>';
const tiles = '<ul class="power-tiles">' + IDS.map(p => tile(p, p === 'england')).join('') + '</ul>';

// a QR-like picture, deliberately not a working code
const qr = () => { let d = '', s = 7; const n = 29, finder = (x, y) => 'M' + x + ' ' + y + 'h7v7h-7zM' + (x + 1) + ' ' + (y + 1) + 'v5h5v-5zM' + (x + 2) + ' ' + (y + 2) + 'h3v3h-3z';
  for (let y = 0; y < 25; y++) for (let x = 0; x < 25; x++) { s = (s * 73 + 29) % 251; const f = (x < 8 && y < 8) || (x > 16 && y < 8) || (x < 8 && y > 16);
    if (!f && s % 2) d += 'M' + (x + 2) + ' ' + (y + 2) + 'h1v1h-1z'; }
  return '<svg class="qr-card__code" viewBox="0 0 ' + n + ' ' + n + '"><path fill-rule="evenodd" d="' + finder(2, 2) + finder(20, 2) + finder(2, 20) + d + '"/></svg>'; };
const qrCard = '<div class="qr-card" data-v="qr">' + qr() + '<div class="qr-card__caption"><p class="join-code mono">AX4 XM4</p></div><p class="qr-card__link">https://play.example.org/join/AX4XM4</p></div>';

const row = (p, type, place, order, kind, note) => '<li class="result-row">' + icon(p, type) + '<span class="result-row__body"><span class="result-row__unit">' + (type === 'army' ? 'Army' : 'Fleet') + ' in ' + place +
  '</span><span class="result-row__order">' + order + '</span>' + (note ? '<span class="result-row__note">' + note + '</span>' : '') + '</span><span class="result-row__tags" data-v="tag"><span class="outcome-tag mono">' +
  ({ Succeeded: glyph('succeeded'), Bounced: glyph('bounced') }[kind] || '') + kind + '</span></span></li>';
const group = (p, body) => '<section class="result-group"><h3 class="result-group__title">' + badge(p) + '</h3><ul class="list result-group__rows">' + body + '</ul></section>';
const to = (n, a) => 'Move to ' + prov(n, a);
const france = group('france', row('france', 'fleet', BRE, 'Move to ' + MAO, 'Succeeded') + row('france', 'army', MAR, 'Support ' + PAR + ' to ' + BUR, 'Given') + row('france', 'army', PAR, 'Move to ' + BUR, 'Succeeded'));
const germany = group('germany', row('germany', 'army', prov('Munich', 'MUN'), 'Move to ' + BUR, 'Bounced') +
  row('germany', 'army', prov('Berlin', 'BER'), 'Hold', 'Held', 'No order, so it held') + row('germany', 'fleet', prov('Kiel', 'KIE'), 'Hold', 'Held', 'No order, so it held'));
const austria = group('austria', row('austria', 'army', prov('Budapest', 'BUD'), to('Serbia', 'SER'), 'Succeeded') + row('austria', 'fleet', prov('Trieste', 'TRI'), to('Albania', 'ALB'), 'Succeeded') + row('austria', 'army', prov('Vienna', 'VIE'), to('Trieste', 'TRI'), 'Succeeded'));
const england = group('england', row('england', 'fleet', prov('Edinburgh', 'EDI'), to('Norwegian Sea', 'NWG'), 'Succeeded') + row('england', 'fleet', prov('London', 'LON'), to('North Sea', 'NTH'), 'Succeeded') + row('england', 'army', prov('Liverpool', 'LVP'), to('Yorkshire', 'YOR'), 'Succeeded'));

const NONE = {};
W.ui = {
  icon, badge, glyph, statusList, rows, submitBar, tiles, qrCard, header, france, germany, pickerBody, ordersBody,
  seat: (states = NONE, ordered = 0) => page('<h1>You hold France</h1>' + header(SPRING, 'france') + '<p>' + ordered + ' of 3 units ordered.</p>' +
    '<a class="button" data-v="enter">Enter orders</a><p data-v="keep">Keep this page. The host reveals each phase when the table is ready.</p><h2>Who has submitted</h2>' + statusList(states) +
    '<section class="board-check stack"><h2>Check the board</h2><p>This is where France\'s pieces stand in the app for ' + SPRING + '. Compare it with the table.</p></section>', '', true),
  join: code => page('<h1>Join a game</h1><div class="field"><label class="field__label">Game code</label><div class="control mono" data-v="code">' + code + '</div></div><button class="button" data-v="join">Join</button>'),
  powers: () => page('<h1>Pick a power</h1>' + tiles),
  hostQr: () => page('<h1>Your game</h1>' + header(SPRING) + '<section class="host-section stack"><h2>Host</h2>' + qrCard +
    '<p>Joining is open. Players scan the code or type the join code at <strong>https://play.example.org/join</strong>.</p><a class="button button--secondary">Close joining</a></section>'),
  orders: (have, submitted, banner) => page(ordersBody(have, banner), submitBar(Object.keys(have).length, submitted)),
  picker: id => page(pickerBody(id), pickerBar),
  host: states => page('<h1>Your game</h1>' + header(SPRING) + '<section class="host-section stack"><h2>Host</h2><h3>Who has submitted</h3>' + statusList(states) +
    '<a class="button" data-v="reveal">Reveal orders</a><a class="button button--secondary">Edit the board</a></section>'),
  confirm: () => page('<h1>Reveal ' + SPRING + '?</h1><p>Orders for ' + SPRING + ' are locked and adjudicated. Until the next reveal, you can reopen this phase to correct it.</p><p>Every power has submitted.</p>' +
    '<div class="confirm__actions"><button class="button" data-v="confirm">Reveal orders</button><a class="button button--secondary">Back</a></div>'),
  results: () => page('<h1>You hold France</h1>' + header('Fall 1901 · Movement', 'france') + '<section class="results stack"><h2>Results: ' + SPRING + '</h2><a class="button button--secondary">Skip to orders</a>' +
    austria + england + france + germany + '</section>', '', true)
};
};

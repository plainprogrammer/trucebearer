# Feature 381: A reference map of the board

**Type:** architectural
**Status:** Approved
**Version:** 1.0.1
**Created:** 2026-12-28
**Last Updated:** 2026-12-28
**Branch:** `web/381-reference-map`

---

## Problem Statement

A player who steps away from the table to think, or checks a move on their phone, has only text to tell them where the pieces stand. A picture of the current board, reached from the order screen, lets them check the position without walking back to the table. The decisions this builds on are in `docs/architecture.md`, "Reference map", and are not reopened here. Two of its sentences are being corrected in a root pull request, and this spec is written to the corrected rules: a step-in does not change the fingerprint, and the image's text alternative points to the board written in words on the map page.

## Goals

- A seat opens a picture of the board from the order screen and gets back to its orders with every saved order still there.
- The map page, when it is drawn, always shows the current board: never one an earlier position, drawing or base map left behind.
- The picture is made from the position alone, which holds no order and is public (`web/docs/behavior/board.md`, "Board drift flags"), and only a seat of the game can fetch it.

## Non-Goals

- No orders on the map, not even the seat's own; no tapping, no pan or zoom controls of the app's own (#187, #389).
- No Geometric style and no choice of style.
- No JavaScript, no new gem, nothing new in the native shells.
- No new live message: a board edit does not refresh a map page that is already open.
- No link from the seat page or from a stepped-in order screen, so the final board of an ended game is reached only by its address. A link from an ended game's seat page is a follow-up Issue, filed when the pull request is drafted.

## Users and Context

**Primary users:** a player entering orders on a phone, away from the board or unsure of it.
**Secondary users:** a host who holds a seat, as that seat.
**Usage context:** during an open phase, between picks. The player pinches to zoom.
**User mental model:** "the map", in the colors of the powers, laid out like the board on the table.

## User Stories

### Story 1: Look at the board while ordering

**As a** seat
**I want** to open the board from my order screen and come back
**So that** I can check the position without losing my orders

**Acceptance criteria:**

- [ ] **AC-1.1** Given a seat's own order screen for an open phase (with orders to give or none) When it is drawn Then it holds one link to the map page, in the page body above the unit rows and outside the action area.
- [ ] **AC-1.2** Given a seat on the map page of a game with an open phase When it follows "Back to your orders" Then it is on that phase's order screen, and each order saved before is still shown.
- [ ] **AC-1.3** Given the map page at a 390-pixel width When it is laid out Then the image spans the page's column, nothing scrolls sideways, every link and control is at least 44 pixels high, and the viewport allows pinch zoom.
- [ ] **AC-1.4** Given a stepped-in order screen When it is drawn Then it holds no link to the map.

### Story 2: See the right board

**As a** seat
**I want** the map to show the board as the app holds it
**So that** I can trust it instead of walking to the table

**Acceptance criteria:**

- [ ] **AC-2.1** Given an open movement phase When the image is drawn Then every unit of the position stands at its province's (or coast's) unit anchor in its power's color with its initial, and every supply center shows its owner or the unowned look.
- [ ] **AC-2.2** Given an open retreat phase with a dislodged unit (a coast fleet included) When the image is drawn Then the dislodged unit is drawn inside the dashed dislodged mark, offset so that its box does not intersect the box of the unit now standing in that province, and the page's legend explains the mark.
- [ ] **AC-2.3** Given an open adjustment phase after a fall in which a center changed hands When the image is drawn Then the center shows its new owner.
- [ ] **AC-2.4** Given a game ended by a solo victory or a draw (a draw declared in a retreat phase included) When the map page is opened Then it says "Final board", draws no dislodged unit, shows for each power the units and supply centers the final standings count, and its way back is "Back to your seat".
- [ ] **AC-2.5** Given a retired game whose latest phase was never revealed (a reopened phase included) When the map page is opened Then it says "Final board" and shows that phase's board.
- [ ] **AC-2.6** Given a board with owned and unowned centers When the image's own address is opened in a browser Then each computed color is the intended one: an owned center's province is the pale form of its owner's color, every other province keeps the base map's land color, and each unit's silhouette, outline, tag tile and initial and each roundel's disk, edge and center take their colors from the tokens.
- [ ] **AC-2.7** Given the map of an open spring retreat phase already drawn and cached When the host declares a draw Then the map page names a different image address, and that image has no dislodged unit.

### Story 3: Never an old board

**As a** seat
**I want** a changed board to show as changed
**So that** a cached picture never misleads me

**Acceptance criteria:**

- [ ] **AC-3.1** Given a map already drawn and cached When the host reveals the phase Then the map page names a new image address and that image shows the adjudicated board.
- [ ] **AC-3.2** Given a revealed phase whose next board was drawn and cached When the host reopens it Then the map page names the address of the reopened phase's board and the image shows that board.
- [ ] **AC-3.3** Given a cached map When the host moves, adds or removes a unit, or changes a supply center's owner Then the map page names a new address and the image shows the edit.
- [ ] **AC-3.4** Given a cached map When the host steps into a seat and saves orders for it Then the address and the image are unchanged, byte for byte, because a step-in changes no piece on the board.
- [ ] **AC-3.5** Given a cached map When the content of any file in the drawing version's list differs (a new release) Then the address differs and the image is drawn again.
- [ ] **AC-3.6** Given an image address that is not the current one, well formed or not (a page left open) When a seat of the game requests it Then it is redirected to the current address, and neither the cache nor the drawing is asked for the old one.
- [ ] **AC-3.7** Given a cache that raises on read or on write When a seat requests the current image Then it gets the drawn board with the same headers, and one warning with the exception's class is logged.
- [ ] **AC-3.8** Given the same board requested twice When the second request arrives Then the drawing code is not run again.
- [ ] **AC-3.9** Given a position that changes while a request is being answered When the image is cached Then the board cached under a fingerprint is the board that fingerprint was made from.

### Story 4: Nothing secret, nothing for strangers

**As a** player
**I want** the map to hold only what the whole table may see
**So that** my orders stay mine

**Acceptance criteria:**

- [ ] **AC-4.1** Given any two seats of a game, with any orders saved or submitted by any seat When each requests the current image Then the bytes are identical, and identical to the image before anyone ordered.
- [ ] **AC-4.2** Given a request with no right to the seat page (no cookie, a bad cookie, a reissued seat's old cookie, another game's cookie, a host with no seat, an unknown game), with any `Accept` header When it asks for the map page or the image, current address or not Then it gets the stranger response, the same for a game that exists and one that does not, and nothing is drawn or read from the cache.
- [ ] **AC-4.3** Given a browser signed in as the host that holds another seat's cookie When it asks for the map page or the image Then it is answered as the seat page answers it (sent to the step-in confirmation, the foreign cookie deleted).
- [ ] **AC-4.4** Given a seat's request for the current image When it is answered Then the response is `image/svg+xml` whose `Cache-Control` holds exactly the directives `private`, `max-age=31536000` and `immutable`, and the map page's holds `no-store`.
- [ ] **AC-4.5** Given any image When its text is read Then it holds no game id, game name, phase title, seat, account or order.

### Story 5: Readable without seeing the picture or telling colors apart

**As a** player who cannot see the image, or cannot tell some power colors apart
**I want** the same board in words
**So that** the map tells me what it tells everyone

**Acceptance criteria:**

- [ ] **AC-5.1** Given the map page When it is drawn Then the image has a text alternative that names the phase (or the final board) and says the same board is written below.
- [ ] **AC-5.2** Given the map page When the "The board in words" section is opened Then it lists, for each power, its units (type, full name, abbreviation, coast, "dislodged") and its supply centers, and then the centers nobody owns; it works without JavaScript.
- [ ] **AC-5.3** Given the map page When it is drawn Then its legend shows the seven power badges and explains the supply-center mark.

## Functional Requirements

### FR-1: The map page

**Must:**
- Hold, in this order: the heading "Board map"; the phase header of the open phase (or the line "Final board"); the image; the legend; the closed section "The board in words"; and the way back in the action area.
- Subscribe to the results refresh as the seat page does, so a reveal, a reopening or a draw redraws an open map page (a retired game draws no stream).
- Carry `Cache-Control: no-store` and the Turbo no-cache tag, so Back never shows an old board.
- Draw the step-in bar when the seat page would.

**Must not:**
- Show the seat's orders, submitted state or count.
- Need JavaScript.

### FR-2: The drawing

**Must:**
- Leave the copied base map file unchanged and compose the image from it: each owned center's province gets its tint as a `style` on the area's own path (a presentation attribute would lose to the map's embedded rule), and centers, units and dislodged units are appended after the labels.
- Draw every unit with `unit_icon` and every supply center with `supply_center_icon`, the only way to draw them (`docs/architecture.md`, "Units"), and color their classes with a `<style>` in the image, from the color tokens. A standalone image gets no page stylesheet.
- Draw units and centers at the sizes the anchors are made for (a 20-point icon and a 12-point marker at five times a 390-point-wide board: 10.3 and 6.2 units of the map's view box). The helpers take whole sizes and return an `svg` with no place, so the drawing asks for a unit at 20 (which gives the small-size drawing) and a center at 12, and places and scales each in a group around it. A unit's power-initial tag is set in the system monospace, because an image cannot load the web font.
- Give every unit silhouette a thin white outline, painted behind its fill, which keeps it clear of tints and sea.
- Tint an owned center's province with 20 parts of the owner's color to 80 of the map's land color. A spec computes that the labels' Iron is at least 4.5:1 on every tint, each power color at least 3:1 on its own tint and at least 4.5:1 against the white outline.
- Draw a dislodged unit 12 view-box units left and 7 down from the unit anchor of the unit now standing in its province (its own anchor when none stands there), inside a dashed ring in the danger color, over everything else.
- Mark each drawn unit and center with its province, power and type, so a test can read the board from the image.

**Must not:**
- Use `url(`, opacity, filters or blend modes, or any script, external reference or web font.
- Draw orders, standoff marks or anything the position does not hold.

### FR-3: Which board

**Must:**
- Draw the open phase's position when a phase is open for play.
- Draw, for a game ended by play, the position the final standings are counted from, read through one `Game` method that the standings also use.
- Draw, for a game retired before it ended, the position of its unrevealed phase: it is the board that was open for play, it holds no order, and the board is public.
- Give a game ended by play a board with no dislodged units, matching the standings: they are taken out of the position itself, before anything is made from it. A retreat phase's own board, open or retired, keeps them.
- Make the fingerprint, the cache key, the drawing and the words from one position object per request, and draw nothing that object does not hold. So two different pictures can never share an address: a draw declared in a retreat phase can keep the stored position byte for byte, and only the taken-out dislodged units tell its board from the open phase's.

### FR-4: Address, cache and access

**Must:**
- Name the image by the full SHA-256, in hex, of the position drawn and of the drawing version. The route takes any single path segment ending in `.svg`; the controller compares it with the current fingerprint. A path without `.svg` is an unknown route, the same for everyone.
- Make the drawing version a digest of every file the drawing is made from: the drawing code, `IconHelper`, `PowerBadgeHelper`, `Gemfile.lock` (the engine's version), the base map, the anchors, the three icon drawings and the token file. The drawing reads its data files only through that one list, so none can be left out. It is computed once per boot (on each use in development, where code reloads). A constant bumped by hand was rejected: a forgotten bump serves an old board from phones for a year, and no test can see it.
- Keep the drawing in the app's cache under the fingerprint, with no expiry (the cache's size limit ages entries out). Two games with the same board share an entry, which is safe because the image holds nothing of any game.
- Serve only the current board's address. Any other from a permitted seat is a 303 to the current one with `Cache-Control: no-store`.
- Check the page and the image with `require_seat`, the seat page's rule, so the two cannot drift.
- Draw without the cache when the cache raises on read or write, and log one warning with the exception's class only. An error in the drawing itself is not caught.

**Must not:**
- Put anything tied to a seat, an account, an order or a game in the cache.
- Read the cache under a fingerprint taken from the request.

### FR-5: The copies

**Must:**
- Keep byte-for-byte copies of the Realistic base map and its anchors in `web/app/assets/images/map/`, with a spec that fails when a copy differs from `assets/map/`, and one that fails when app code reads that folder.
- Credit the copies in `web/NOTICE` (CC BY-SA 4.0).

### FR-6: Documents, in this pull request

**Must:**
- Rewrite `web/AGENTS.md`, "Scope for phase one", which says no rendered map is built.
- Fold the lasting rules into `web/docs/`: `behavior/board.md` (the map), `behavior/orders.md` (the link), `behavior/secrecy.md` (the two routes; that the map shows the whole position, other powers' centers, the host's edits of the open phase and a retired game's board included), `behavior/phase-lifecycle.md` (a retired game still has its map), `behavior/live-updates.md` (the map page subscribes), and `design-system.md` (the map's copies, tints, outline and dislodged mark; the one image the app uses; the new components, in the catalog and on `/styleguide`).
- Classify both routes in the secrecy table (no order; the image's sweep path computes the current fingerprint when the sweep runs) and the native-pages table (the page a push, the image not a page).
- Add the CHANGELOG line, delete this spec and its plan, and show the screens in the pull request.

**Must not:**
- Change a file outside `web/`.

## Design and Contracts

### Data Model

No table and no column. A cache entry is `fingerprint → SVG text`.

### Interface Contracts

| Method and path | Who | Answer |
|---|---|---|
| `GET /games/<id>/board` | a seat | 200, the map page. Otherwise the stranger response |
| `GET /games/<id>/board/<fingerprint>.svg` | a seat | current fingerprint: 200, `image/svg+xml`, `Cache-Control: private, max-age=31536000, immutable`; any other: 303 to the current address. Otherwise the stranger response |

**Words:** the order screen's link "See the board map", drawn as a secondary button in the page body after the lead sentence (and, in an adjustment phase, its count and rule) and directly above the unit rows, so it is seen without scrolling; a seat with nothing to order has it after the reasons. The page's heading "Board map"; the legend heading "Powers"; "A ringed dot is a supply center: it takes the color of the power that owns it, and is white when nobody does."; on a board with a dislodged unit, "A dashed red ring marks a dislodged unit."; the section "The board in words"; the way back "Back to your orders", or "Back to your seat" when no phase is open; the text alternative "The board, Spring 1901 · Movement. The same board is written in words below." (or "The final board. The same board is written in words below.").

## Non-Functional Requirements

### Performance

- Measured with a probe that composes a board of 34 units and 34 centers: about 122 KB of SVG, 30 KB gzipped (the base map alone is 111 KB, 28 KB gzipped); composing takes under 1 ms. The image's front proxy compresses responses; the implementation confirms that `image/svg+xml` is compressed, and measures the size on the wire and the first and cached requests through the running app.
- One image request per board per phone: the address is immutable.

### Security

- Access is the seat page's, checked before anything is drawn or read from the cache.
- The image is made of the app's own copies and the engine's closed lists of powers and provinces, never of a text a person typed, so it cannot carry script.

### Reliability

- A failed cache means a slower request, never an error page.
- The stylesheet folder has about 800 bytes left under its cap; the new rules (the image and the words section) are kept under 250 bytes, and the cap is not raised.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| Cache raises on read or write | Draw, answer 200, log one warning |
| A reveal, reopening or draw while the map page is open | The results refresh redraws the page |
| A board edit while the map page is open | The open page keeps the board it loaded until it is reloaded or left |
| An old, made-up or malformed fingerprint from a seat | 303 to the current address |
| Any request without a right to the seat page | The stranger response |

## Open Questions

None. The maintainer settled on 28 December 2026: the words and the link's place as under "Words"; the look as in FR-2, with no extra mark on a center another power's unit stands on, no standoff marks and icons at the anchors' size; "The board in words"; no link from the seat page or a stepped-in order screen, with the seat-page link a follow-up; and a board edit not refreshing an open map page.

## Out of Scope (Future Considerations)

- The fold-out map with the app's own pan and zoom (#389) and tapping to order (#187).
- Order arrows, a style choice, labels that keep their size while zooming.
- Manual checks on a real iPhone, noted in the pull request: pinch zoom, sharpness and whether a unit's initial reads at full zoom, in Safari and in the iOS shell (where pulling down reloads the page).

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2026-12-28 | Initial approved spec |
| 1.0.1 | 2026-12-28 | The dislodged unit goes left and down, where it covers fewer supply centers and labels |

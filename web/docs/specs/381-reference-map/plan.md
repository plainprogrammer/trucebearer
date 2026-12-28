# Implementation Plan: A reference map of the board

**Goal:** A seat opens a picture of the current board from the order screen: a map page and a cached SVG drawn from the position.
**Spec:** docs/specs/381-reference-map/spec.md
**Created:** 2026-12-28

## Global Constraints

- Work in `web/` only; every path below is relative to `web/`. All commands run from `web/`.
- No JavaScript, no new gem, nothing new in the native shells.
- Only `app/models/rules_engine.rb` names the engine's constants; its public methods carry `@param`, `@return` and `@raise`.
- `unit_icon` and `supply_center_icon` are the only way to draw a unit or a center. No file under `app/views` or `app/helpers` but `icon_helper.rb` contains `<svg`.
- The image holds no `url(`, opacity, filters, blend modes, script, external reference or web font, and nothing of any game, seat, account or order.
- The stylesheet folder stays within 34,816 bytes; the new rules are under 250 bytes.
- Comments and tests give the reason or point at a document and heading; never a spec or criterion number.
- Suite command: `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` and `bundle exec rubocop`, both clean. `bundle exec rspec` whole (with `spec/system`) only after the coordinator gives a slot; then send "slot released" with the SHA and result as an `ask`.
- One test run at a time in this worktree.
- Commits: plain sentence subject ending `(#381)`, with the `Co-Authored-By` trailer.

## Review Focus

1. **Two pictures at one address.** A draw in a retreat phase can keep the stored position byte for byte, so a cached open board would be served as the final one. Pinned in T3: test case "gives a draw declared in a retreat phase a new address".
2. **A stale address.** An old or made-up fingerprint must answer 303 to the current one, seat only, without reading the cache or drawing. Pinned in T3: test case "redirects any other fingerprint without drawing or reading the cache".
3. **A failing cache.** Read or write raising must still answer the drawn board, warn once with the class only, and leave drawing errors uncaught. Pinned in T3: test case "draws without the cache when it raises".
4. **A tint the map's own rule beats.** A presentation attribute loses to the embedded `:where` rule. Pinned in T4: test case "paints the intended colors in a browser".
5. **A stranger asking for an image.** `Accept: image/svg+xml` must still get the stranger page, not a missing-template error. Pinned in T3: test case "answers strangers alike whatever they accept".

## Wave 0: Contracts and Stubs

### Task T0: Copies, interfaces and contract tests

**Implements:** FR-3, FR-4, FR-5
**Files:** `app/assets/images/map/classic-realistic.svg`, `app/assets/images/map/classic-realistic.anchors.json`, `spec/assets/map_spec.rb`, `app/models/board_map.rb`, `app/models/game.rb`, `app/models/rules_engine.rb`, `spec/models/board_map_spec.rb`
**Interfaces:**
- Consumes: nothing.
- Produces: the signatures below.

**Test cases:**
- `keeps each map copy identical to its master` — Given the two copies, when compared with `assets/map/`, then byte-for-byte equal, and the folder holds no other file.
- `never reads the root map folder at run time` — Given every file in `app`, `lib` and `config`, when searched for `assets/map`, then no hit.
- `draws one unit and one roundel for what the position holds` — Given a hand-written position, when `BoardMap.new(position).svg` is parsed, then it holds one marked unit group per unit and one marked center group per supply center.

**Depends on:** nothing
**Wave:** 0

```ruby
# app/models/board_map.rb
class BoardMap
  DIR = Rails.root.join("app/assets/images/map")
  DATA = { base_map: DIR.join("classic-realistic.svg"), anchors: DIR.join("classic-realistic.anchors.json"),
           tokens: Rails.root.join("app/assets/stylesheets/tokens.css") }.freeze
  # Every file the drawing is made from. The data files are read only through DATA.
  FILES = [ __FILE__, Rails.root.join("app/helpers/icon_helper.rb"), Rails.root.join("app/helpers/power_badge_helper.rb"),
            Rails.root.join("Gemfile.lock"), *DATA.values,
            *%w[army-small fleet-small supply-center].map { |name| IconHelper::ICON_DIR.join("#{name}.svg") } ].freeze

  def self.digest(files) = raise(NotImplementedError)   # hex SHA-256 over each file's name and content
  def self.version = raise(NotImplementedError)         # digest(FILES), once per boot; every call in development

  attr_reader :position

  def initialize(position) = @position = position
  def fingerprint = raise(NotImplementedError)          # hex SHA-256 of the position's hash form and BoardMap.version
  def svg = raise(NotImplementedError)                  # the drawing, a String
  def cached_svg = raise(NotImplementedError)           # through Rails.cache under the fingerprint
end

# app/models/game.rb
# phase: never nil (the open phase, else the latest, as current_phase); final: true when no phase is open for play
MapBoard = Data.define(:position, :phase, :final)
def map_board = raise(NotImplementedError)              # with its full docstring and @return tag (the YARD spec)
private def final_position = raise(NotImplementedError) # the position standings count from, or nil; standings reads it too

# app/models/rules_engine.rb
def without_dislodged(position) = raise(NotImplementedError) # the same position with no dislodged units; @param and @return

# config/routes.rb, inside scope "games/:public_id" (added with the controller in T3)
get "board", to: "board_maps#show", as: :game_board
get "board/:fingerprint.svg", to: "board_maps#image", as: :game_board_image, constraints: { fingerprint: %r{[^/]+} }
```

Copy the two masters with `cp`, then run `bundle exec rspec spec/assets spec/models/board_map_spec.rb` and confirm the drawing test FAILS. Commit: `Add the map copies and the board map's contract (#381)`.

## Wave 1: The drawing

### Task T1: Compose the image and its address

**Files:**
- Modify: `app/models/board_map.rb`
- Create: `spec/styles/map_colors_spec.rb`
- Modify: `spec/models/board_map_spec.rb`

**Interfaces:**
- Consumes: T0's `BoardMap`; `IconHelper#unit_icon(power, type, size:, decorative:)`, `IconHelper#supply_center_icon(owner, size:, decorative:)`; `RulesEngine.supply_centers`.
- Produces: `BoardMap.digest(files) -> String`, `BoardMap.version -> String`, `BoardMap#fingerprint -> String`, `BoardMap#svg -> String`, `BoardMap#cached_svg -> String`, `BoardMap.tint(power) -> "#rrggbb"`.

Drawing contract: the base map is parsed; each owned center's province element (id = province) gets `style="fill:<tint>"`; a `<style>` with the icon colors (literal hex from the tokens, `paint-order: stroke` white outline of 2.2 on `.unit-icon__silhouette`, `font-family: ui-monospace, monospace` on the initial) is appended, then groups after the labels. Each center group: `data-center`, `data-power` (or `unowned`), `translate`+`scale(0.515)` around the helper's `size: 12` output, centered on the anchor's `sc`. Each unit group: `data-province`, `data-power`, `data-type`, the same scale around `size: 20` output, centered on `unit` of `"province-coast"` or `"province"`. Dislodged: drawn last, class `map-dislodged`, at the standing unit's anchor (else its own) plus (-12, 7), with a circle of radius 7.2 stroked `--color-danger`, `stroke-dasharray`.

**Test cases:**
- `stands every unit on its anchor with its power and initial` — Given a movement position with an army and a coast fleet, when drawn, then each unit group's translate is its anchor minus half its size and its tag text is the power's initial.
- `shows each center's owner or the unowned look and tints owned provinces` — Given `ownership` of two centers, when drawn, then those two provinces carry the owner's tint, their roundels the owner's class, the other 32 roundels `unowned`, and no other area has a `style`.
- `sets a dislodged unit apart from the one that took its province` — Given a retreat position with a unit standing and a coast fleet dislodged in the same province, when drawn, then the dislodged group is last, has the ring, and its box does not intersect the standing unit's box.
- `draws a dislodged unit on its own anchor offset when the province is empty` — Given a dislodged unit and no unit in its province, when drawn, then it sits at its own anchor plus the offset.
- `holds nothing outside the drawing` — Given any position, when the text is read, then it holds no `url(`, `opacity`, `filter`, `<script`, `href`, `Plex` font request in the added style, and no title of a phase.
- `is the same bytes for the same position` — Given two equal positions loaded separately, when drawn, then equal bytes and equal fingerprints.
- `changes the address with the position and with any file in the list` — Given a temporary copy of a file, when its content changes, then `digest` differs; two positions differing in one owner have different fingerprints, and with `BoardMap.version` stubbed to another value the same position has another.
- `reads every data file through the list` — Given `FILES`, then it includes every value of `DATA` and the three icon drawings.
- `keeps the labels, the initials and the outline readable on every tint` — Given the tokens, then `text` on each tint is at least 4.5:1, each power color on its own tint at least 3:1, and each power color against white at least 4.5:1.
- `draws from the cache the second time` — Given a memory cache, when two instances of separately loaded equal positions call `cached_svg`, then `svg` runs once.

**Implements:** FR-2, FR-4 | **Satisfies:** AC-2.1, AC-2.2, AC-2.3, AC-3.5, AC-3.8, AC-4.1, AC-4.5
**Depends on:** Wave 0
**Wave:** 1

Commit: `Draw the board as an SVG from the position (#381)`.

## Wave 2: The board to draw

### Task T2: The one reader of the board

**Files:**
- Modify: `app/models/game.rb`, `app/models/rules_engine.rb`
- Create: `spec/models/game_map_board_spec.rb`

**Interfaces:**
- Consumes: `Game#open_phase`, `Game#draw`, `Game#retired?`, `position_of_draw(draw)`.
- Produces: `Game#map_board -> Game::MapBoard`; `RulesEngine.without_dislodged(position) -> position`.

Rules: `phase` is `current_phase`, read once. Open phase → its position, `final: false`. Otherwise `final: true`, with `without_dislodged(final_position)` when the game ended by play, else (retired, never ended) the latest phase's position unchanged.

**Test cases:**
- `is the open phase's board` — Given an open phase with a host edit, then its position, the phase and `final` false.
- `is the board the standings count after a victory` — Given a game won in a fall, then `final`, the latest phase and unit and center counts per power equal `standings`.
- `has no dislodged units after a draw in a retreat phase` — Given an open spring retreat with a dislodged unit, when a draw is declared, then `position.dislodged_units` is empty and counts equal `standings`.
- `is the unrevealed phase's board after a retirement` — Given a retired game with an open retreat phase, then that position, dislodged units included, and `final` true.
- `is a reopened phase's board after a retirement` — Given reveal, reopen, retire, then the reopened phase's position.
- `keeps the standings as they were` — the existing `spec/models/game_standings_spec.rb` passes unchanged.

**Implements:** FR-3 | **Satisfies:** AC-2.3, AC-2.4, AC-2.5
**Depends on:** Wave 0
**Wave:** 2

Commit: `Read the map's board from one Game method (#381)`.

## Wave 3: Pages and routes

### Task T3: The map page, the image and the link

**Files:**
- Create: `app/controllers/board_maps_controller.rb`, `app/views/board_maps/show.html.erb`, `app/views/board_maps/_words.html.erb`, `app/views/seat_orders/_map_link.html.erb`, `spec/requests/board_map_spec.rb`, `spec/requests/board_map_freshness_spec.rb`
- Modify: `config/routes.rb` (the two routes of T0), `app/views/seat_orders/show.html.erb` (the link only), `app/assets/stylesheets/components.css`, `app/views/styleguide/show.html.erb`, `spec/requests/styleguide_spec.rb`, `spec/support/secrecy_routes.rb`, `spec/support/native_pages.rb`

**Interfaces:**
- Consumes: `Game#map_board`, `BoardMap.new(position)`, `GameAccess#require_seat`, `no_store`, `results/_live`, `phases/_header`, `BoardCheckHelper#board_unit_words(unit, dislodged:)`, `#board_centers_words(ids)`, `PositionEditsHelper#units_of`, `#centers_of`, `#unowned_centers`, `power_badge`, `supply_center_icon`.
- Produces: `BoardMapsController#show`, `#image`; components `board-map` and `board-words`. The style guide has no game, so its `board-map` sample's `src` is `image_path("map/classic-realistic.svg")`, the copied base map, and it holds no inline drawing.

Contract: a `before_action` sets `request.format = :html` for `image` (the `.svg` extension alone sets it to svg), then `before_action :require_seat` runs for both actions, so a refusal renders the one stranger page. Each action calls `Game#map_board` once. `image` answers `render body: map.cached_svg, content_type: "image/svg+xml"` after `expires_in 365.days, immutable: true` (private by default) when `params[:fingerprint]` equals `map.fingerprint`; else `no_store` and a 303 to the current address. `cached_svg` reads, draws and writes; a raise from the cache logs one `Rails.logger.warn` with the class and draws uncached (the drawing runs outside the rescue). `show` sets `no_store` and the Turbo no-cache tag, renders the order in the spec's FR-1, and renders `results/_live` with `phase: board.phase` (it draws no stream for a retired game). Comments in this task give reasons only; pointers to the new headings are added with the headings in T5. The link is `<%= render "seat_orders/map_link", game: @game unless @stepped_in_page %>` in both branches of the order screen: after the reasons when idle, else above the unit list.

**Test cases:**
- `shows a seat the page with the phase, the image, the legend, the words and the way back` — Given an open phase, then each part in order, `no-store`, the no-cache meta and the results stream.
- `serves the image with the decided headers` — Then 200, `media_type` `image/svg+xml`, `Cache-Control` directives exactly `private`, `max-age=31536000`, `immutable`.
- `answers strangers alike whatever they accept` — Given no cookie, junk, another game's, a reissued seat's old cookie, a seatless host and an unknown game, with `Accept` of `image/svg+xml` and of `text/html`, on both routes, current and stale fingerprint, then the stranger response, identical for a missing game, and neither `Game#map_board` nor `BoardMap.new` is called.
- `sends a host holding another seat's cookie to the step-in confirmation` — page and image.
- `gives every seat the same bytes, orders or none` — Given two seats' saved and submitted orders, then identical images, equal to the one before, and each seat's own map page is byte-identical before and after it saves and submits.
- `redirects any other fingerprint without drawing or reading the cache` — Given old, made-up and malformed segments (a dotted one included), then 303 to the current address, `no-store`, no `Rails.cache.read`, no `svg` call.
- `draws without the cache when it raises` — Given `Rails.cache.read` raising, and separately `write` raising, then 200 with the board, the same headers, one warning naming the class; a drawing error still raises.
- `changes the address after a reveal, a reopening and a board edit, never serving the old board` — each step first caches, then reads the page's image address and the image from a real cache store.
- `keeps the address after a step-in saves orders` — address and bytes unchanged.
- `draws once for two requests of the same board` — the second request calls no `svg`.
- `reads the board once for each request` — page and image each call `Game#map_board` once.
- `names the phase in the text alternative, shows the dislodged line only with a dislodged unit, and draws the step-in bar` — both wordings of the alt text; the step-in bar as the seat page draws it.
- `carries the ended game's stream` — after a victory and after a draw the map page has the signed `over:<stamp>` source; a retired game's has none.
- `gives a draw declared in a retreat phase a new address` — Given a cached open retreat board, when the host draws, then a different address whose image has no dislodged group.
- `says Final board and goes back to the seat for an ended or retired game`.
- `writes the same board in words` — per power units with type, place, coast and "dislodged", centers, then unowned centers.
- `links from the order screen, above the unit rows and outside the action area, orders or none, never stepped in` — includes the way back keeping each saved order.
- `passes the route sweeps` — `spec/requests/order_secrecy_spec.rb`, `native_path_configuration_spec.rb`, `native_rules_routes_spec.rb` pass with the two routes classified (the image's sweep computes the current fingerprint). `footer_spec`, `brand_head_spec` and `glyph_pages_spec` call every sweep path too and pass.

**Implements:** FR-1, FR-4 | **Satisfies:** AC-1.1, AC-1.2, AC-1.4, AC-2.4, AC-2.5, AC-2.7, AC-3.1, AC-3.2, AC-3.3, AC-3.4, AC-3.6, AC-3.7, AC-3.9, AC-4.2, AC-4.3, AC-4.4, AC-5.1, AC-5.2, AC-5.3
**Depends on:** Wave 1, Wave 2
**Wave:** 3

Commit in two steps: `Add the board map page and its image (#381)`, `Link the order screen to the board map (#381)`.

## Wave 4: In a browser, and the documents

### Task T4: Browser checks and media

**Files:**
- Create: `spec/system/board_map_spec.rb`, `spec/system/board_map_media_spec.rb`

**Interfaces:**
- Consumes: `game_board_path`, `game_board_image_path`, `with_viewport(width)`, the `media` helper.
- Produces: nothing.

**Test cases:**
- `lays the map page out at phone width` — at 390, the image spans the column, no sideways scroll, every link and the summary at least 44 high, viewport allows zoom.
- `paints the intended colors in a browser` — visiting the `.svg` address: computed fills of an owned province (tint), an unowned center's province and a province with no center (land), a silhouette and its outline, the tag tile and initial, and a roundel's disk, edge and center.
- `goes to the map and back with the orders kept` — open the words section without JavaScript reliance, return, the saved order shows.
- `media` (tagged `media: true`) — the order screen's link, the map page (movement and retreat), the words section open, a short GIF of link and back.

**Implements:** FR-1, FR-2 | **Satisfies:** AC-1.3, AC-2.6, AC-1.2
**Depends on:** Wave 3
**Wave:** 4

Commit: `Check the board map in a browser (#381)`.

### Task T5: Documents

**Files:**
- Modify: `AGENTS.md`, `NOTICE`, `CHANGELOG.md`, `docs/behavior/board.md`, `docs/behavior/orders.md`, `docs/behavior/secrecy.md`, `docs/behavior/phase-lifecycle.md`, `docs/behavior/live-updates.md`, `docs/design-system.md`, `spec/assets/map_spec.rb`
- Delete: `docs/specs/381-reference-map/`

**Interfaces:**
- Consumes: the behavior of T1 to T3.
- Produces: nothing.

**Test cases:**
- `documents stay well-formed` — `bundle exec rspec spec/docs` passes (every code pointer leads to a heading).
- `credits the map copies` — in `spec/assets/map_spec.rb`: `web/NOTICE` names `app/assets/images/map/` and its license, in a paragraph before the last one, which stays the disclaimer.

**Implements:** FR-5, FR-6 | **Satisfies:** AC-4.5
**Depends on:** Wave 3
**Wave:** 4

Commit: `Fold the reference map into the documents (#381)`, then, last, `Retire the reference map's spec (#381)`.

## Wave 5: Integration Verification

**Implements:** All FRs | **Satisfies:** All ACs
**Depends on:** All earlier waves
**Wave:** 5

- Merge `origin/main` (root PR #391, and #379 when it has landed); keep both sides.
- Run the suite command; ask for a system slot and run `bundle exec rspec` whole.
- Through the running app behind Thruster, check `image/svg+xml` is compressed, and record the size on the wire and the first and cached request times.
- Check every acceptance criterion against evidence.
- Commit: `Complete the reference map (#381)` only if this wave changes files.

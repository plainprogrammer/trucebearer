# Implementation Plan: Fewer screens and taps for each order

**Goal:** A unit's first picker page lists where it can go, "by convoy" is offered only when it matters, and a move or retreat takes two taps.
**Spec:** docs/specs/398-fewer-order-taps/spec.md
**Created:** 2027-01-01

All paths are under `web/`.

## Global Constraints

- Work only in `web/`. Never edit `adjudicator/`, `guide/`, `mobile/` or `site/`.
- The gem is reached only through `RulesEngine`; no file in `app/` or `spec/` names a gem constant (`spec/models/rules_engine_boundary_spec.rb`).
- No JavaScript is added. Everything works with JavaScript off.
- Tap targets are at least 44 pixels (`--tap-min`).
- The stylesheets weigh at most 34,816 bytes (`spec/styles/stylesheet_rules_spec.rb`). They weigh 34,517 today and another pull request takes about 180 more, which leaves about 110. This work reuses `.confirm__actions` and `.result-group__title` and adds only the guard of T3, 110 bytes as measured, with no comment. Measure after every merge; if it does not fit, ask. Never raise the cap.
- Order secrecy: the "by convoy" row depends on the position and the army's power only.
- A `GET` never writes.
- Words on screen: "Move to", "Needs a convoy", "Retreat to", "by convoy", "another power's fleet". No copied rules text.
- Comments and specs give the reason or point at a document heading; never a spec or criterion number.
- Specs click exact words, and wait for the next page's heading before the next click.
- Test first. Every commit ends `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`, and leaves the specs it touches green.
- Commands, from `web/`: `mise x -- bundle exec rspec <files>` (targeted; one run at a time), `mise x -- bundle exec rubocop`. The full suite and the whole of `spec/system` need the coordinator's slot.

## Review Focus

1. **"By convoy" hidden where it matters.** An order the player needs would leave the screen. Pinned in T4: test case "never hides a by-convoy order that gives a different result" and its control.
2. **The guard sticks, or blocks nothing.** Pinned in T3: test cases "lets the same tap through once the wait is over" and "chooses something on the same gesture with no wait".
3. **Sweeps that now test only a redirect.** Obsolete drafts would pass secrecy specs vacuously. Pinned in T2: test case "sweeps each picker's first screen".
4. **Rows clipped or words broken at 360 pixels.** `.list` hides overflow and labels wrap anywhere. Pinned in T2: test case "cuts off no row or button and breaks no button word".
5. **An old link or old draft.** Must redirect, save nothing and echo nothing. Pinned in T1: test case "sends an old or unknown draft to the first screen".

## Wave 0: Contracts and Stubs

### Task T0: Contract tests for the first screen

**Implements:** FR-1, FR-2, FR-3, FR-4
**Files:** `spec/models/order_choices_spec.rb`
**Interfaces:**
- Consumes: nothing.
- Produces: the shape T1 builds: `OrderChoices::Choice(words:, province:, note:, draft:, save:, coast: nil, suffix: nil)`; `OrderChoices::Part(heading:, choices:)`; `OrderChoices::Step(title:, trail:, actions: [], undo: nil, parts:, back:)` with `Step#choices -> Array<Choice>` in screen order; `OrderChoices::CONVOY_NOTE`; `OrderChoices#step(draft) -> Step | nil`.

**Test cases:**
- `offers 'by convoy' only where other powers' fleets could carry the army by themselves` — Given an army in LON with an English fleet in NTH, then a French one; and an army in YOR with an English fleet in NTH and a French one in ENG; when the first screen is built; then YOR has one row, then two with the second "by convoy", and WAL has one.
- `lists places only a convoy can reach under their own heading` — Given an army in LON with a fleet in NTH; then the parts are "Move to" (WAL, YOR) and "Needs a convoy".
- `lists each reachable coast as its own row` — Given a French fleet in MAO; then SPA has one row for `nc` and one for `sc`.
- `keeps a retreat's Disband apart from its places` — Given a dislodged army in VIE; then the actions are "Disband" and the one part is "Retreat to".

**Depends on:** nothing
**Wave:** 0

```ruby
# spec/models/order_choices_spec.rb
describe "the first screen" do
  def first_step(units, province, **rest)
    position = rules_position(units: units, **rest)
    unit = (position.units + position.dislodged_units.map(&:unit)).find { |u| u.location.province.to_s == province }
    OrderChoices.new(position, unit, ordered: false).step({})
  end

  def rows_to(step, province) = step.parts.flat_map(&:choices).select { |c| c.province == province }

  it "offers 'by convoy' only where other powers' fleets could carry the army by themselves" do
    own = first_step([ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ], "lon")
    foreign = first_step([ [ :england, :army, :lon ], [ :france, :fleet, :nth ] ], "lon")
    mixed = first_step([ [ :england, :army, :yor ], [ :england, :fleet, :nth ], [ :france, :fleet, :eng ] ], "yor")

    expect(rows_to(own, "yor").map(&:suffix)).to eq([ nil ])
    expect(rows_to(foreign, "yor").map { |c| [ c.suffix, c.note ] }).to eq([ [ nil, nil ], [ "by convoy", "another power's fleet" ] ])
    expect(rows_to(foreign, "yor").map { |c| JSON.parse(c.save)["type"] }).to eq(%w[move move_via_convoy])
    expect(rows_to(mixed, "wal").map(&:suffix)).to eq([ nil ])
  end

  it "lists places only a convoy can reach under their own heading" do
    step = first_step([ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ], "lon")

    expect(step.parts.map(&:heading)).to eq([ "Move to", "Needs a convoy" ])
    expect(step.parts.first.choices.map(&:province)).to match_array(%w[wal yor])
    expect(step.parts.last.choices.map(&:province)).to include("nwy")
    expect(step.parts.flat_map(&:choices).map(&:note)).to all(be_nil)
  end

  it "lists each reachable coast as its own row" do
    step = first_step([ [ :france, :fleet, :mao ] ], "mao")

    expect(rows_to(step, "spa").map(&:coast)).to eq(%w[nc sc])
    expect(rows_to(step, "spa").map { |c| JSON.parse(c.save)["destination"]["coast"] }).to eq(%w[nc sc])
  end

  it "keeps a retreat's Disband apart from its places" do
    step = first_step([ [ :germany, :army, :ser ] ], "vie", phase: "retreat", dislodged: [ [ :austria, :army, :vie, :boh ] ])

    expect(step.actions.map(&:words)).to eq([ "Disband" ])
    expect(step.parts.map(&:heading)).to eq([ "Retreat to" ])
  end
end
```

Run the file and confirm the new tests FAIL. No commit of its own: T1 commits them with the code, so no commit is red.

## Wave 1: The first screen

### Task T1: Build and draw the first screen, and walk it everywhere

**Files:**
- Create: `app/views/order_pickers/_step.html.erb`, `app/views/order_pickers/_control.html.erb`
- Modify: `app/models/order_choices.rb`, `app/models/build_choices.rb`, `app/views/order_pickers/show.html.erb`, `app/views/order_pickers/_choice.html.erb`
- Modify: `app/views/styleguide/show.html.erb`, `app/helpers/styleguide_helper.rb`
- Modify: `spec/models/order_choices_spec.rb`, `spec/requests/order_pickers_spec.rb`, `spec/requests/order_screen_spec.rb`, `spec/requests/retreat_phase_pages_spec.rb`, `spec/requests/fleet_coast_spec.rb`, `spec/requests/styleguide_spec.rb`, `spec/requests/order_secrecy_spec.rb`
- Modify: `spec/system/order_pickers_spec.rb`, `spec/system/whole_game_spec.rb`, `spec/system/phase_screens_spec.rb`, `spec/system/reveal_results_spec.rb`, `spec/system/fleet_coast_spec.rb`

**Interfaces:**
- Consumes: the shape of T0; `picker_path_for`, `orders_path_for`, `place_words`.
- Produces:
  - `step({})` for a movement unit: `actions` = Hold, then Support and Convoy when legal (`draft: {"kind" => "support"|"convoy"}`), `undo` = "No order (holds)" (`save: ""`) when ordered, `parts` = "Move to" and "Needs a convoy", empty parts left out. For a dislodged unit: `actions` = Disband, `undo` = "No order (disbands)", `parts` = "Retreat to". Every other step, builds and disbands included: no actions, one part with `heading: nil`. A place row has `words: nil`, `province`, `coast` for a coast, and for a convoy row `suffix: "by convoy"`, `note: CONVOY_NOTE`.
  - `DRAFT_KEYS = %w[kind target].freeze`; `MOVE`, `RETREAT`, `Flow`, `move_step`, `which_way_step` go. `Step` and `Part` are built with keywords.
  - The "by convoy" rule: a private method removes every fleet of `@unit.power` with `RulesEngine.remove_unit` and asks `RulesEngine.legal_orders` for the army again; only when the unit's list holds a `move_via_convoy`.
  - Partial `order_pickers/_step` (locals `step:`, `id:` a prefix for heading ids, `control:` a callable `(choice, css_class) -> html`); partial `order_pickers/_control` (locals `choice:`, `css:`, `province:`, `number:`), a PUT form for a save and a link for a draft. Actions and `undo` use `button button--secondary`, each group in its own `div.confirm__actions`; a headed part is a `div` holding `h2.result-group__title` and `ul.list[aria-labelledby]`; rows use `list__row`. No new CSS.
  - `_choice` writes words, place, suffix, then the note.
  - `styleguide_helper.rb`: `sample_retreat_step` is `step({})`; `sample_convoy_position` (England army LON, French fleet NTH) gives the style guide a first screen with a "by convoy" row and "Needs a convoy"; a support step stays as the trail sample.

**Test cases:**
- `reaches exactly the legal orders of every unit, less the by-convoy orders left out` — Given the existing positions plus a foreign chain, an own chain and a mixed chain, with the left-out orders written as literal [from, to] pairs for each; when every choice is followed; then the saves equal the legal orders less those.
- `offers each action only when legal, and No order apart only when ordered`.
- `orders a province's rows together, the plain move first, in the gem's order`.
- `draws no empty part`.
- `names one reachable coast on its row` — a fleet in GOL has one SPA row, coast `sc`.
- `lists a retreat's places, coasts each on a row, with No order (disbands) when ordered`.
- `sends an old or unknown draft to the first screen` — `draft[kind]=move`, `draft[kind]=retreat`, `draft[to]` and junk, in both phases: 303, nothing saved, nothing echoed.
- Rewritten request specs: choices are every `.picker__choice` on the page, each inside a form or a link; a spec picks a form by its words, never the first one.
- Rewritten system walks: a move or retreat is one click on the row whose words are exactly the place, its coast and "by convoy"; the retreat walk has no "Retreat" step; `order_pickers_spec` gets a French fleet in ENG and clicks "Wales (WAL) by convoy".
- `fleet_coast_spec`: after clicking a unit row, wait for the `h1` "What should it do?" and `click_on "Support", exact: true` (Support is a link), since the order row's words also hold "Support".
- `draws the buttons, then No order, then each headed list` — for an army with a saved order: the unit, the buttons, "No order (holds)", "Move to", "Needs a convoy".
- `names each list by its heading` — each headed `ul` has `aria-labelledby` of an `h2` on the page.
- `keeps a build's and a disband's picker as one unheaded list`.

**Implements:** FR-1, FR-2, FR-3, FR-4, FR-5 | **Satisfies:** AC-1.1, AC-1.3, AC-1.5, AC-1.6, AC-1.7, AC-1.8, AC-2.1, AC-2.3, AC-2.4, AC-3.1, AC-3.2, AC-3.3, AC-4.1, AC-4.2, AC-4.3
**Depends on:** T0
**Wave:** 1

Commit: `feat(398): list a unit's places on its first screen`.

## Wave 2: The rest of the criteria

### Task T2: Secrecy, the server, and the screens' measurements

**Files:**
- Create: `spec/requests/convoy_choice_secrecy_spec.rb`, `spec/system/picker_layout_spec.rb`
- Modify: `spec/support/secrecy_routes.rb`, `spec/requests/order_pickers_spec.rb`, `spec/models/order_choices_spec.rb`, `spec/system/order_pickers_spec.rb`

**Interfaces:**
- Consumes: the pages of T1.
- Produces: nothing new.

**Test cases:**
- `draws the same first screen whatever another power orders` — Given a French fleet that gives England's army a "by convoy" row; when France saves, changes, clears and submits; then the body, form tokens set aside, is the same for England's seat and for a host stepped into it.
- `sweeps each picker's first screen` — `secrecy_routes.rb` gains the draft-less addresses for both picker routes.
- `saves a by-convoy order the screens do not offer` — own fleets only: a `move_via_convoy` PUT is 303 and stored, the order screen reads "by convoy", a later pick replaces it.
- `offers a stepped-in host the same choices and saves for that seat`.
- `asks for an army's legal orders a second time only when it has a by-convoy move` — a spy that calls the real engine counts two calls, then one.
- `enters orders for five units and submits in at most 13 taps` — `max_taps = 13`, `max_seconds` stays 45 (the tap count is the firm check).
- `returns from Support and Convoy to the first screen with Back`.
- `keeps the buttons in one row at 360 pixels` — Hold and Support on an army, and all three on a fleet, have one top; with the root text size doubled they wrap and no word splits.
- `shows every place an army can walk to without scrolling` — the position of AC-2.2 at 390 by 844: each "Move to" row's bottom is above `.app-actions`.
- `cuts off no row or button and breaks no button word` — at 360 wide: the MAO and Brest position, the AC-2.2 position, a fleet in NWY (STP north coast) and an army in ANK with a French fleet in BLA (CON by convoy). Each `.list__row` and `.button` is at least 44 by 44; each of those and each `.picker__choice` has `scrollWidth <= clientWidth`; each action button's words sit on one line (a `Range` over the text has one line top).
- The native sheet rules are already proved by `spec/requests/native_rules_routes_spec.rb`; run it.

**Implements:** FR-1, FR-3 | **Satisfies:** AC-1.2, AC-1.4, AC-1.9, AC-2.2, AC-3.4, AC-3.5, AC-3.6, AC-4.4, AC-4.5, AC-4.6, AC-4.7, AC-4.8
**Depends on:** T1
**Wave:** 2

Commit: `test(398): prove secrecy, the server and the layout of the first screen`.

## Wave 3: The double tap

### Task T3: A fresh picker step takes no tap for a moment

**Files:**
- Create: `spec/system/picker_double_tap_spec.rb`
- Modify: `app/assets/stylesheets/components.css`

**Interfaces:**
- Consumes: the page of T1.
- Produces: exactly `.picker { animation: guard 400ms; }` and `@keyframes guard {` with the one line `from, to { pointer-events: none; }` (110 bytes). `.picker` is the picker page's root; the style guide's sample waits too, which matters to nobody. At rest the page is as ever, so where animations do not run there is no wait. WebKit and Chrome both honor it in hit testing. Capybara retries an intercepted click, so other specs only wait.

**Test cases:** every click but "Back" is a raw pointer click at a place on the screen (move with `duration: 0`), so the driver cannot wait the guard out.
- `saves nothing on a double tap of a unit row` — for each of five unit rows at 390 by 844, two clicks 100 ms apart at the row's place: nothing is saved and the first screen is shown.
- `chooses something on the same click with no wait` (the control) — with `animation: none` injected, click a unit row, wait for the heading, then make the raw click at the row's old place: something opens or saves for at least one of the five rows. The 100 ms gesture is for the guarded case; the paused animation is the firm proof.
- `takes no tap just after it is drawn` — pause the `guard` animation as it starts; a click at "Hold" saves nothing.
- `lets the same tap through once the wait is over` — finish the animation; the same click saves the hold.
- `leaves Back free` — with the animation paused, a click on "Back" goes back.
- `spec/styles` passes.

**Implements:** FR-7 | **Satisfies:** AC-4.9, AC-4.10
**Depends on:** T2
**Wave:** 3

Commit: `feat(398): keep a double tap from choosing`.

## Wave 4: The proof

### Task T4: Seeded check of the "by convoy" rule

**Files:**
- Create: `spec/models/convoy_choice_proof_spec.rb`

**Interfaces:**
- Consumes: `OrderChoices#step({})`, `RulesEngine.legal_orders`, `RulesEngine.adjudicate`, `RulesHelpers`.
- Produces: nothing.
- Generator, all from `Random.new(398)` and hand-written data in the spec: pairs of neighboring coast provinces, each with its one-fleet and two-fleet sea routes; each route sea gets an English, a French or no fleet; some other units on the destination and around, none on a split coast; each other unit's order picked from its legal orders, favoring ones that touch the two provinces and the matching convoy.
- The check takes the rule as a callable `offered.(position, army, to) -> Boolean`; for each legal by-convoy destination not offered it adjudicates the plain move and the by-convoy move against the same orders. "Same": every other order's hash, result and dislodged flag, the army's result and dislodged flag, the paradox flag and the next position.

**Test cases:**
- `never hides a by-convoy order that gives a different result` — with the screens' rule, every hidden case is "same" or the by-convoy army's result is `:no_route`.
- `covers what it claims to` — both outcomes occur, and the cases include head-to-head swaps, supports into the army's province and routes mixing English and French fleets (counts above zero).
- `reports a difference for a wrong rule` (the control) — with `offered` always false, at least one case differs.
- The file runs in under 5 seconds; if it cannot, the generator is replaced by fixed cases of the same kinds.

**Implements:** FR-4 | **Satisfies:** AC-3.7
**Depends on:** T1
**Wave:** 4

Commit: `test(398): check the by-convoy rule over seeded positions`.

## Wave 5: Documents and media

### Task T5: Fold the rules into the system documents

**Files:**
- Modify: `docs/behavior/orders.md`, `docs/design-system.md`, `docs/gem-boundary.md`, `CHANGELOG.md`

**Interfaces:**
- Consumes: the finished behavior.
- Produces: nothing.

**Test cases:**
- `spec/docs` passes (pointers, design system, retired specs).
- orders.md states: the first screen and its order; the steps table; the "by convoy" rule with its reason, that the server still accepts what is left out and that a player who wants the sea route with their own fleets orders the move and the convoy; coast rows; "Needs a convoy"; the wait on a fresh step and why; the draft keys; 13 taps, at most 45 seconds, worst case 21; the "Retreat phases" sentence; and that where the action area is not stuck a second tap can still reach "Submit orders", accepted because changing an order takes the submission back.
- design-system.md: the "Picker step" row names the buttons, headings, `.picker__*` classes and the two partials; the wait is written down as not a transition: it shows no motion and stays on for a person who asks for less; the reused `.confirm__actions` and `.result-group__title`.
- gem-boundary.md: the picker asks for the army's legal orders on the position without its power's fleets, made with the remove edit.
- CHANGELOG.md: one line under "Unreleased".

**Implements:** FR-6 | **Satisfies:** FR-6
**Depends on:** T1, T3
**Wave:** 5

Commit: `docs(398): record the new order screens`.

### Task T6: Pull request media

**Files:**
- Create: `spec/system/fewer_taps_media_spec.rb`

**Interfaces:**
- Consumes: `media.screenshot(name)`, `media.frame(name)`, `media.finish(name)`.
- Produces: pictures in `tmp/pr-media/` for `bin/pr-media`.

**Test cases:**
- `films the first screens` (`media: true`) — an army with a "by convoy" row, a fleet with two coasts, a retreat, and a short clip of two two-tap moves.

**Implements:** FR-1 | **Satisfies:** AC-1.3
**Depends on:** T3
**Wave:** 5

Commit: `test(398): capture the new screens for the pull request`.

## Wave 6: Integration Verification

**Implements:** All FRs | **Satisfies:** All ACs
**Depends on:** All earlier waves
**Wave:** 6

- Merge `origin/main`, run `mise x -- bundle install`, and check the stylesheet weight.
- `mise x -- bundle exec rubocop` is clean.
- In the iOS simulator, open a picker page and check that taps work after the wait: the offscreen WebKit probe showed the wait taking hold, not ending by itself.
- Ask the coordinator for the slot, run `mise x -- bundle exec rspec`, send "slot released" with the SHA and result.
- Check every criterion against evidence.
- Then: the implementation review, delete `docs/specs/398-fewer-order-taps/`, push, draft pull request with the taps table, the guide list (`guide/capture/scenes/players_spec.rb`, `guide/capture/montage.rb` steps picked by index, `guide/storyboard.md`, `guide/index.html`, videos 00, 02, 05) and `Closes #398`, media, CI, ready.

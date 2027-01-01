# Implementation Plan: Shorter seat and host pages after a reveal

**Goal:** Fold and reorder the seat and host pages as the Issue #396 ruling says, and keep what a person opened through a redraw.
**Spec:** web/docs/specs/396-shorter-pages/spec.md
**Created:** 2027-01-01

All paths below are under `web/`. Run commands from `web/` with `mise x -- bundle exec …`.

## Global Constraints

- The stylesheets stay within 34,816 bytes in total and `styleguide.css` within 6,144. Today 34,517. If it cannot fit, stop and raise it with the numbers.
- No inline style attribute, no `!important`, no new dependency, no new route, no new database query per power or per phase.
- Nothing is removed from either page; the status list and "Reveal orders" move.
- Summaries count only the revealed results drawn inside their section, and, for "Seats", the seats listed inside it. Nothing reads the open phase.
- Comments and tests give the reason or point at a document and heading. No spec, criterion or Issue numbers in code or tests.
- Targeted runs need no slot. The full suite or `spec/system` needs the coordinator's slot, asked for first and released afterwards with the SHA and result.
- Lint: `mise x -- bundle exec rubocop` reports no offenses. Suite: `mise x -- bundle exec rspec` reports 0 failures.
- A live page is checked after a refresh with `server_holds` and `confirmed` (spec/support/cable_streams.rb), never `connected(n)`.

## Review Focus

1. **The redraw rule listens for the wrong thing.** Turbo 8 reports a removed attribute as `mutationType` `"remove"` (not `"removed"`), and `toggle` fires for the page's own opening too, so the script reads `click`. Pinned in T1: "keeps a section a person opened through a redraw" and "lets the page close a section it opened itself".
2. **A morph recreates a moved section.** A flag banner inserted above, or a reveal that reorders the host's groups, could replace the element and lose the note of who opened it. Pinned in T3: "keeps what the host opened when a flag arrives and when the next reveal reorders the groups".
3. **A results page gets folded.** The partial is shared with the seat, host and replaced results pages. Pinned in T2: "draws no closed section on the results pages".
4. **Own power first and open.** The maintainer made it a rule. Pinned in T2: "draws the seat's own group first and outside every closed section".
5. **A row or control goes missing in the move.** Pinned in T2 and T3: "keeps every row" and "keeps every control of the host page".

## Wave 0: Contracts and Stubs

### Task T0: The summary words

**Implements:** FR-2
**Files:** create `app/helpers/fold_helper.rb`, `spec/helpers/fold_helper_spec.rb`
**Interfaces:**
- Consumes: `OutcomeHelper#outcome_tags(row)`, `OutcomeHelper#outcome_words(kind)`, `OutcomeHelper::OUTCOME_WORDS`, `PhaseResults::Group`, `Absence::Note`.
- Produces, all in `module FoldHelper` (`include OutcomeHelper`):
  - `own_group_first(groups, power)` → Array of groups, `power`'s first; unchanged when `power` is nil or has no group
  - `power_summary(group, note)` → String; `note` is an `Absence::Note` or nil
  - `other_powers_summary(groups, absence)` → String; `absence` answers `note_for(power)`, and may be nil
  - `phases_summary(count)` → String
  - `seats_summary(seats)` → String; `seats` is a Hash of power id to `Seat`, and a power with no held seat counts as not held
  - `game_change_summary(edit:, draw:, reopen:, retire:)` → String of the true ones, "" for none

**Test cases:** the code below.

**Depends on:** nothing
**Wave:** 0

```ruby
# app/helpers/fold_helper.rb (stub)
# The words a closed section shows after its name. Each counts only what is drawn inside.
module FoldHelper
  include OutcomeHelper

  def own_group_first(groups, power) = raise(NotImplementedError)
  def power_summary(group, note) = raise(NotImplementedError)
  def other_powers_summary(groups, absence) = raise(NotImplementedError)
  def phases_summary(count) = raise(NotImplementedError)
  def seats_summary(seats) = raise(NotImplementedError)
  def game_change_summary(edit:, draw:, reopen:, retire:) = raise(NotImplementedError)
end
```

```ruby
# spec/helpers/fold_helper_spec.rb
require "rails_helper"

RSpec.describe FoldHelper, type: :helper do
  def row(result, dislodged: false, changed: false)
    PhaseResults::Row.new(order: {}, power: "england", province: "lon", unit: nil, result: result, submitted: true, dislodged: dislodged, changed: changed)
  end

  def group(power, *rows) = PhaseResults::Group.new(power: power, rows: rows)

  let(:entered) { Absence::Note.new("england", :host, nil, nil) }
  let(:nobody) { double(note_for: nil) }

  describe "#power_summary" do
    it "counts each tag word, dislodged first and the rest in the tag table's order" do
      rows = [ row("held"), row("held"), row("bounced"), row("held", dislodged: true), row("cut", dislodged: true) ]

      expect(helper.power_summary(group("england", *rows), nil)).to eq("2 dislodged, 1 bounced, 2 held, 1 support cut")
    end

    it "says no orders for a group with no rows" do
      expect(helper.power_summary(group("england"), nil)).to eq("no orders")
    end

    it "ends with the changed rows and then the host's entry" do
      expect(helper.power_summary(group("england", row("held", changed: true)), entered)).to eq("1 held, 1 changed, entered by the host")
    end

    it "says nothing of a note that is not the host's" do
      silent = Absence::Note.new("england", :silent, :held, nil)

      expect(helper.power_summary(group("england", row("held")), silent)).to eq("1 held")
    end
  end

  describe "#other_powers_summary" do
    it "counts the groups and their rows, in the singular for one" do
      expect(helper.other_powers_summary([ group("austria", row("held")) ], nobody)).to eq("1 power, 1 order")
      expect(helper.other_powers_summary([ group("austria", row("held")), group("italy", row("held"), row("bounced")) ], nil))
        .to eq("2 powers, 3 orders")
    end

    it "adds the dislodged rows and the host's entry when there are any" do
      absence = double
      allow(absence).to receive(:note_for) { |power| entered if power == "england" }
      groups = [ group("austria", row("held", dislodged: true)), group("england") ]

      expect(helper.other_powers_summary(groups, absence)).to eq("2 powers, 1 order, 1 dislodged, entered by the host")
    end
  end

  describe "#own_group_first" do
    let(:groups) { %w[austria england france].map { |power| group(power) } }

    it "moves the power's group to the front and keeps the order of the rest" do
      expect(helper.own_group_first(groups, "france").map(&:power)).to eq(%w[france austria england])
    end

    it "changes nothing without a power, or for a power with no group" do
      expect(helper.own_group_first(groups, nil)).to eq(groups)
      expect(helper.own_group_first(groups, "italy")).to eq(groups)
    end
  end

  it "counts the earlier phases" do
    expect([ helper.phases_summary(1), helper.phases_summary(4) ]).to eq([ "1 phase", "4 phases" ])
  end

  it "counts the seats a player has, and the rest only when there are any" do
    held = ->(count) { RulesEngine.powers.first(count).to_h { |power| [ power.id.to_s, double(held?: true) ] } }

    expect(helper.seats_summary(held.call(7))).to eq("7 held")
    expect(helper.seats_summary(held.call(5).merge("turkey" => double(held?: false)))).to eq("5 held, 2 not held")
  end

  it "names the controls inside the last section, and none when there is none" do
    expect(helper.game_change_summary(edit: true, draw: true, reopen: true, retire: true)).to eq("edit the board, draw, reopen, retire")
    expect(helper.game_change_summary(edit: false, draw: false, reopen: true, retire: true)).to eq("reopen, retire")
    expect(helper.game_change_summary(edit: false, draw: false, reopen: false, retire: false)).to eq("")
  end
end
```

Run `mise x -- bundle exec rspec spec/helpers/fold_helper_spec.rb` and confirm every example FAILS with `NotImplementedError` (any other error means the spec itself is wrong). Commit: `test(396): add the summary word contracts`. Then implement the helper until they pass and commit `feat(396): word the closed sections' summaries`.

## Wave 1: The closed section

### Task T1: One closed section, its styles and what a redraw keeps

**Files:**
- Create: `app/views/shared/_fold.html.erb`, `spec/system/shorter_pages_spec.rb`
- Modify: `app/assets/stylesheets/components.css`, `app/javascript/application.js`, `app/views/board_flags/_check.html.erb`, `app/views/board_maps/_words.html.erb`, `app/views/styleguide/show.html.erb`, `app/helpers/fold_helper.rb`, `docs/design-system.md`, `docs/behavior/live-updates.md`, `spec/styles/touch_rules_spec.rb`, `spec/requests/styleguide_spec.rb`, `spec/support/system.rb`

**Interfaces:**
- Consumes: nothing.
- Produces:
  - `render layout: "shared/fold", locals: { id:, heading:, summary: }` with the body as the block; optional `open:` (false) and `heading_class:`. It draws `details.fold.fold--box#<id>` > `summary` > `h3` (heading) and `span` (summary words), then the body.
  - The board check's `details` gets `id="<id_prefix>-fold"` and class `fold`; the board words' gets `id="board-words"` and class `fold`. Neither is boxed, so they look as today.
  - CSS: `.fold > summary` (`min-height: var(--tap-min)`, block padding, pointer), `.fold > summary :is(h2, h3) { display: inline }` (the summary's heading only: a heading inside the body keeps its spacing), `.fold--box` added to the shared boxes list, `.fold--box > summary` inline padding, `.fold--box > :not(summary)` margin. It replaces the rules of `.board-check summary`, `.board-check h2` and `.board-words summary`; `.fold > summary` replaces `.board-check summary` in the long-press list.
  - `application.js`: a `WeakSet` of the `details` a person opened. A `click` listener on `document` finds `event.target.closest("summary")`; the click comes before the toggle, so a closed section is added and an open one removed. Enter and Space send a click too; the page's own opening sends none. A `turbo:before-morph-attribute` listener calls `preventDefault()` when `attributeName` is `"open"`, `mutationType` is `"remove"` and `event.target` is in the set. A `WeakSet` holds no element alive, so a section that leaves the page goes with it, and nothing has to clear it.
  - The headings the code points at: "Closed section" in `docs/design-system.md` (with its catalogue row; `fold_helper.rb`'s comment then names it) and "What a redraw keeps" in `docs/behavior/live-updates.md` (`application.js` names it). Both are written here, so `spec/docs/doc_pointers_spec.rb` passes at every commit.
  - `open_section(id)` in `spec/support/system.rb` (included for system specs): waits for `details#<id>` and clicks its summary unless it is open.

**Test cases:**
- `stylesheet weight` (existing, `spec/styles/stylesheet_rules_spec.rb`) — Given the new rules, when measured, then total ≤ 34,816. Measure first and record the number in the commit message.
- `turns off text selection on exactly the tappable components` — Given the list with `.fold > summary` for `.board-check summary`, then it passes.
- `keeps a section a person opened through a redraw` — Given a seat page with "Check the board" opened by a tap, when the page is redrawn in place by a refused flag (the field's `maxlength` removed first, then a note of 141 characters), then the danger banner shows and the section is still open.
- `keeps a section opened from the keyboard` — Given it opened with Enter on the summary, when a live refresh arrives, then still open. Space closes it again.
- `lets the page close a section it opened itself` — Given a section drawn open by the server and never tapped, when a redraw draws it closed, then it is closed.
- `keeps what is opened on the board map page` — Given "The board in words" opened, when the reveal refreshes the page, then still open.
- `opens and closes with scripts off` — Given `Emulation.setScriptExecutionDisabled`, when the summary is clicked twice, then the details opens and closes. Reset the emulation in an `ensure`.
- `draws each closed section as a native disclosure with a heading and a full tap target` — Given the seat page, then each `details` has an `id`, no `role` on it or its summary, a heading inside its summary, and a summary at least 44 pixels tall.
- `catalogues the closed section` — Given `/styleguide`, then it has `data-component="fold"` with one boxed section, and `docs/design-system.md` has its catalogue row.

**Implements:** FR-1, FR-3 | **Satisfies:** AC-3.6, AC-4.3, AC-4.4, AC-4.5
**Depends on:** T0
**Wave:** 1

Commit: `feat(396): add the closed section and keep what a person opened`.

## Wave 2: Results

### Task T2: Own power first, and the folded results

**Files:**
- Create: `spec/requests/shorter_pages_spec.rb`
- Modify: `app/views/results/_section.html.erb`, `app/views/results/_group.html.erb`, `app/views/games/show.html.erb`, `app/views/results/show.html.erb`, and any spec of the seat page or results partials that the change breaks, `spec/requests/results_spec.rb` first: "the tag words in page order" is read on four views from France's phone, so the seat page and the seat results page get their own expected order with France first (not `match_array`)

**Interfaces:**
- Consumes: T0's helpers; T1's `shared/_fold`.
- Produces:
  - `results/_section` locals gain `own:` (power id String or nil, default nil) and `fold:` (Boolean, default false). `games/show` passes `own: @seat.power, fold: true`; `results/show` passes `own: @seat.power`; T3 passes `fold: true` for the host.
  - `results/_group` locals gain `summary:` (String or nil). With one, the section's heading and body are inside `shared/_fold` with `id: "results-<power>"`, `heading_class: "result-group__title"`, `open: group.dislodged?`, and there is no second `h3`. Without one it draws as today.
  - Seat page (`kind: :seat`, `fold:`): the own group; or, with none, `<p>` "<Power> had no orders in this phase."; then the other groups inside a fold `id: "other-powers"`, heading "The other powers", summary `other_powers_summary`, only when there are other groups; then, when `earlier.any?`, a fold `id: "earlier-results"`, heading "Earlier results", summary `phases_summary`.
  - Host page (`kind: :host`, `fold:`): each group with `summary: power_summary(group, note)`; after them, when there is a group, `link_to "Read every power's results", game_host_results_path(game.public_id, results.phase.number), class: "button button--secondary"`.

**Test cases:** in `spec/requests/shorter_pages_spec.rb` unless said.
- `draws the seat's own group first and outside every closed section` — Given France's seat after a movement reveal, when the seat page is drawn, then the first `[data-power]` is `france` and it has no `details` ancestor.
- `puts every other group in one closed section, in the gem's order` — then `details#other-powers` has no `open`, holds the six other powers in order, and its summary reads "6 powers, <m> orders".
- `keeps every row` — then the count of result rows equals the count on the seat results page.
- `shows a seat's own dislodged unit without opening anything` — Given a dislodged unit, then its "Dislodged" tag has no `details` ancestor.
- `says a power with no group had no orders` — Given a retreat reveal where the seat had nothing, then the sentence comes before `details#other-powers`. Given no group at all, then the sentence and no closed section.
- `counts the earlier phases in their closed section` — Given two revealed phases, "1 phase" and one link; given one, no `details#earlier-results`.
- `folds the results of a game that is over the same way` — Given a drawn game.
- `puts the seat's own group first on its results page, all open` — Given `/phases/1/results` for France, then the order is france then the gem's order, and no `details`.
- `draws no closed section on the results pages` — Given the host's results page and a replaced results page, then no `details` inside `[data-results]` and the gem's or reading order as today.

**Implements:** FR-1, FR-2 | **Satisfies:** AC-1.1 to AC-1.7, AC-1.9
**Depends on:** T1
**Wave:** 2

Commit: `feat(396): show a player their own results first and fold the rest`.

## Wave 3: The host page

### Task T3: Reveal on top and the folded controls

**Files:**
- Modify: `app/views/hosts/show.html.erb`, `app/views/step_ins/_entry.html.erb`, `spec/requests/shorter_pages_spec.rb`, `spec/system/shorter_pages_spec.rb`, and the request specs that read `.host-section` (`absent_step_in_spec`, `step_in_reissue_spec`, `host_results_spec`, `seat_callout_spec`, `seat_status_pages_spec`, `phase_pages_spec`, `absent_host_page_spec`, `retired_pages_spec`, `draw_spec`, as they fail: a second `.host-section` now comes first, so a spec that means the "Host" section names it by `aria-labelledby`)

**Interfaces:**
- Consumes: T2's `fold:` on `results/_section`; T0's `seats_summary`, `game_change_summary`; T1's `shared/_fold` and `open_section`.
- Produces:
  - After the flag banners, unless over: `section.host-section.stack[aria-labelledby=reveal-heading]` with `h2#reveal-heading` "Reveal", `phases/status` (level 3) and "Reveal orders".
  - The "Host" section (`aria-labelledby=host-heading`): "Game history"; the joining block as today; fold `id: "seats"`, heading "Seats", `open: @game.open?`, summary `seats_summary(@seats)`, body the list and the stand-in paragraph; unless over, fold `id: "step-in"`, heading "Step into a seat", summary "order for a player who can't"; fold `id: "change-game"`, heading "Change or end the game", body "Edit the board", "Declare a draw after …", "Reopen …", "Retire this game", drawn only when `game_change_summary` is not "".
  - `step_ins/_entry` loses its `h3`.

**Test cases:**
- `puts Reveal above the results, once` — Given phase 1 revealed, phase 2 revealed and then reopened, and a board flag raised in phase 2, then the order is: "Your own seat", the reopening notice, the flag banner, the `#reveal-heading` section, `[data-results]`, the "Host" section. The Reveal section holds `#seat-status` and "Reveal orders"; the "Host" section holds neither.
- `keeps the turn block's Review and reveal` — Given nobody left to submit, then the turn block comes before the Reveal section, and both ways to the reveal are there.
- `has no Reveal block in a game that is over`.
- `folds each power's results, open only where a unit was dislodged` — then `details#results-<power>` in reading order, each summary with the badge and `power_summary`, `open` only on a dislodged one; banners outside every `details`.
- `says no orders, changed rows and the host's entry in a power's summary` — Given a reopened and re-revealed phase, and a stepped-in unheld power.
- `links every power's results below the groups` — and no link when there is no group.
- `keeps every control of the host page` — Given an open game with a revealed phase, then Reissue rows, Step in rows, Edit the board, Declare a draw, Reopen, Retire and Game history are all present, each in its place above.
- `keeps Seats open while joining is open` — and closed once joining is closed.
- `names only the controls it offers` — Given a retired game and a won game.
- `keeps what the host opened when a flag arrives and when the next reveal reorders the groups` (system) — Given a power's group and "Seats" opened, when a seat raises a flag, then both open; when the next reveal moves another group first, then the opened group is still open.
- `draws every closed section as a native disclosure on both pages` (system) — Given a seat page and a host page that both have results, then every `details` on each has an `id`, no `role`, a heading in its summary and a summary at least 44 pixels tall.
- `keeps The other powers open through the next reveal` (system) — Given a seat's "The other powers" opened, when the host reveals the next phase, then it is open and holds the new results.
- `closes Seats the page had opened once joining is closed` (system) — Given the host page with Seats untouched, when joining closes and a flag refreshes the page, then Seats is closed.

**Implements:** FR-1, FR-2, FR-3 | **Satisfies:** AC-2.1, AC-2.3 to AC-2.8, AC-3.1 to AC-3.5, AC-4.1, AC-4.2, AC-4.4
**Depends on:** T2
**Wave:** 3

Commit: `feat(396): put Reveal at the top of the host page and fold the rest`.

## Wave 4: The browser

### Task T4: Heights, first screen and the system specs that now need a step

**Files:**
- Modify: `spec/system/shorter_pages_spec.rb` and each system spec that fails because its target is now inside a closed section (add `open_section(id)`; change no assertion's meaning)

**Interfaces:**
- Consumes: `open_section(id)`, `with_viewport(390, 844)`, `WholeGame` support.
- Produces: nothing.

**Test cases:**
- `holds the seat page to two and a half screens` — Given the first movement phase from the start revealed, seven seats held, at 390 by 844, then `document.documentElement.scrollHeight` ≤ 2110.
- `holds the host page to two and a half screens` — same state, joining closed.
- `shows Reveal orders on the host's first screen` — same state, host holds a seat, with a game name and without: the button's bottom ≤ 844.
- First turn, reported and not asserted beyond being on the page: a temporary probe outside the repository measures the button's bottom edge with the host seat submitted and the others not joined, with `main`'s turn block words, and with #408's once it is merged. The numbers go to the coordinator and into the pull request.
- Find the broken specs by running each system spec file that the Grep for `Reissue seat|Step in|Edit the board|Reopen|Declare a draw|Retire|result-group|data-results|Earlier results` lists, one run at a time. The full suite in T6 is the proof that none is left, except for `media: true` examples, which run only with `MEDIA=1` (`spec/support/media.rb`).
- Run, one at a time with `MEDIA=1`, each media spec that the same Grep lists, among them `retire_game_media_spec`, `reopen_media_spec`, `history_media_spec` and `over_game_live_media_spec`, and add the opening step where a control is now folded.

**Implements:** FR-1 | **Satisfies:** AC-1.8, AC-2.2, AC-2.9
**Depends on:** T3
**Wave:** 4

Commit: `test(396): hold the page heights and open sections where specs use them`.

## Wave 5: Documents and media

### Task T5: Fold the rules into the documents

**Files:**
- Modify: `docs/behavior/results-and-history.md`, `docs/behavior/live-updates.md`, `docs/behavior/board.md`, `docs/behavior/orders.md`, `docs/behavior/access.md`, `docs/behavior/phase-lifecycle.md`, `docs/behavior/games-and-joining.md` (each only where a sentence changes), `CHANGELOG.md`
- Create: `spec/system/shorter_pages_media_spec.rb`

**Interfaces:**
- Consumes: the behavior of T1 to T4.
- Produces: nothing new to point at: "Closed section" and "What a redraw keeps" exist since T1, and this task completes what they and the other documents say.

**Test cases:**
- `doc pointers` (existing, `spec/docs/doc_pointers_spec.rb`) — every pointer leads to a real heading.
- `shorter pages media` (`media: true`) — stills at 390 of the seat page (closed and "The other powers" open), the host page (folded, a power open, the controls open), the seat results page with own power first, and a retreat turn with a dislodged unit; one short GIF of a section staying open through a reveal. Check every still by eye.

**Implements:** FR-1, FR-3 | **Satisfies:** AC-4.1
**Depends on:** T4
**Wave:** 5

Commit: `docs(396): state how the seat and host pages fold`.

## Wave 6: Integration Verification

**Implements:** All FRs | **Satisfies:** All ACs
**Depends on:** All earlier waves
**Wave:** 6

- Merge `origin/main`, run `bundle install`, then rubocop and `bin/brakeman --no-pager`.
- Ask for the slot, run the full suite, send "slot released" with the SHA and result.
- Check every acceptance criterion against evidence, and re-measure the five game states for the pull request's before and after heights.
- Implementation review (Opus, high, read-only), then delete `docs/specs/396-shorter-pages/`, push, open the draft pull request (`Closes #396`, the heights, the guide list, the VoiceOver check for the maintainer), publish media with `bin/pr-media`, wait for CI, `gh pr ready`.

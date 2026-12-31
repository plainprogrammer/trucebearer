# Implementation Plan: the board map link on an ended game's seat page

**Goal:** The seat page of every over game has a "See the board map" button.
**Spec:** web/docs/specs/393-ended-game-map-link/spec.md
**Created:** 2026-12-31

## Global Constraints

- Touch `web/` only. Never touch `web/app/models/board_map.rb` (Issue #403). In `board.md` edit only the "Where it is opened from" point.
- The words are "See the board map", written once in one partial. No new route, controller, model, stored data, script or CSS rule.
- Test first. Run from `web/`: `mise x -- bundle exec rspec <files>`. One test run at a time. The full suite needs the coordinator's slot; targeted files do not.
- System documents state present-tense facts; comments point at a document and heading, never at a spec or Issue number.
- A line under "Unreleased" in `web/CHANGELOG.md`.

## Review Focus

1. **The link on an open phase's seat page.** The order screen is the way in then. Pinned in T0: "has no link while a phase is open, a reopened won game included".
2. **A retired game never revealed.** It has no results and no "Game over" line, a separate shape of the page. Pinned in T0: "links a game retired before its first reveal, after the step-in notice and the history".
3. **A real overflow that a page-level check misses** (`.list` hides overflow). Pinned in T2: the link's own `scrollWidth` and right edge are measured.
4. **A live redraw leaving a stale link.** Pinned in T2: the over-game live spec sees the link go on a reopening.

## Wave 0: Contract tests

### Task T0: Request specs for the link

**Implements:** AC-1.1 to AC-1.5
**Files:** `web/spec/requests/board_map_spec.rb` (a new `describe` at the end)
**Interfaces:**
- Consumes: nothing.
- Produces: `GET /games/:public_id` holds `a.button.button--secondary.board-map-link[href="/games/:public_id/board"]` in `main`, outside `.app-actions`, exactly when the game is over.

**Test cases:**
- "links a game ended by win! / draw! after the standings and before the results" — one link, after `data-game-over` and `.sc-table`, before `data-results`.
- "links a game ended by win! / draw! and then retired" — the same, after the retired line.
- "links a game retired before its first reveal, after the step-in notice and the history" — no results at all.
- "links a game retired unfinished, before its results".
- "links a game retired on a reopened phase".
- "has no link while a phase is open, a reopened won game included".

The file's header comment names the seat page of an over game beside the order screen.

**Depends on:** nothing
**Wave:** 0

```ruby
  describe "the link on the seat page" do
    let(:seat_path) { "/games/#{id}" }

    def seat_page
      france_phone.get seat_path
      expect(france_phone.response).to have_http_status(:ok)
      page(france_phone)
    end

    def win!
      reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat",
                             ownership: centers.to_h { |center| [ center, :germany ] })
    end

    def draw!
      game.open_phase.reveal!
      game.declare_draw!(1)
    end

    # The one link, and where the given marks fall around it in the page's source.
    def expect_link_between(found, after:, before:)
      links = found.css("main a[href='#{path}']")
      expect(links.map { |a| [ a.text, a["class"] ] }).to eq([ [ "See the board map", "button button--secondary board-map-link" ] ])
      expect(found.css(".app-actions a[href='#{path}']")).to be_empty
      html = found.at_css("main").inner_html
      at = html.index(%(href="#{path}"))
      after.each { |mark| expect(html.index(mark)).to be < at, mark }
      before.each { |mark| expect(html.index(mark)).to be > at, mark }
    end

    %i[win! draw!].each do |ending|
      it "links a game ended by #{ending} after the standings and before the results" do
        send(ending)

        expect_link_between(seat_page, after: [ "data-game-over", "sc-table" ], before: [ "data-results" ])
      end

      it "links a game ended by #{ending} and then retired" do
        send(ending)
        game.retire!

        expect_link_between(seat_page, after: [ "data-retired", "data-game-over", "sc-table" ], before: [ "data-results" ])
      end
    end

    it "links a game retired before its first reveal, after the step-in notice and the history" do
      host.post "/games/#{id}/host/seats/france/phases/1/step-in"
      host.delete "/games/#{id}/host/seats/france/step-in"
      game.retire!

      found = seat_page

      expect(found.at_css("[data-results]")).to be_nil
      expect_link_between(found, after: [ "data-retired", "The host entered your orders", "#{seat_path}/history" ], before: [])
    end

    it "links a game retired unfinished, before its results" do
      game.open_phase.reveal!
      game.retire!

      expect_link_between(seat_page, after: [ "data-retired", "#{seat_path}/history" ], before: [ "data-results" ])
    end

    it "links a game retired on a reopened phase" do
      game.open_phase.reveal!
      game.reopen_latest!(1)
      game.retire!

      expect_link_between(seat_page, after: [ "data-retired", "#{seat_path}/history" ], before: [])
    end

    it "has no link while a phase is open, a reopened won game included" do
      expect(seat_page.css("a[href='#{path}']")).to be_empty

      win!
      game.reload.reopen_latest!(1)

      expect(seat_page.css("a[href='#{path}']")).to be_empty
    end
  end
```

Run `mise x -- bundle exec rspec spec/requests/board_map_spec.rb` and see the new examples that expect a link FAIL. Commit: `test(393): the seat page of an over game links the board map`.

## Wave 1: The link

### Task T1: Share the partial and draw it on the seat page

**Files:**
- Move: `web/app/views/seat_orders/_map_link.html.erb` to `web/app/views/shared/_map_link.html.erb` (`git mv`); its comment then names both places it is drawn.
- Modify: `web/app/views/seat_orders/show.html.erb` (its two renders name `shared/map_link`)
- Modify: `web/app/views/games/show.html.erb`: one line, `render "shared/map_link", game: @game`, inside `if @over`, after the inner `if @phase.open?` / `else` block ends and before the results section. The comment at the top of that branch, which lists what an over game's page holds, gains the map link.

**Interfaces:**
- Consumes: T0's contract.
- Produces: partial `shared/map_link`, local `game` (a `Game`).

**Test cases:**
- T0's examples pass; the "the link on the order screen" examples in the same file still pass.

**Implements:** AC-1.1 to AC-1.5
**Depends on:** T0
**Wave:** 1

## Wave 2: The browser, the documents, the media

### Task T2: Browser specs

**Files:**
- Modify: `web/spec/system/board_map_spec.rb`, `web/spec/system/over_game_live_spec.rb`

**Interfaces:**
- Consumes: the link "See the board map" on the seat page.
- Produces: nothing.

Setup, for both files: require and include `ResultsFixtures` where `reveal_position!` is used. An over game has no open phase and a retired one takes no new seat, so each example takes the seat token first, then ends or retires the game, then opens the seat link itself (not `sit_down`). A won game and a game retired before it ended are separate games, so one example for each.

**Test cases:**
- "shows the link as a full target that fits, on a won game" and "... on a retired game" — at 390 px, after waiting for the link (`evaluate_script` does not wait): the link's height is at least 43.5, its `scrollWidth <= clientWidth`, its right edge is within the viewport's width, and the page does not scroll sideways. The page-level check alone is not enough, because `.list` hides overflow.
- "goes from an over game's seat page to the map and back, by its button and by Back" — link clicks only after the first load (the pattern in `reopen_live_spec.rb`). Click "See the board map", wait for h1 "Board map", see `.phase-header__title` match `/final board/i` (the stylesheet capitalizes it), click "Back to your seat", wait for h1 "You hold France". Click the link again, wait for h1 "Board map", `page.go_back`, wait for h1 "You hold France", then see the link and no `img.board-map`.
- In "refreshes the seat, host, history and results pages without a reload": the seat phone has the link before the reopening; after `expect_seat_or_host_page` (which waits for what only the fresh page has) it has no such link.

**Implements:** AC-1.6, AC-2.1, AC-2.2, AC-2.3
**Depends on:** T1
**Wave:** 2

### Task T3: Documents and changelog

**Files:**
- Modify: `web/docs/behavior/board.md` ("The board map", the "Where it is opened from" point only: the order screen of an open phase and the seat page of an over game have the button; a stepped-in order screen and an open phase's seat page have none, each with its reason)
- Modify: `web/docs/behavior/phase-lifecycle.md` (the "A game that ended" point, the "Every page says so" seat page list, and "Its map stays")
- Modify: `web/docs/design-system.md` (the components table row and the "Board map" paragraph: partial `shared/_map_link`, on the order screen and an over game's seat page)
- Modify: `web/spec/support/secrecy_routes.rb` (the `why` of `GET /games/:public_id` mentions the board map link of an over game)
- Modify: `web/CHANGELOG.md` ("Unreleased", "Added")

**Interfaces:** none.

**Test cases:**
- `spec/docs/` passes (pointers lead to real headings; no retired-spec reference).
- No document still says that no page links to an over game's map.

**Implements:** AC-3.1
**Depends on:** T1
**Wave:** 2

### Task T4: Pull request media

**Files:**
- Modify: `web/spec/system/board_map_media_spec.rb` (the header comment names the seat page of an over game; more media: a won game's seat page screenshot, a retired game's seat page screenshot, and a short GIF from the seat page to the map and back; separate games, set up as in T2)

**Interfaces:**
- Consumes: the link on the seat page; the `media` helper.
- Produces: nothing.

**Test cases:**
- With `MEDIA=1` the example passes and writes the files; look at each still by eye. Without it the example is not run.

**Implements:** the spec's "pull request media" contract
**Depends on:** T1
**Wave:** 2

## Wave 3: Verification

**Implements:** all | **Satisfies:** all ACs
**Depends on:** all earlier waves
**Wave:** 3

- Targeted run: `spec/requests/board_map_spec.rb spec/requests/retired_pages_spec.rb spec/requests/order_secrecy_spec.rb spec/requests/adjustment_phase_pages_spec.rb spec/requests/history_spec.rb spec/system/board_map_spec.rb spec/system/over_game_live_spec.rb spec/system/result_notes_spec.rb spec/system/retire_game_spec.rb spec/docs`, all green.
- `mise x -- bin/rubocop`, no offenses.
- Implementation review (opus, high).
- Fold is done by T3; delete the spec folder in the shipping pull request.
- Ask for the slot, run the full suite once (`mise x -- bundle exec rspec`), report the SHA and result.

# Plan 181: Claimed seats on the home page

**Spec:** `web/docs/specs/181-claimed-seats-home/spec.md` v1.0.1 (approved at 1.0.0; the 1.0.1 patch at planning needs Gate B). **Branch:** `web/181-claimed-seats-home`. All paths are under `web/`.

## Goal

A signed-in account sees the games it holds a claimed seat in under "Your games", with no cookie of those games. One new private method in `ResumableGames`, named last in `SOURCES`; no route, view, model or stylesheet changes (spec FR-4). Everything else is tests, spec wording, and documents.

Gates: Simplicity (one method, one small shared helper), Anti-abstraction (no wrapper class; the merge in `resumable_games` is reused as is), Integration-first (the request spec is written first and fails for the right reason before any code).

## Phase 1: the source, test first

**Implements** D1 to D7, FR-1 to FR-3. **Satisfies** AC-1.1 to AC-1.6, AC-2.1 to AC-2.4, AC-3.1 to AC-3.3, AC-4.1, AC-4.2, AC-5.1.
**Files:** create `spec/requests/home_claimed_seats_spec.rb`; edit `spec/requests/claimed_seat_access_spec.rb`, `spec/requests/resumable_games_sources_spec.rb`, `spec/requests/over_game_spec.rb`, `app/controllers/concerns/resumable_games.rb`. The three existing specs that pin the old behaviour are changed in 1a with the new one, so they are red first and every commit is green.

### 1a. The failing spec (written and run red first)

`spec/requests/home_claimed_seats_spec.rb`, `type: :request`, `require_relative "../support/rules_helpers"` and `include RulesHelpers` (for `rules_order`, `json_of`), `require_relative "../support/results_fixtures"` and `include ResultsFixtures` (for `reveal_position!`), with the helpers `page`, `hrefs`, `card_text`, `section_hrefs` and `seat_phone` copied from `home_games_spec.rb` (they are local `def`s there; `seat_phone` takes a `Started`, so AC-3.3 calls `get "/games/#{id}/seat-link", params: { token: }` directly), `cookie_lines` from `spec/support/responses.rb`, and `make_account`, `unique_email`, `sign_in_session`, `legacy_game`, `legacy_cookie_session` from `spec/support`. A claimed seat is made with `Game.start!(host: other, power: "england")`, `taken = game.take_seat!("france")`, `taken.first.claim_by(ann)` (the seat is `taken.first`, `Seat#claim_by`, as `claimed_seat_access_spec.rb` does). Examples, each named by its AC:

- AC-1.1: ann signed in on a fresh `sign_in_session(ann)`, `get "/"`: `hrefs == ["/games/#{id}"]`, card text includes "France" and the phase title (`game.current_phase.title`), not "You host this game"; `.empty-state` absent.
- AC-1.2: read `cookie_lines` of the home response first: none names `host_`, `seat_` or `step_in_`; then follow the href with the same phone: 200 and the body has `h1` "You hold France".
- AC-1.3: first assert ann's own phone lists the card, then a signed-out `open_session`, bob signed in, and ann's phone after the real `delete "/session/others"` from a second ann phone (as `claimed_seat_access_spec.rb:93` does): each `hrefs` is empty.
- AC-1.4: the claimed game made over the way `over_game_spec.rb:22` does it (`reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |c| [ c, :france ] })` for a win, or `reveal_position!(game, units: [], orders: [])` then `game.declare_draw!(1)`): the card is listed with the last phase's title.
- AC-1.5: two claimed games with `update_columns(created_at:)` apart: hrefs newest first.
- AC-1.6: a claimed game whose phases are removed with `game.phases.delete_all` (if a foreign key refuses, `Phase.where(game_id: game.id).delete_all` inside `Game.connection.disable_referential_integrity`): not listed, status 200, and the other claimed game still listed.
- AC-2.1: the account hosts a game (`Game.start!(host: ann, power: "germany")`, the host's seat is Germany) and `host_seat.claim_by(ann)`: one card, text has "You host this game" and "Germany", href `/games/#{id}`. Second example: ann hosts, claims `take_seat!("italy")`: one card, "You host this game", no "Italy", href `/games/#{id}/host`.
- AC-2.2: phone with `seat_phone(started)` cookie (France) and ann signed in on the same phone while ann claimed Italy of the same game: one card, "France".
- AC-2.3: `legacy_game`, `legacy.game.take_seat!("france").first.claim_by(ann)`; a `legacy_cookie_session(legacy)` signed in as ann: `section_hrefs(phone, "Claim your games") == ["/games/#{id}/host-link"]` and `section_hrefs(phone, "Your games")` empty; then a fresh `sign_in_session(ann)` with no cookie: `section_hrefs(phone, "Your games") == ["/games/#{id}"]`.
- AC-2.4: ann hosts game A (older) and claims a seat in game B (newer): hrefs `[B, A/host]`.
- AC-3.1: assert the card is listed on a fresh ann phone, then `delete "/account/seats/#{id}"` through ann's session (the real release), then a second fresh ann phone: empty. AC-3.2: the same with `game.reissue_seat!(seat)` in place of the release. AC-3.3: released seat plus a valid `seat_phone` cookie of that seat's token: listed.
- AC-4.1: the existing `count` lambda from `home_games_spec.rb` (regex `FROM "(?:games|seats|phases)"`): ann hosts 1 game and holds 1 claimed seat: `count == 5`; then 4 more of each: `count == 5` again; signed-out request: `count == 0`. The 5 is two for the hosted games, two for the claimed ones, one for the phases.
- AC-4.2: 41 claimed games (created_at one hour apart): the 40 newest, in order; and 40 hosted + 40 claimed give 80 cards.
- AC-5.1: first assert ann's card is listed; bob and carol hold seats in ann's claimed game (bob Italy, with `save_orders!` of `hold(:italy, :ven)` as `claimed_seat_access_spec.rb` does) and have emails; ann's `main` text does not include their emails, "Italy", the order's province text, or "Submitted".
- `over_game_spec.rb:281-294`: the bound `expect(sql.size).to be <= 5` becomes `<= 6` and its comment at `:290-291` says the claimed source adds its games and seats statements to the host's phone (spec 181 D5): that example's phone is signed in with two seat cookies, and today makes 5 (cookie 2, account 2, phases 1); the claimed source always runs its games query, so it makes 6 (the example is run to measure it, and the bound is the measured total).
- AC-4.3: met by `spec/requests/home_games_spec.rb` passing unchanged.
- Also in 1a: `claimed_seat_access_spec.rb:163` is rewritten ("lists a claimed game on a browser with no cookie of it, as the account's seat", card text "France", href `/games/#{id}`, and the signed-out half empty) and `resumable_games_sources_spec.rb` expects `%i[cookie_games account_games claimed_games extra_games]` with its header comment saying the claimed source is built (spec 181) and the extra source is a test-only fourth.

Run: `bundle exec rspec spec/requests/home_claimed_seats_spec.rb`. Expected red on main: AC-1.1, 1.2, 1.4, 1.5, 1.6, 2.3 (second half), 2.4, 4.1 (both counts), 4.2 (claimed), the rewritten `claimed_seat_access_spec` example and the sources example. Green already (guards, each first asserts its card is listed so it tests something): AC-2.1, 2.2, 3.3, the signed-out and other-account halves of 1.3. AC-3.1, 3.2, 1.3 (ended session) and 5.1 pass on main only if their first assertion (the card is listed) passes, which fails on main, so they are red too.

### 1b. The code

In `resumable_games.rb`:

```ruby
SOURCES = %i[cookie_games account_games claimed_games].freeze

# The games the signed-in account holds a claimed seat in, newest first, at most LIMIT (spec 181 D1). The claim is read as it is now, so a
# released or reissued seat is not here (D3). A game the claim list holds is left out, so it is on one list or the other (D7). Two queries:
# the games, with the account's claimed game ids as a subquery, and their seats, which host_seat and seat_of read.
def claimed_games
  return [] unless Current.account

  account_id = Current.account.id
  Game.where(id: Current.account.claimed_seats.select(:game_id)).where.not(id: claim_proof_games.map(&:id))
      .includes(:seats).order(created_at: :desc, id: :desc).limit(LIMIT)
      .map { |game| [ game, false, game.seats.find { |seat| seat.account_id == account_id } ] }
end

# The games a valid host_ cookie could claim (spec 043 D5), from the cookies already loaded: no query.
def claim_proof_games = @claim_proof_games ||= cookie_loaded.select { |game| cookie_proof(game) }
```

and `claimable_games` becomes `entries_for(claim_proof_games.map { |game| [ game, false, nil ] }, claim: true)`; `cookie_games` is unchanged. The top comment and the `SOURCES` comment are rewritten (the claimed source is built; spec 181). Style: `def claim_proof_games = (@claim_proof_games ||= ...)`, with parentheses. The comments avoid the words `saved_orders`, `SavedOrder`, `Submission`, `submitted?`, `ordered_count` and `orders_for` (`resume_secrecy_spec.rb:216-222` scans this file for them). Run the new spec until green, then `bundle exec rspec spec/requests`.

Commit: "List claimed seats on the home page (#181)".

## Phase 2: the comment and the secrecy text

**Satisfies** AC-6.1 (code part), AC-5.2. **Files:** `spec/support/secrecy_routes.rb`, `app/controllers/concerns/resumable_games.rb` (comments only).

- The top comment and the `SOURCES` comment of `resumable_games.rb` say the claimed source is built (spec 181), in the same words rule as 1b. (Phase 1b writes the code and its own comment; the two older comments are the only ones changed here.)
- `secrecy_routes.rb` `GET /` `why`: replace "the games the request's own verified seat cookies belong to" with the cookies and "the signed-in account's own hosted and claimed games"; keep "cookies", "never an order" and "name", which `resume_secrecy_spec.rb:209` reads.
- Run `bundle exec rspec spec/requests`.

Commit: "Say the home page lists claimed seats in the secrecy table (#181)".

## Phase 3: spec wording, README, CHANGELOG, amendment tests

**Satisfies** AC-6.1. **Files:** `spec/docs/spec_amendments_spec.rb`, `docs/specs/044-claim-seat/spec.md`, `docs/specs/028-resume-game/spec.md`, `docs/specs/043-host-accounts/spec.md`, `README.md`, `CHANGELOG.md`.

### 3a. Test first (`spec/docs/spec_amendments_spec.rb`)
Add, next to the spec 044 example (in `spec/docs/`, where the file is), one example "records spec 181's changes to specs 044, 028 and 043 (spec 181 AC-6.1)":

```ruby
it "records claimed seats on the home page in specs 044, 028 and 043 and in the documents (spec 181 AC-6.1)" do
  docs = Pathname.new(File.expand_path("../../docs/specs", __dir__))
  text = ->(dir) { File.read(docs.join(dir, "spec.md")) }
  rows = { "044-claim-seat" => [ "1.1.0", %w[D12 AC-8.1 FR-5] ], "028-resume-game" => [ "1.5.0", %w[D2 AC-3.7 seat_of] ], "043-host-accounts" => [ "1.1.1", %w[D6 D10] ] }
  rows.each do |dir, (version, mentions)|
    line = text.call(dir).lines.find { |l| l.start_with?("| #{version} |") }
    expect(line).to include("spec 181"), dir
    mentions.each { |item| expect(line).to include(item), "#{dir}: #{item}" }
    expect(Gem::Version.new(text.call(dir)[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version), dir
  end
  [ "Then that game is not listed", "A game the browser has no cookie of is never listed by the account", "left to a later Issue", "`ResumableGames` is not edited",
    "The home page lists a claimed seat only for a game a cookie", "Claimed seats on the home page (D12).", "on the home page or anywhere" ].each do |old|
    expect(text.call("044-claim-seat")).not_to include(old), old
  end
  expect(text.call("028-resume-game")).not_to include("is never listed by the account")
  changelog = File.read(File.expand_path("../../CHANGELOG.md", __dir__))
  expect(changelog[/## Unreleased.*?(?=\n## \d)/m].to_s).to include("#181")
  readme = File.read(File.expand_path("../../README.md", __dir__))
  expect(readme[/## Coming back to a game.*?(?=\n## )/m].to_s).to include("claimed")
  expect(readme[/\*\*Claiming a seat\.\*\*.*$/].to_s).to include("home page")
end
```
The 028 row must not contain "spec 043", "spec 044", "spec 046", "spec 121" (the finders at `spec_amendments_spec.rb:626`, `:697-702`, `:218`, `:281` take the first row holding those words); it names "spec 181 (#181)", D2, AC-3.7 and `seat_of`. The 044 and 043 rows may cite spec 181 and may not be found by those finders (their directories are not in the lists at `:623-632` or `:680-692`). Run: red (rows missing).

### 3b. The edits
- **Spec 044** (to 1.1.0, row "Amended by spec 181 (claimed seats on the home page, #181), at the maintainer's request: **D12, AC-8.1, FR-5** ..."): Non-Goals last bullet drops "on the home page or"; D12 rewritten (claimed seats are listed without a cookie by `ResumableGames`' claimed source; the stale-cookie and host-cookie cases of AC-8.2 stand; the account page's "Open" stays as another way); AC-8.1 reversed ("... Then that game is listed under "Your games" (spec 181)"); FR-5 rewritten; Known-limits line "The home page lists a claimed seat only for a game a cookie of the browser names (D12)" removed; Out of Scope line "Claimed seats on the home page (D12)." removed. Version line, Last Updated.
- **Spec 028** (to 1.5.0): D2 step 2's parenthetical and step 4 ("at most three queries" becomes "three queries for a browser with no account; a signed-in one adds a fixed number per account source"), AC-3.7 scoped to a signed-out browser. The existing 1.4.0 row stays as history.
- **Spec 043** (to 1.1.1): D6 "(and #44 adds its claimed seats that way (D10))" and D10's "and #44 will add its own" become "#181 adds the claimed seats that way".
- **README.md** (keeping the words `host_accounts_note_spec.rb:67-72` and `spec_amendments_spec.rb:209-211, 313-317` read: "Claim your games", "You host this game", "`seat_` cookie", "signed-in account", "signed", "reissu", `TRUCEBEARER_TIME_ZONE`, "named when it is created", "shows when it started"): "Coming back to a game" (line ~38) says a signed-in account's claimed seats are listed too; the "Claiming a seat" paragraph (line ~58) says the seat is also listed on the home page.
- **CHANGELOG.md** `Unreleased`, "Added": one entry "Claimed seats on the home page (#181). ..." (what a player sees; nothing about code).
- Grep `web/` for any other text saying claimed seats are not listed without a cookie (`grep -rn "no cookie\|never listed\|left to a later" docs README.md app spec`) and fix or record it.

Run `bundle exec rspec spec/docs`; green. Commit: "Record claimed seats on the home page in the specs and docs (#181)".

## Phase 4: pull request media

**Satisfies** AC-6.2. **Files:** create `spec/system/claimed_seats_home_media_spec.rb` (copy of the shape of `spec/system/claim_seat_media_spec.rb`, tagged `media: true`, skipped without `MEDIA=1`).

Scenario at `with_viewport(360, 640)` (the clip shows signing in with `sign_in_by_email_link("ann@example.org")`, as `claim_seat_media_spec.rb` does, on a browser with no cookie, so the sign-in is visible): set up in Ruby (`Game.start!(host: make_account(email: unique_email), power: "england")`, `take_seat!("france").first.claim_by(ann)`, `update_columns(created_at:)` for a second game so two cards show); `using_session(:laptop)`: `sign_in_by_email_link("ann@example.org")` (ann's account is made with that address); `visit "/"`; `expect(page).to have_css(".game-card", count: 2)`; `media.screenshot("home-claimed-games")`; `media.frame("find-a-claimed-seat")`; click the France card; `expect(page).to have_css("h1", text: "You hold France")`; screenshot "seat-from-home"; frame; `media.finish("find-a-claimed-seat")`. A normal run keeps it skipped; run once with `MEDIA=1 bundle exec rspec spec/system/claimed_seats_home_media_spec.rb` to prove it, and again via `bin/pr-media --only spec/system/claimed_seats_home_media_spec.rb <PR>` after the draft pull request exists (before `gh pr ready`).

Commit: "Add pull request media for claimed seats on the home page (#181)".

## Phase 5: verification (before pushing)

Run one at a time in this worktree: `bundle exec rspec` (full, system specs included), `bundle exec rubocop`, `bundle exec brakeman -q`, `bundle exec bundler-audit check`, then the Opus implementation review. Pass criteria per spec "Done when": AC-1.x to AC-4.x by `spec/requests/home_claimed_seats_spec.rb`; AC-5.2 by `resume_secrecy_spec.rb` and the secrecy sweep; AC-6.1 by `spec/docs/spec_amendments_spec.rb`; AC-6.2 by the PR body.

## Self-review

- Spec coverage: FR-1, FR-2, FR-3 and FR-4 are Phase 1b (FR-4 by what Phase 1 does not touch); D1 to D7 are Phase 1; amendments and documents Phase 2 and 3; AC-6.2 Phase 4.
- Types: `claimed_games` answers `[game, false, seat_or_nil]`, as every source does; `claim_proof_games` is used by `claimed_games` and `claimable_games` only.
- A claimed row whose seat is nil cannot occur: the games are those with a seat of the account, and `includes(:seats)` loads all of that game's seats.
- Risks: the 5-query count (verified by AC-4.1 in Phase 1); the amendment-row finders (Phase 3a); `over_game_spec.rb:293`'s bound moves with the new source (Phase 1a). Spec 181 itself gets a patch, 1.0.1, at planning: its Amendments list names `over_game_spec.rb`, and the amendment-spec path is `spec/docs/spec_amendments_spec.rb`.

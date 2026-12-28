# Implementation Plan: Carrying on in a Home Screen web app

**Goal:** Tell a player, in every browser and app, how to get their seat where they are, using the seat claim that exists.
**Spec:** docs/specs/385-home-screen-seat/spec.md
**Created:** 2026-12-28

All paths are under `web/`.

## Global Constraints

- The strings are the spec's FR-1 table, copied word for word; no other words change.
- Must not choose words from the user agent, the display mode or a new parameter.
- Must not add a route, a cookie, a column or a token; must not change who may claim a seat, when a claim is offered or where the callout sits; must not change what a claim, a reissue or a step-in does.
- No stylesheet rule and no dependency is added.
- The stranger response stays one set of bytes for every viewer and for an existing and a missing game.
- Work in `web/` only. Test first. One test run at a time in this worktree.
- No spec file, comment, system document or `CHANGELOG.md` line cites a spec number, requirement or criterion id, or calls a string by one. A code pointer names a real heading (`docs/behavior/games-and-joining.md`, "The home page"), never a bold bullet.
- Execution order: T0, T5, T1, T2, T3, T4, T6, T7, T8. T5 follows T0 at once, so no failing case sits uncommitted under other tasks.
- Suite command without a slot: `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` (0 failures) and `bin/rubocop` (no offenses). A full `bundle exec rspec` needs a system-suite slot from the coordinator.
- Commits: a plain sentence subject ending `(#385)`, one per task, ending `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`.

## Review Focus

1. **The stranger page stops being one answer.** The lost-seat line gains two links. Pinned in T1: test case "is on the stranger page once, and the stranger responses stay identical".
2. **The warning is shown to the browser that asked**, frightening a normal sign-in. Pinned in T5: test case "no warning where the link was asked for".
3. **The warning speaks of a code that does not exist** (a `sign_in:link` row). Pinned in T5: test case "no warning for a link with no code".
4. **The link page starts changing something** by reading the pending cookie. Pinned in T0: test case "warns where the link was not asked for, and changes nothing".
5. **The host's note differs between browsers** and tells one browser something about its cookie. Pinned in T4: test case "says the same words to every browser that lacks the seat".

## Wave 0: Contracts and Stubs

### Task T0: The link warning's contract

**Implements:** FR-2 | **Satisfies:** AC-2.2
**Files:** Modify `spec/requests/sign_in_link_spec.rb`
**Interfaces:**
- Consumes: `SignInPending#pending_ids -> Array[Integer]` (exists), `SignInLink#code_digest -> String | nil` (exists).
- Produces: `SignInLinksController#show` sets `@elsewhere -> Boolean`; the view draws `shared/banner` with `kind: "warning"` when it is true.

**Test cases:**
- `warns where the link was not asked for, and changes nothing` — Given a link with a code asked for in one browser, when another browser opens it, then the page carries one warning banner with the words of the spec's table, the row is not consumed, no account or session is made, and the response sets no `sign_in_pending`, `account_session` or seat cookie.

**Depends on:** nothing
**Wave:** 0

```ruby
it "warns where the link was not asked for, and changes nothing" do
  with_mail_on do
    ask
    elsewhere = open_session
    elsewhere.get link_in(mail)

    banner = Nokogiri::HTML5(elsewhere.response.body).css(".banner--warning")
    expect(banner.map { |b| b.text.squish }).to eq([ "Warning: Did you ask somewhere else, such as another app or device? This button signs you in here only, and the code stops working. To sign in there, don't tap it: type the code there." ])
    expect(SignInLink.last.consumed_at).to be_nil
    expect([ Account.count, Session.count ]).to eq([ 0, 0 ])
    %w[sign_in_pending account_session].each { |name| expect(cookie_line(elsewhere.response, name)).to be_nil, name }
    expect(cookie_lines(elsewhere.response).grep(/\Aseat_/)).to be_empty
  end
end
```

Run `bundle exec rspec spec/requests/sign_in_link_spec.rb` and confirm the new case FAILS (no banner). It is committed with T5, which makes it pass.

## Wave 1: The words

### Task T1: The lost-seat line

**Files:**
- Modify: `app/views/shared/_lost_seat.html.erb`, `app/views/layouts/application.html.erb` (the comment that calls the header link the one way to sign-in), `spec/requests/resume_game_spec.rb`, `spec/requests/home_games_spec.rb`, `spec/system/resume_game_spec.rb`

**Interfaces:**
- Consumes: `sign_in_path`, `root_path`.
- Produces: one `p.text-muted` with the words of the spec's table, holding `a[href="/sign-in"]` ("sign in here") and `a[href="/"]` ("check again").

**Test cases:**
- `is on the home page once, below the buttons, for everyone` — Given a signed-out browser and one holding a seat, when `GET /`, then the line's squished text appears once, is last among the buttons and paragraphs, and its links are exactly `["sign in here", "/sign-in"]` and `["check again", "/"]`.
- `is on the stranger page once, and the stranger responses stay identical` — Given an existing and a missing game, when each is requested with no cookie, then the line appears once with the same two links and the two responses compare equal.
- The three system assertions of the old sentence (`spec/system/resume_game_spec.rb`) assert the new one, and the host page a second browser visits there gets a sideways-scroll check. Run that file alone in this task.

**Test helpers that must change with it:** `occurrences` counts `main p` nodes by squished text, not matches in the raw body; the home-page case compares squished text and expects the two links where it expected none. The ERB paragraph stays on one line.

**Implements:** FR-1 | **Satisfies:** AC-1.1, AC-1.2
**Depends on:** nothing
**Wave:** 1

### Task T2: The join warning

**Files:**
- Modify: `app/views/joins/index.html.erb`, `app/views/joins/show.html.erb`, `spec/requests/joining_spec.rb`

**Interfaces:**
- Consumes: nothing.
- Produces: a plain `<p>`, with no role, holding the join warning, directly before the form on both pages (after the error line, and on the picker after "Every seat is taken.").

**Test cases:**
- `warns on the code page before the form` — Given any browser, when `GET /join`, then the paragraph comes before the form.
- `warns in the refused-code body too` — Given an unknown code, when `POST /join`, then the 422 body holds the paragraph once, after the alert and before the form.
- `warns above the power tiles` — Given an open game and a browser with no seat, when `GET /join/<code>`, then the paragraph comes before the form that holds the tiles.

**Implements:** FR-1 | **Satisfies:** AC-3.1
**Depends on:** nothing
**Wave:** 1

### Task T3: The claim callout

**Files:**
- Modify: `app/views/seats/_callout.html.erb`, `spec/requests/seat_callout_spec.rb`, `spec/requests/seat_claims_spec.rb`

**Interfaces:**
- Consumes: the partial's locals, unchanged.
- Produces: the four callout strings.

**Test cases:**
- The four existing state cases of `seat_callout_spec.rb` assert the new strings; each fails before the partial changes.
- `opens a claimed seat's saved orders in a session with no cookies` (`seat_claims_spec.rb`, which has no file-level claim) — Given France with a saved move `move(:france, :par, :bur)`, when its cookie holder signs in and claims it and a fresh session signs in as the same account and opens the order screen, then the row for Paris names Burgundy in `.unit-row__order` without `.unit-row__order--none`. This pins existing behavior and passes before the change; if it fails, stop and report.

**Implements:** FR-1, FR-3 | **Satisfies:** AC-1.3, AC-1.4
**Depends on:** nothing
**Wave:** 1

### Task T4: The host's note

**Files:**
- Modify: `app/views/hosts/show.html.erb`, `spec/requests/host_own_seat_spec.rb`

**Interfaces:**
- Consumes: `game_host_path(public_id)`; `own_seat_target(game)` (unchanged).
- Produces: the host string in the same `p.text-muted` under the same condition, holding `a[href="/games/<id>/host"]` ("check again").

**Test cases:**
- `gives a browser signed in as the host but with no seat no link, and the sentence once` — Given a host with no seat, when `GET` the host page, then the new sentence appears once and its one link goes to the host page.
- `says the same words to every browser that lacks the seat` — unchanged case, matching on "reissue your own seat".
- `gives a browser with the host's own seat the link, and the link works` — unchanged: no sentence.

**Implements:** FR-1 | **Satisfies:** AC-3.2
**Depends on:** nothing
**Wave:** 1

### Task T5: The code hint and the link warning

**Files:**
- Modify: `app/controllers/sign_in_links_controller.rb`, `app/views/sign_in_links/show.html.erb`, `app/views/sign_in_checks/show.html.erb`, `spec/requests/sign_in_link_spec.rb`, `spec/requests/sign_in_code_spec.rb`, `spec/system/sign_in_screens_spec.rb`

**Interfaces:**
- Consumes: `include SignInPending`; `pending_ids`.
- Produces: `@elsewhere = row.code_digest.present? && !pending_ids.include?(row.id)` set only when `show` renders the confirmation page; the banner sits between the "If that isn't you" paragraph and the form.

**Test cases:**
- T0's case passes.
- `no warning where the link was asked for` — Given a link asked for in this browser, when it opens the link, then no `.banner--warning`.
- `no warning where an earlier link of the same address was asked for` — Given two links asked for in one browser, when it opens the first, then no warning.
- `warns where the browser has since asked for another address` — Given a link, then a request for a second address, when the first link is opened there, then the warning shows and the response sets no `sign_in_pending` cookie.
- `no warning for a link with no code` — Given `SignInLink.issue!("ann@example.org", with_code: false)`, when another browser opens it, then no warning.
- `the code hint says the link may open elsewhere` (`sign_in_code_spec.rb`) — Given a browser that asked, when `GET /sign-in/check`, then `#sign-in-code-hint` reads the new hint.
- Layout (`sign_in_screens_spec.rb`) — the same link visited in a second Capybara session shows the warning and passes the file's `check_page`. Run that file alone in this task.

**Implements:** FR-1, FR-2 | **Satisfies:** AC-2.1, AC-2.2, AC-2.3, AC-2.4
**Depends on:** Wave 0
**Wave:** 1

## Wave 2: Pictures and the guide

### Task T6: Pull request media, the guide Issue and the pull request

**Files:**
- Create: `spec/system/carry_on_media_spec.rb` (tagged `media: true`)

**Interfaces:**
- Consumes: `media.screenshot(name)`, `with_viewport(390, 844)`, `sign_in_browser(account)`.
- Produces: screenshots `home`, `join`, `seat-callout`, `host-note`, `check-email`, `link-warning`.

**Steps:**
- Write and run the media spec (`MEDIA=1`, this file only; no slot needed) and look at every picture.
- Open the `guide` Issue, asking for: the claim-then-sign-in path, the no-mail reach, the remedy for a second power, the sign-in limit a whole table can meet, and the guide's present lost-seat advice.
- After T8: draft pull request with the template, labels `web` and `enhancement`, `Closes #385`, the review findings and what was done about each, the two wording changes, and a "Manual checks owed" section: on a real iPhone, with no native app installed, a QR code read by the Camera app and a link tapped in Mail both open Safari and not the icon; a passkey made in Safari signs the icon in. Then `bin/pr-media --only spec/system/carry_on_media_spec.rb <number>`.

**Test cases:**
- `captures the changed screens` — Given a hosted game with a guest seat, when each changed page is visited at 390 by 844, then its new words are on screen before the picture is taken.

**Implements:** FR-1 | **Satisfies:** AC-4.2
**Depends on:** Wave 1
**Wave:** 2

## Wave 3: The record

### Task T7: Changelog, system documents and retiring the spec

**Files:**
- Modify: `CHANGELOG.md`, `docs/behavior/access.md`, `docs/behavior/games-and-joining.md`, `docs/behavior/secrecy.md`, `docs/design-system.md`, `README.md`
- Delete: `docs/specs/385-home-screen-seat/`

**Interfaces:**
- Consumes: the shipped strings of T1 to T5.
- Produces: present-tense rules, with their reasons, and no spec number.

**What goes where:**
- `access.md`, "Accounts and signing in": the code hint and why; the link warning, its condition and that the `GET` changes nothing. "Seat claims": the callout's words; that the claim is how a seat reaches a Home Screen app or another browser, which keep their own cookies; and both reaches (a shared screen signed in as the host opens the host's claimed seat; with no mail, whoever reads the log can sign in as a player and read a claimed seat unrecorded).
- `games-and-joining.md`, "A lost cookie": the new line and its links. "Joining a game": the join warning and why. The host with no seat: the new note and why no words say where a new code opens.
- `secrecy.md`, "The stranger response": the new line.
- `design-system.md`, "Brand icons and the manifest": words are one wording everywhere rather than chosen by display mode, and why; the catalogue paragraph says the lost-seat line holds links in running text.
- `access.md`, "Accounts and signing in" (where sign-in is reached), and `design-system.md`, "Stylesheet rules" (the frame inside a native shell): both say the header or native bar is the only way to sign-in; the lost-seat line now links there in running text, in browsers and shells.
- `README.md`, "Coming back to a game" and "Signing in" (claiming a seat): a player whose seat is in another browser or app claims it there first and signs in where they are, before asking for a new code.
- `CHANGELOG.md`, "Unreleased", "Changed": one entry ending `(#385)`.

**Test cases:**
- `spec/docs` passes (pointers lead to real headings; no retired-spec reference; the README checks) after the folder is deleted.

The folder is deleted in the last commit before the draft pull request. The plan and spec are read from git history after that.

**Implements:** FR-1, FR-2 | **Satisfies:** AC-4.1
**Depends on:** T6
**Wave:** 3

## Wave 4: Integration Verification

### Task T8: Verify

**Implements:** FR-1, FR-2, FR-3 | **Satisfies:** AC-1.1 to AC-4.2
**Files:** none of its own; fixes go to the files of the task at fault
**Interfaces:**
- Consumes: the finished branch.
- Produces: the evidence in the pull request.

**Test cases:**
- `the whole suite` — Given the finished branch, when `bundle exec rspec` runs in a granted slot, then 0 failures.
- `style` — Given the finished branch, when `bin/rubocop` runs, then no offenses.

**Depends on:** all earlier waves
**Wave:** 4

- Run the suite command without a slot, and `bin/rubocop`.
- Ask the coordinator for a slot, run `bundle exec rspec`, send "slot released" with the SHA and result as an `ask`.
- Check each acceptance criterion against a passing case or a file.
- Read-only Opus review of the whole branch diff against the spec (read from git history, since T7 deleted it), the Issue's "Done when" list and both `AGENTS.md` files; fix what it finds.
- `sdd-superpowers:session-wrap`; propose memory candidates to the coordinator.
- After the draft pull request: CI green, `gh pr ready`, assignee `@me`, `worker_done`. Never merge.

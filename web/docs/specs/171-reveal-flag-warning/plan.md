# Plan 171: Warn on the reveal screen when a board flag is open

**Spec:** `spec.md` 0.2.0 (approved at Gate A). **Branch:** `web/171-reveal-flag-warning`. Test first, with RSpec, in every phase. Commands run in `web/`; never two test runs at once.

**Review:** Opus review round 1, approved with minor fixes (1 blocking, 11 non-blocking), all taken below.

## Goal

The host's reveal screen draws one section above "Reveal orders" when the open phase has an open flag: a heading, a lead sentence and one reused `.drift-flag` block per flag. Dismiss pressed there returns to the reveal screen. The reveal is unchanged. No new CSS, no new route, no migration.

## Order of work and what each phase proves

| Phase | Delivers | First failing test |
|---|---|---|
| 1. The section, the cache headers and the reveal | `RevealsController#show` reads the flags, `no_store`, the section in the view, the Turbo meta, two rewritten examples | `spec/requests/reveal_flag_warning_spec.rb` AC-1.1 |
| 2. Dismiss returns to the reveal screen | `return_to` in the partial and `BoardFlagDismissalsController` | `spec/requests/reveal_flag_dismiss_spec.rb` AC-3.1 |
| 3. Screens and media | 360-pixel system spec, media-tagged flow | `spec/system/reveal_flag_warning_spec.rb` AC-4.1 |
| 4. Documents | specs 049 and 022 amended, design-system row, secrecy notes, CHANGELOG | `spec/docs/spec_amendments_spec.rb` (new examples) |

**Stylesheet.** Nothing is added. The proof is `cat app/assets/stylesheets/*.css | wc -c` still printing 32289 after Phase 4. The section's heading and lead use the confirm body's existing `h2` and `p`; the blocks are `.drift-flag stack` as on the host page.

## Phase 1: the section, the headers and the reveal

**Implements:** D1, D2, D4, D5. **Satisfies:** AC-1.1 to AC-1.6, AC-2.1, AC-2.2, AC-5.5. **Files:** `spec/requests/reveal_flag_warning_spec.rb` (new), `spec/requests/board_flag_host_spec.rb` and `spec/requests/board_flag_secrecy_spec.rb` (two examples rewritten), `app/controllers/reveals_controller.rb`, `app/views/reveals/show.html.erb`, `app/views/board_flags/_flag_warning.html.erb` (new, the section), `app/views/board_flags/_drift_flag.html.erb` (header comment and local, Phase 2).

**Test first** (`reveal_flag_warning_spec.rb`, copying the setup of `board_flag_host_spec.rb`: `create_game(power: "germany")`, France and England seats, `phone(token)`, `flag_for`):

```ruby
require "rails_helper"
require_relative "../support/results_fixtures"

RSpec.describe "The reveal screen's flag warning", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  # same lets as board_flag_host_spec: created, game, id, france/england phones, host
  def reveal_path(number = 1) = "/games/#{id}/host/phases/#{number}/reveal"
  def page = Nokogiri::HTML5(host.response.body)

  it "names the flag, the note, the editor and Dismiss, above Reveal orders (AC-1.1)" do
    flag_for(france, "My fleet is in Gascony")
    host.get reveal_path
    expect(page.at_css("h2").text).to eq("The board may not match the table")
    block = page.css(".drift-flag").sole
    expect(block.at_css(".banner--warning").text.squish).to match(/France says the board doesn't match the table \(flagged at /)
    expect(block.text).to include('Note: "My fleet is in Gascony"')
    expect(block.at_css("a[href='/games/#{id}/host/phases/1/position']").text).to eq("Edit the board")
    expect(block.at_css("form")["action"]).to eq("/games/#{id}/host/phases/1/board-flags/#{BoardFlag.sole.id}/dismiss")
    html = host.response.body
    expect(html.index("drift-flag")).to be < html.index("Reveal orders")
  end
  # (the `input[name=return_to]` line of AC-1.1 is Phase 2's, in reveal_flag_dismiss_spec.rb)
  # AC-1.2 (two blocks, England then France, one h2), AC-1.3 (none / edit-ended / dismissed-ended: no h2, no .drift-flag),
  # AC-1.4 (markup note escaped), AC-1.5 (one game: take the `.confirm__body section` markup, then save and submit France's orders and take it again; the two strings are equal),
  # AC-1.6 (seat, stranger, another game's host: stranger response, note absent; host: Cache-Control no-store and
  #         meta[name=turbo-cache-control][content=no-cache]),
  # AC-2.1 (POST reveal with the flag open: 303 to the host page, phase 1 revealed, BoardFlag.sole unchanged with cleared_at nil,
  #         the next phase's reveal page and host page have no .drift-flag),
  # AC-2.2 (the confirm form's action and its field names, not the token's value, are the same with and without a flag) are written the same way.
end
```

Run it: AC-1.1, AC-1.2, AC-1.4, the host's header half of AC-1.6 and the rewritten secrecy example fail (no heading, no header); AC-1.3, the stranger half of AC-1.6, AC-2.1 and AC-2.2 are guards that already pass and stay green. The two rewritten examples change first, so they fail in the right way: `board_flag_host_spec.rb` "shows no other viewer, page or message a trace of the flag or its note (AC-3.4)" moves `[ host, ".../reveal" ]` out of `pages` into a second assertion beside France's own page (the host's reveal page includes the note and `drift-flag`), the example is renamed to say so, and `board_flag_secrecy_spec.rb` "puts the note only on the host page and the flagging seat's own page (D9)" sets `"the reveal page" => [ host, ..., true ]` and renames the example to "...on the host page, the host's reveal page and the flagging seat's own page".

**Implementation.**

`reveals_controller.rb`:

```ruby
before_action :require_host
before_action :find_open_or_redirect
before_action :no_store # the page can hold a flag's note (spec 171 D5); after the host and open-phase checks, so the stranger response and the redirects are untouched

def show
  @pending = @phase.pending
  @nothing_to_order = @phase.seat_statuses.all?(&:idle)
  @flags = BoardFlag.open_in(@phase) # the open flags, as the host page reads them (spec 049 D4)
end
```

The header covers `show`, `create` and the 422 `failed` page (it is set before any of them runs). The plan checks nothing in `reveal_spec.rb`, `reveal_post_spec.rb` or `absent_reveal_spec.rb` asserts the header is absent (run in Phase 1's last step).

`reveals/show.html.erb`: add the meta and, first in the confirm body, the section.

```erb
<% content_for :title, "Reveal #{@phase.title}" %>
<% content_for :head, tag.meta(name: "turbo-cache-control", content: "no-cache") %>

<%= render layout: "shared/confirm", locals: { ... unchanged ... } do %>
  <%= render "board_flags/flag_warning", flags: @flags, game: @game, phase: @phase %>
  <p>Orders for ...</p>
  ...
```

`board_flags/_flag_warning.html.erb` (new, its only writer; the partial draws nothing for an empty list, so `show.html.erb` carries no condition):

```erb
<%# The reveal screen's warning that a board flag is open (spec 171 D1). locals: flags (the phase's open flags), game, phase. Draws nothing without one. %>
<% if flags.any? %>
  <section class="stack" aria-labelledby="flag-warning-heading">
    <h2 id="flag-warning-heading">The board may not match the table</h2>
    <p>Board flags are open for <%= phase.title %>. You can still reveal, but the results are worked out from the board as the app holds it, so check it first.</p>
    <% flags.each do |flag| %><%= render "board_flags/drift_flag", flag: flag, game: game, phase: phase, return_to: :reveal %><% end %>
  </section>
<% end %>
```

(`return_to: :reveal` is passed in Phase 1 but ignored by the partial until Phase 2; AC-1.1's `input[name=return_to]` line is in the Phase 1 test and fails until Phase 2, so Phase 1's test omits that line and Phase 2's test owns it.)

Verify: `bundle exec rspec spec/requests/reveal_flag_warning_spec.rb spec/requests/board_flag_host_spec.rb spec/requests/board_flag_secrecy_spec.rb spec/requests/reveal_spec.rb spec/requests/reveal_post_spec.rb spec/requests/absent_reveal_spec.rb spec/models/board_flag_scan_spec.rb`. Commit.

## Phase 2: Dismiss returns to the reveal screen

**Implements:** D3. **Satisfies:** AC-1.1 (the form field), AC-3.1 to AC-3.6. **Files:** `spec/requests/reveal_flag_dismiss_spec.rb` (new), `app/views/board_flags/_drift_flag.html.erb`, `app/controllers/board_flag_dismissals_controller.rb`.

**Test first** (`reveal_flag_dismiss_spec.rb`, same setup; `dismiss(flag, return_to:)` posts `params: { return_to: }`):

```ruby
it "returns to the reveal screen after dismissing, with the banner and England's block only (AC-3.1)" do
  flag_for(france); flag_for(england)
  host.post "/games/#{id}/host/phases/1/board-flags/#{BoardFlag.joins(:seat).find_by!(seats: { power: "france" }).id}/dismiss", params: { return_to: "reveal" }
  expect(host.response).to redirect_to("/games/#{id}/host/phases/1/reveal")
  expect(host.response.status).to eq(303)
  host.follow_redirect!
  expect(banner_texts).to include("Dismissed France's flag. The board is unchanged.")
  expect(page.css(".drift-flag").map { |b| b.text[/France|England/] }).to eq([ "England" ])
end
```

AC-3.2 (last flag: no h2 and no `.drift-flag`); AC-3.3 (a table of `return_to` values: absent, `""`, `host`, `https://evil.example/`, `//evil.example`, `/games/x`, `reveal ` with a trailing space, `Reveal`, plus the array and hash shapes `{ "return_to[]" => "reveal" }` and `{ "return_to[a]" => "reveal" }` sent as a raw form body; each: status 303, `URI(location).path == "/games/#{id}/host"` and `URI(location).query` is nil, so the value is nowhere in the redirect, and the flag ended as dismissed); AC-3.4 (an edit-ended flag, `return_to=reveal`: 303 to the reveal page, "That flag was already cleared.", nothing written); AC-3.5 (revealed phase, removed phase via the hook the 049 specs use, over game, with `return_to=reveal`: the host page answers of spec 049, flag unchanged; seat, stranger, another game's host, `id` of `abc`, number 99: stranger response); AC-3.6 (no `return_to`: the host-page dismissal as before, and the partial on `/host` and `/styleguide` has no `input[name=return_to]`).

AC-1.1's remaining line sits here too: on the reveal page, `block.at_css("form input[name=return_to]")["value"]` is `reveal`. The 303-to-reveal examples and that line fail now.

**Implementation.**

`_drift_flag.html.erb`: the header comment says the block is the host page's and the reveal screen's, lists the `return_to` local (and drops the unused `id_prefix` it names), and the button:

```erb
<%= button_to "Dismiss", game_dismiss_board_flag_path(game.public_id, phase.number, flag.id), class: "button button--secondary",
      params: (local_assigns[:return_to] ? { return_to: "reveal" } : {}) %>
```

`board_flag_dismissals_controller.rb`:

```ruby
RETURN_TO_REVEAL = "reveal" # the one value of return_to the server honors (spec 171 D3); never a destination

def create
  ...
  flag = @game.dismiss_board_flag!(phase.number, params[:id].to_i)
  back(flag ? "Dismissed ...'s flag. The board is unchanged." : "That flag was already cleared.", open_phase: phase)
rescue Phase::Gone ... back("That phase was taken back.")   # unchanged: no phase argument, so always the host page
...

# The reveal screen when the dismissal came from it and the phase is still open; otherwise the host page, as before.
def back(text, open_phase: nil)
  flash[:banner] = { "kind" => "info", "text" => text }
  from_reveal = open_phase && params[:return_to] == RETURN_TO_REVEAL
  target = from_reveal ? game_reveal_path(@game.public_id, open_phase.number) : game_host_path(@game.public_id)
  redirect_to target, status: :see_other
end
```

`params[:return_to] == "reveal"` is false for an array or hash (an `ActionController::Parameters` or `Array` never equals a String). The path is built from the id and the phase number already validated by `find_phase`.

Verify: the new spec, `board_flag_host_spec.rb`, `board_flag_edit_spec.rb`, `board_flag_reopen_spec.rb`, `spec/requests/styleguide_spec.rb`. Commit.

## Phase 3: the screens at 360 pixels, and the media

**Implements:** D1, D3. **Satisfies:** AC-4.1, AC-4.2, AC-5.4. **Files:** `spec/system/reveal_flag_warning_spec.rb` (new), `spec/system/reveal_flag_media_spec.rb` (new, `media: true`).

**Test first**, copying `measure` from `board_flag_screens_spec.rb` (no sideways scroll, controls of 44 by 44) and its setup (`Game.start!(host: host_account, power: "germany")`, France and England seats, `sign_in_as_host(started)`, `with_viewport(360)`). The seats are `[seat, token]` pairs, so each flag is raised through the model, `game.flag_board!(france.first, 1, "My fleet is in Gascony")`, with only the host's browser session open:

```ruby
it "draws the warning above Reveal orders with one flag and with two (AC-4.1)" do
  with_viewport(360) do
    sign_in_as_host(started)
    game.flag_board!(france.first, 1, "My fleet is in Gascony")
    visit "/games/#{id}/host/phases/1/reveal"
    expect(page).to have_css(".drift-flag", count: 1)
    measure("the reveal screen with one flag")
    game.flag_board!(england.first, 1, nil)
    visit "/games/#{id}/host/phases/1/reveal"
    expect(page).to have_css(".drift-flag", count: 2)
    measure("the reveal screen with two flags")
    flag_bottom = evaluate_script("Array.from(document.querySelectorAll('.drift-flag')).pop().getBoundingClientRect().bottom")
    button_top = evaluate_script("Array.from(document.querySelectorAll('button')).find((b) => b.textContent.trim() === 'Reveal orders').getBoundingClientRect().top")
    expect(flag_bottom).to be <= button_top
  end
end

it "returns to the reveal screen after Dismiss, and then reveals (AC-4.2)" do
  ... click_button "Dismiss" (within the France block) -> have_current_path reveal, have_css(".banner--info", text: "Dismissed France's flag"), no France block;
  click_button "Dismiss" (England) -> have_no_css(".drift-flag"), have_no_css("h2", text: "The board may not match the table");
  click_button "Reveal orders" -> have_current_path "/games/#{id}/host", have_text("was revealed")
end
```

The media spec follows `board_flag_media_spec.rb` and `spec/system/pr_media_example_spec.rb`: `with_viewport(360, 720)`; `media.screenshot("reveal-one-flag")` with one flag, `media.screenshot("reveal-two-flags")` with two, then the GIF `reveal-flag-dismiss` frames: the warning, after France's Dismiss, after England's, after "Reveal orders"; `media.finish("reveal-flag-dismiss")`. It is skipped without `MEDIA=1`. After the draft pull request exists: `bin/pr-media --only spec/system/reveal_flag_media_spec.rb <PR number>`.

Verify: `bundle exec rspec spec/system/reveal_flag_warning_spec.rb`. Commit both files.

## Phase 4: the documents

**Implements:** D5's rewritten examples (done in Phase 1), the amendments. **Satisfies:** AC-5.1 to AC-5.3. **Files:** `spec/docs/spec_amendments_spec.rb`, `docs/specs/049-board-drift/spec.md`, `docs/specs/022-phase-lifecycle/spec.md`, `docs/design-system.md`, `spec/support/secrecy_routes.rb`, `CHANGELOG.md`.

**Test first**, in `spec_amendments_spec.rb`, with the existing `row_of_issue` helper (rows found by "#171"):

```ruby
it "records the reveal screen's flag warning in spec 049's and spec 022's changelogs (#171)" do
  spec49, row49 = row_of_issue("049-board-drift", "#171")
  expect(row49).to start_with("| 0.5.0 |")
  expect(row49).to include("Open Question 1").and include("D4").and include("D5").and include("D9").and include("AC-3.4").and include("return_to")
  expect(row49).not_to match(/spec \d{3}/) # no older spec by number: the finders for "spec 043" and the rest keep finding their own rows
  expect(spec49[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1]).to eq("0.5.0")
  expect(spec49).to match(/\*\*AC-3\.4\*\*[^\n]*the host's reveal page/)

  spec22, row22 = row_of_issue("022-phase-lifecycle", "#171")
  expect(row22).to start_with("| 1.20.0 |")
  expect(row22).to include("reveal").and include("no-store")
  expect(row22).not_to match(/spec \d{3}/)
  expect(spec22[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1]).to eq("1.20.0")
end
```

It fails (no rows). Then:

- Spec 049: version 0.5.0, a changelog row at the top naming #171 and no older spec by number ("Amended by #171 (the reveal screen's warning)": Open Question 1 closed and built; D4's block is also drawn on the reveal screen; D5 and D9: a dismissal can return to the reveal screen through `return_to`; D9: the note is read on a third host-only page; AC-3.4: the host's reveal page now shows the flag; URL table: the dismissal's optional `return_to`); the text itself follows: Non-Goals and Open Question 1 say it is built by #171, D4 gets one sentence, D15's last sentence ("The reveal-screen warning (Open Question 1) is a follow-up Issue.") says #171 built it, D9's "The note's reach" says three pages, AC-3.4's list drops "the reveal page" and says the host's reveal page shows it, the URL table row gains "optional `return_to` = `reveal`".
- Spec 022: version 1.20.0, a row naming #171 and "no-store" (the reveal confirmation page, FR-7 and FR-10, gains the section when a flag is open, and sends `Cache-Control: no-store` with the Turbo no-cache meta); no other text changes except the route-table description of `GET /host/phases/:number/reveal`.
- `docs/design-system.md`: the `.drift-flag` row keeps `#49`, "built" and `board_flags/_drift_flag`, and says "drawn on the host page and, through `board_flags/_flag_warning`, on the reveal screen (#171)".
- `spec/support/secrecy_routes.rb`: the `why` of `GET .../reveal` gains "and, when a flag is open, each open flag's power, time and note (spec 171), never an order"; the dismissal's `why` gains "optional return_to=reveal returns to the reveal screen (spec 171)". Both stay `shows: :none`.
- `CHANGELOG.md`: one line under Unreleased/Added for #171 (the warning, Dismiss returns, no new CSS), and the #49 line's closing "a warning on the reveal screen are follow-ups" becomes only the live push.

Verify: `bundle exec rspec spec/docs spec/requests/order_secrecy_spec.rb spec/requests/board_flag_secrecy_spec.rb spec/requests/glyph_pages_spec.rb` and `cat app/assets/stylesheets/*.css | wc -c` prints 32289. Commit.

## Proof of each "Done when" item

| Done when | Command |
|---|---|
| Each open flag named above the reveal button, with the editor and Dismiss | `bundle exec rspec spec/requests/reveal_flag_warning_spec.rb` (AC-1.1 to AC-1.6) |
| The reveal still works with flags open | the same file, AC-2.1 and AC-2.2 |
| Dismiss returns to the reveal screen; `return_to` is a switch | `bundle exec rspec spec/requests/reveal_flag_dismiss_spec.rb` |
| System spec at phone width | `bundle exec rspec spec/system/reveal_flag_warning_spec.rb` |
| Full suite, rubocop, brakeman | `bundle exec rspec`; `bundle exec rubocop`; `bundle exec brakeman -q` |
| No new CSS | `cat app/assets/stylesheets/*.css \| wc -c` prints 32289 |
| PR media in the body | `bin/pr-media --only spec/system/reveal_flag_media_spec.rb <PR number>` after the draft pull request exists |

## Self-review

- **Spec coverage:** D1, D2 (Phases 1 and 2), D3 (2), D4 (1), D5 (1 and 4), D6 (nothing to build), every AC maps to a phase above; AC-5.4 is the PR step.
- **Gates:** Simplicity (one new partial, no new component, route, table or CSS), Anti-Abstraction (the partial gains one local, and `back` one keyword), Integration-First (the request specs fix the contract before the view).
- **Names:** `_flag_warning` (the section), `return_to` (the field and the local), `RETURN_TO_REVEAL`, `open_phase:` are used the same way in every phase.

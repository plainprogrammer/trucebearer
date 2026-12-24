# Implementation Plan: Link back to the seat page from Your orders

**Goal:** The order screen links to the seat page while a seat has orders to give and has not submitted.
**Spec:** web/docs/specs/335-seat-link/spec.md
**Created:** 2026-12-24

**Layout:** beside "Submit orders", chosen by the maintainer on 2026-12-24.

## Global Constraints

- Work in `web/` only; never edit `_unit_row.html.erb` (#334) or anything in `mobile/`.
- No new route, controller, script or dependency. The stylesheets stay within 34,816 bytes and read tokens only.
- "Submit orders" stays the only primary button. A stepped-in host reads "Your own seat", everyone else "Back to your seat".
- Targeted: `bundle exec rspec <files>` in `web/`, 0 failures. A full run (with `spec/system`) only in a slot the coordinator gives.

## Review Focus

1. **A stepped-in host sent to the wrong place.** Pinned in T1: test case "links a stepped-in host to the host page when the browser holds no seat".
2. **The taller bar hiding a focused unit row.** Pinned in T2: test case "keeps a focused unit row clear of the bar".
3. **Submit losing its place as the main action at 320 pixels.** Pinned in T2: test case "puts Submit and the link on one row, Submit the wider".

## Wave 0: Contracts and Stubs

### Task T0: Failing contract tests

**Implements:** AC-1.1 to AC-4.1
**Files:** `web/spec/requests/order_screen_seat_link_spec.rb`, `web/spec/system/order_screen_seat_link_spec.rb`
**Interfaces:**
- Consumes: nothing.
- Produces: the class `submit-bar__actions`, the one row holding the Submit button (`.submit-bar__button`) and the link.

**Test cases:**
- `links to the seat page after Submit orders, before submitting` — Given a seat not submitted, when it gets the screen, then the action area's one link is "Back to your seat" to the seat page, after the button.
- `keeps the link on a refused save` — Given a refused save, when the screen is drawn again, then the same link.
- `draws one link once submitted` — Given a submitted seat, when it gets the screen, then one link and no button.
- `links a stepped-in host to the host's own seat` — Given a stepped-in host, not submitted, when the screen is drawn, then "Your own seat" to the seat page.
- `links a stepped-in host to the host page when the browser holds no seat` — Given a second host browser, when it steps in, then "Your own seat" to the host page.
- `draws the same link in a native shell` — Given the iOS agent, when the screen is drawn before and after submitting, then the same link and no header.

**Depends on:** nothing
**Wave:** 0

```ruby
# web/spec/requests/order_screen_seat_link_spec.rb
require "rails_helper"
require_relative "../support/rules_helpers"

# The order screen's way back to the seat page, in every state that has orders to give (docs/behavior/orders.md, "Order pickers").
RSpec.describe "The order screen's link to the seat page", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:phone) { created.session }
  let(:path) { "/games/#{id}/phases/1/orders" }
  let(:own) { [ [ "Back to your seat", "/games/#{id}" ] ] }

  def page(session = phone) = Nokogiri::HTML5(session.response.body)
  def links(session = phone) = page(session).css(".app-actions a").map { |a| [ a.text.strip, a["href"] ] }

  it "links to the seat page after Submit orders, before submitting" do
    phone.get path

    expect(links).to eq(own)
    expect(page.css(".app-actions button, .app-actions a").map(&:name)).to eq(%w[button a])
    expect(page.at_css(".app-actions a")["class"]).to eq("button button--secondary")
  end

  it "keeps the link on a refused save" do
    phone.put path, params: { orders: { "mun" => "not an order" } }

    expect(phone.response).to have_http_status(:unprocessable_content)
    expect(links).to eq(own)
  end

  it "draws one link once submitted" do
    phone.put path, params: { submit: "1" }
    phone.get path

    expect(links).to eq(own)
    expect(page.css(".app-actions button")).to be_empty
  end

  it "draws the same link in a native shell" do
    headers = { "User-Agent" => NativeAgents::IOS }
    phone.get path, headers: headers
    expect(links).to eq(own)
    expect(page.css(".app-header")).to be_empty

    phone.put path, params: { submit: "1" }, headers: headers
    phone.get path, headers: headers
    expect(links).to eq(own)
  end

  describe "for a stepped-in host" do
    let(:screen) { "/games/#{id}/host/seats/france/phases/1/orders" }

    before { game.take_seat!("france") }

    def step_in(session) = session.post("/games/#{id}/host/seats/france/phases/1/step-in")

    it "links a stepped-in host to the host's own seat" do
      step_in(phone)
      phone.get screen

      expect(links).to eq([ [ "Your own seat", "/games/#{id}" ] ])
      expect(page.css(".app-actions button").size).to eq(1)
    end

    it "links a stepped-in host to the host page when the browser holds no seat" do
      second = sign_in_session(created.account).first
      step_in(second)
      second.get screen

      expect(links(second)).to eq([ [ "Your own seat", "/games/#{id}/host" ] ])
    end
  end
end
```

The system spec is red for AC-3.1; the focus example is red until T2 adds the padding.

```ruby
# web/spec/system/order_screen_seat_link_spec.rb
require "rails_helper"
require_relative "../support/rules_helpers"

# The submit bar with the link back to the seat page, at phone widths (docs/design-system.md, "Component catalog").
RSpec.describe "The submit bar's link to the seat page", type: :system do
  include RulesHelpers

  positions = {
    "movement" => { units: [ %i[russia army mos], %i[russia army war], %i[russia fleet sev], %i[russia fleet bot], %i[russia army ukr] ],
                    season: "spring", phase: "movement" },
    "adjustment" => { units: [ %i[russia army mos] ], ownership: { mos: :russia, stp: :russia, war: :russia, sev: :russia },
                      season: "fall", year: 1901, phase: "adjustment" }
  }

  def open_orders(position)
    started = Game.start!(host: host_account, power: "england")
    started.game.open_phase.update_columns(position: rules_position(**position))
    token = started.game.take_seat!("russia").last
    visit "/games/#{started.game.public_id}/seat-link?token=#{token}"
    visit "/games/#{started.game.public_id}/phases/1/orders"
    expect(page).to have_css(".submit-bar")
    started.game.public_id
  end

  def boxes
    evaluate_script(<<~JS)
      (() => {
        const rect = (el) => { const r = el.getBoundingClientRect(); return { x: r.x, y: r.y, width: r.width, height: r.height, bottom: r.bottom }; };
        const button = document.querySelector(".submit-bar__button");
        const words = document.createRange();
        words.selectNode(button.firstChild);
        return { button: rect(button), link: rect(document.querySelector(".submit-bar a")), words: rect(words),
                 count: rect(button.querySelector(".submit-bar__count")), inner: window.innerHeight,
                 position: getComputedStyle(document.querySelector(".app-actions")).position,
                 sideways: document.documentElement.scrollWidth > document.documentElement.clientWidth };
      })()
    JS
  end

  positions.each do |name, position|
    [ 360, 320 ].each do |width|
      it "puts Submit and the link on one row, Submit the wider, in a #{name} phase at #{width} pixels" do
        with_viewport(width, 640) do
          open_orders(position)
          expect(page).to have_css(".submit-bar a")
          b = boxes

          expect(b["position"]).to eq("sticky")
          expect(b["sideways"]).to be(false)
          expect(b["link"]["y"]).to be_within(0.5).of(b["button"]["y"])
          expect(b["link"]["height"]).to be_within(0.5).of(b["button"]["height"])
          expect(b["button"]["x"]).to be < b["link"]["x"]
          expect(b["button"]["width"]).to be > b["link"]["width"]
          expect(b["count"]["y"]).to be >= b["words"]["bottom"] - 1
          [ b["button"], b["link"] ].each do |box|
            expect(box["width"]).to be >= 43.5
            expect(box["height"]).to be >= 43.5
            expect(box["bottom"]).to be <= b["inner"] + 0.5
          end
        end
      end
    end

    it "keeps a focused unit row clear of the bar in a #{name} phase" do
      with_viewport(360, 640) do
        open_orders(position)
        rows = name == "movement" ? 5 : 3
        expect(page).to have_css("a.unit-row", count: rows)
        rows.times do |index|
          rects = evaluate_script(<<~JS, index)
            (() => {
              const row = document.querySelectorAll("a.unit-row")[arguments[0]];
              const bar = document.querySelector(".app-actions");
              window.scrollBy(0, row.getBoundingClientRect().top - bar.getBoundingClientRect().top - 10);
              row.focus();
              return { bottom: row.getBoundingClientRect().bottom, bar: bar.getBoundingClientRect().top };
            })()
          JS
          expect(rects["bottom"]).to be <= rects["bar"] + 0.5
        end
      end
    end
  end

  it "goes to the seat page from the link" do
    with_viewport(360, 640) do
      id = open_orders(positions["movement"])
      click_link "Back to your seat"

      expect(page).to have_current_path("/games/#{id}")
      expect(page).to have_css("h1", text: "You hold Russia")
    end
  end
end
```

Run both files and confirm they fail for the missing link ("draws one link once submitted" passes already and is a guard). Commit: `Add failing specs for the way back from Your orders (#335)`.

## Wave 1: The link

### Task T1: One partial draws the link

**Files:**
- Create: `web/app/views/seat_orders/_seat_link.html.erb` (local `game`; "Your own seat" to `own_seat_target(game)` when `@stepped_in_page`, else "Back to your seat" to `game_path(game.public_id)`; classes `button button--secondary`)
- Modify: `web/app/views/seat_orders/_submit_bar.html.erb` (the submitted branch renders the partial; the other branch wraps the form and the partial in `div.submit-bar__actions`)
- Modify: `web/spec/system/phase_screens_spec.rb` (the two action-area lists, retreat and adjustment order screens, gain "Back to your seat")

**Interfaces:**
- Consumes: `own_seat_target(game)`, `orders_path_for(number, game)`.
- Produces: `render "seat_orders/seat_link", game: game`.

**Test cases:**
- `links a stepped-in host to the host page when the browser holds no seat` — Given a second host browser stepped into France, when it gets the screen, then "Your own seat" to the host page; all of T0's request spec passes.

**Implements:** AC-1.1 to AC-2.1, AC-4.1 | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.4, AC-2.1, AC-4.1
**Depends on:** T0
**Wave:** 1

## Wave 2: The layout

### Task T2: The shared row and the scroll padding

**Files:**
- Modify: `web/app/assets/stylesheets/components.css` (submit bar block)
- Modify: `web/app/assets/stylesheets/tokens.css` (one token)

**Interfaces:**
- Consumes: `.submit-bar__actions` from T1.
- Produces: `.submit-bar__actions`, a row with gap `--space-3`: the button three parts wide with its words above its count, the link two parts. Token `--scroll-pad-bar: calc(14rem + env(safe-area-inset-bottom, 0px))`, in rem so it grows with the text; the tallest bar measured is 204 pixels. `html:has(.app-actions .submit-bar)` uses it as `scroll-padding-bottom` when the viewport is at least 30rem tall.

**Test cases:**
- `puts Submit and the link on one row, Submit the wider` — Given 360 and 320 by 640, when the screen is drawn, then one row, Submit left and wider, count below the words, no sideways scroll.
- `keeps a focused unit row clear of the bar` — Given 360 by 640, when a row under the bar is focused, then the whole row is clear of the bar.

**Implements:** AC-3.1, AC-3.2 | **Satisfies:** AC-3.1, AC-3.2
**Depends on:** T1
**Wave:** 2

## Wave 3: Documents and media

### Task T3: Retire the spec

**Files:**
- Modify: `web/docs/behavior/orders.md` ("Order pickers", the submit bar: the link in every state, and why a shell shows it)
- Modify: `web/docs/design-system.md` (the submit bar's row in "Component catalog"; in "Stylesheet rules", the token list and the frame's sentences on action-area height and scroll padding)
- Modify: `web/CHANGELOG.md` (Unreleased, Changed)
- Create: `web/spec/system/order_screen_seat_link_media_spec.rb` (tagged `media: true`, 360 by 640: before submit, after submit, a clip of tapping the link)
- Delete: `web/docs/specs/335-seat-link/`

**Interfaces:**
- Consumes: nothing.
- Produces: nothing.

**Test cases:**
- `bundle exec rspec spec/docs` — Given the folded documents, when run, then 0 failures.

**Implements:** all | **Satisfies:** all
**Depends on:** T2
**Wave:** 3

## Wave 4: Integration Verification

**Implements:** All | **Satisfies:** All
**Depends on:** all earlier waves
**Wave:** 4

- Run `bin/rubocop` and, in a system slot, `bundle exec rspec`; report the counts.
- Final Opus review of the branch diff; record its findings in the pull request.

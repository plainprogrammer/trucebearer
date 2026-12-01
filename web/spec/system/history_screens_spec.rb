require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 050 AC-8.1 and FR-5: the history page of a game of many phases and events, the host's history with the removed-phase lines, the draw
# confirmation, the replaced-results page and the history of a drawn game with its standings, at a phone's width (360, and the shorter list of
# checks at 320 and 390). Nothing scrolls sideways, no control is under 44 pixels high, a long row wraps and the standings fit.
RSpec.describe "The history and the draw at phone widths", type: :system do
  include RulesHelpers

  let(:centers) { %w[bel hol den swe nwy spa por tun ser gre] }
  let(:started) { Game.start!(power: "england") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }
  let!(:germany) { game.take_seat!("germany") }

  def phase(number) = game.phases.find_by(number: number)

  # One flag the host answers with an edit, a step-in, a reissue and a second flag left open: every kind of row the history writes.
  def events!(number, center)
    game.flag_board!(france.first, number, "never shown on a page")
    game.edit_position!(number, { "action" => "owner_set", "center" => center, "to" => "germany" })
    StepIn.record!(phase: phase(number), seat: france.first)
    game.reissue_seat!(germany.first)
    game.flag_board!(germany.first, number, nil)
  end

  before do
    (1..8).each do |number|
      events!(number, centers[number]) if [ 2, 5, 8 ].include?(number)
      phase(number).reveal!
    end
    events!(9, centers[9]) # the open phase, which the reopening removes
    game.reopen_latest!(8)
    phase(8).reveal!
    StepIn.record!(phase: phase(9), seat: france.first) # the new open phase holds a step-in, so the draw's count has something to say
  end

  def measure(label, width)
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at #{width}"
    small = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(a:not(p a), button, input:not([type=hidden]))")).filter((el) => {
        const r = el.getBoundingClientRect(); return r.width < 43.5 || r.height < 43.5;
      }).map((el) => el.className || el.tagName)
    JS
    expect(small).to be_empty, "#{label} at #{width}: controls under 44 by 44: #{small.join(', ')}"
  end

  # Every event row holds its words inside the page, and the longest wraps onto more than one line.
  def expect_rows_wrap(label, width)
    rows = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".event-log__row")).map((row) => {
        const r = row.getBoundingClientRect();
        return { height: r.height, right: r.right, scroll: row.scrollWidth, client: row.clientWidth };
      })
    JS
    expect(rows).not_to be_empty, "#{label} has no event rows"
    rows.each { |row| expect(row["scroll"]).to be <= row["client"], "#{label}: an event row overflows at #{width}" }
    expect(rows.map { |row| row["right"] }.max).to be <= width
    expect(rows.map { |row| row["height"] }.max).to be > 60, "#{label}: no event row wraps onto a second line at #{width}"
  end

  # A long list of phases stays one column: every phase item has the same left edge and the same width.
  def expect_one_column(label)
    boxes = evaluate_script("Array.from(document.querySelectorAll('[data-timeline] > li')).map((li) => { const r = li.getBoundingClientRect(); return [r.left, r.width]; })")
    expect(boxes.size).to be >= 8, "#{label} lists fewer phases than the game has"
    expect(boxes.uniq.size).to eq(1), "#{label}: the phases are not one column"
  end

  def expect_standings_fit(label, width)
    box = evaluate_script("(() => { const t = document.querySelector('.sc-table'); const r = t.getBoundingClientRect(); return { left: r.left, right: r.right, rows: t.querySelectorAll('tbody tr').length, scroll: t.scrollWidth, client: t.clientWidth }; })()")
    expect(box["rows"]).to eq(7)
    expect(box["left"]).to be >= 0
    expect(box["right"]).to be <= width, "#{label}: the standings table is wider than the viewport at #{width}"
    expect(box["scroll"]).to be <= box["client"]
  end

  def host_signs_in = visit("/games/#{id}/host-link?token=#{started.host_token}")

  def seat_history(width, full:)
    Capybara.using_session(:france) do # a browser that holds the host cookie is sent to the host's pages
      with_viewport(width) do
        visit "/games/#{id}/seat-link?token=#{france.last}"
        visit "/games/#{id}/history"
        expect(page).to have_css("[data-timeline] li", minimum: 8)
        expect(page).to have_css("[data-event-log]", text: "The host stepped in for")
        expect(page).not_to have_css("[data-removed]") # the removed-phase lines are the host's alone
        measure("a seat's history", width)
        expect_one_column("a seat's history")
        expect_rows_wrap("a seat's history", width) if full
        if full
          click_on "Results it replaced"
          expect(page).to have_css("h1", text: "Results it replaced")
          measure("the replaced results", width)
        end
      end
    end
  end

  def host_history(width, full:)
    with_viewport(width) do
      host_signs_in
      visit "/games/#{id}/history"
      expect(page).to have_css("[data-open-block]")
      expect(page).to have_css("[data-removed] li", minimum: 3)
      measure("the host's history", width)
      expect_one_column("the host's history")
      expect_rows_wrap("the host's history", width) if full
    end
  end

  def confirmation(width)
    with_viewport(width) do
      host_signs_in
      visit "/games/#{id}"
      visit "/games/#{id}/host"
      click_on "Declare a draw after #{phase(8).title}"
      expect(page).to have_css(".confirm .button--danger", text: "Declare a draw")
      expect(page).to have_content("will be removed")
      measure("the draw confirmation", width)
    end
  end

  # The draw is declared, taken back and declared again, so the history holds a withdrawn row and the row that stands.
  def draw_twice!
    game.declare_draw!(8)
    game.reopen_latest!(8)
    phase(8).reveal!
    StepIn.record!(phase: phase(9), seat: france.first)
    game.declare_draw!(8)
  end

  def drawn_history(width, full:)
    Capybara.using_session(:france) do
      with_viewport(width) do
        visit "/games/#{id}/history"
        expect(page).to have_css("[data-standing-draw]", text: "The host declared a draw that the table agreed")
        expect(page).to have_css("[data-event-log]", text: "It was withdrawn when the host reopened")
        expect(page).to have_css(".sc-table")
        measure("a drawn game's history", width)
        expect_standings_fit("a drawn game's history", width)
        expect_rows_wrap("a drawn game's history", width) if full
        if full
          visit "/games/#{id}"
          expect(page).to have_css("[data-game-over]", text: "Game over: the table agreed a draw.")
          measure("a drawn game's seat page", width)
        end
      end
    end
    with_viewport(width) do
      host_signs_in
      visit "/games/#{id}/host"
      expect(page).to have_css(".sc-table")
      measure("a drawn game's host page", width) if full
      visit "/games/#{id}/history"
      expect(page).to have_css("[data-standing-draw] [data-removed]")
      measure("a drawn game's host history", width)
      expect_standings_fit("a drawn game's host history", width)
    end
  end

  it "lays out a seat's history, the host's with the removed-phase lines, the replaced results, the confirmation and a drawn game's standings at 360" do
    seat_history(360, full: true)
    host_history(360, full: true)
    confirmation(360)
    draw_twice!
    drawn_history(360, full: true)
  end

  [ 320, 390 ].each do |width|
    it "keeps the same pages inside the screen at #{width}" do
      seat_history(width, full: false)
      host_history(width, full: false)
      confirmation(width)
      draw_twice!
      drawn_history(width, full: false)
    end
  end
end

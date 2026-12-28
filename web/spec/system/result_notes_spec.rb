require "rails_helper"
require_relative "../support/results_fixtures"

# The words under order and result rows, laid out on a 360-pixel phone. A list hides what overflows it, so a page that does not
# scroll sideways proves nothing about a row: each line and its row are measured themselves.
RSpec.describe "Order and result notes on a narrow phone", type: :system do
  include ResultsFixtures

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") }

  # Every element matched is inside its row, wraps and clips nothing, and the row is inside the screen.
  def expect_fits(selector, label)
    boxes = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(#{selector.to_json})).map((el) => {
        const row = el.closest(".result-row, .unit-row") || el.parentElement;
        const r = el.getBoundingClientRect(), o = row.getBoundingClientRect();
        return { text: el.textContent.trim(), clipped: el.scrollWidth > el.clientWidth || row.scrollWidth > row.clientWidth,
                 outside: r.right > o.right + 0.5 || o.right > document.documentElement.clientWidth + 0.5 };
      })
    JS
    expect(boxes).not_to be_empty, "#{label}: nothing matched #{selector}"
    expect(boxes.select { |box| box["clipped"] || box["outside"] }).to be_empty, "#{label}: a line does not fit at 360"
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at 360"
  end

  def open_orders = visit("/games/#{id}/phases/#{game.open_phase.number}/orders")

  # The results of one phase on England's phone and in the host's reading view, whose type is larger.
  def expect_notes_fit(number, notes)
    visit "/games/#{id}/phases/#{number}/results"
    notes.each { |note| expect(page).to have_css(".result-row__note", text: note) }
    expect_fits(".result-row__note", "results of phase #{number}")
    Capybara.using_session(:host) do
      with_viewport(360) do
        sign_in_as_host(started)
        visit "/games/#{id}/host/phases/#{number}/results"
        notes.each { |note| expect(page).to have_css(".result-group--reading .result-row__note", text: note) }
        expect_fits(".result-row__note", "host's reading of phase #{number}")
      end
    end
  end

  it "fits the order list, the disband sentence and every longer note" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{england.last}"

      phase = game.open_phase
      phase.update_columns(position: rules_position(units: [ %i[england army lon], %i[england fleet nth], %i[england army lvp],
                                                              %i[england fleet nao], %i[england fleet nwg] ]))
      england.first.save_orders!(phase.reload, { "lon" => json_of(move(:england, :lon, :nwy)), "lvp" => json_of(move(:england, :lvp, :nwy)),
                                                 "nth" => json_of(rules_order(:convoy, :england, :nth, from: "lon", to: "nwy")) })
      open_orders
      expect(page).to have_css(".unit-row__order", text: "Move to Norway (NWY), convoy ordered")
      expect(page).to have_css(".unit-row__order", text: "Move to Norway (NWY), needs a convoy")
      expect_fits(".unit-row__order", "the order list")

      # A void order cannot be saved through a seat, so it is handed to the engine directly.
      position = rules_position(units: [ %i[england army lon] ])
      revealed_phase_with_result(game, RulesEngine.adjudicate(position, [ move(:england, :lon, :mos) ]), position: position)
      expect_notes_fit(1, [ "Not a legal order, so it held" ])

      reveal_position!(game, units: [ %i[germany army vie], %i[germany army bud], %i[germany army gal], %i[germany army tri],
                                      %i[germany army tyr], %i[germany army war] ],
                             phase: "retreat", dislodged: [ %i[austria army vie boh], %i[russia army war pru] ], orders: [])
      expect_notes_fit(2, [ "Removed (nowhere to retreat)", "Removed (no order given)" ])

      game.open_phase.update_columns(position: rules_position(units: [ %i[england army lon], %i[england army edi] ],
                                                             ownership: { lon: :england }, season: "fall", phase: "adjustment"))
      open_orders
      # The sentence stays with the unit list: only the board map's link comes between them.
      sentence = "p:has(+ a.board-map-link + ul.list)"
      expect(page).to have_css(sentence, text: "If you don't choose, your unit farthest from your supply centers goes first.")
      expect_fits(sentence, "the disband sentence")
    end
  end
end

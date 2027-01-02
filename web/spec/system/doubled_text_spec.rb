require "rails_helper"
require_relative "../support/results_fixtures"

# The header, the phase header and "Who has submitted" at phone width with large text (docs/design-system.md, "Stylesheet rules").
RSpec.describe "Large text at phone width", type: :system do
  include ResultsFixtures

  let(:started) { Game.start!(host: host_account, power: "england") }
  let(:game) { started.game }
  let(:id) { game.public_id }

  # The boxes that are measured.
  def header_row = ".app-header .app-column"
  def phase_header = ".phase-header"
  def state_row = ".seat-status__row"

  def take_the_seat = visit("/games/#{id}/seat-link?token=#{started.seat_token}")

  # One seat of each kind the first turn can show: submitted, not submitted and not joined.
  def seat_the_table
    game.take_seat!("france")
    game.take_seat!("germany").first.save_orders!(game.current_phase, {}, submit: true)
  end

  def end_the_game
    reveal_position!(game, units: [ %i[england fleet lon] ], orders: [])
    game.declare_draw!(1, by: host_account)
  end

  # Enlarges the text in a wide face, as a Linux or Android phone has, so the words are as wide here as there.
  def enlarge_the_text(size = "200%")
    execute_script(<<~JS, size)
      document.documentElement.style.setProperty("--font-sans", 'Verdana, "DejaVu Sans", sans-serif')
      document.documentElement.style.fontSize = arguments[0]
    JS
  end

  # What in these boxes leaves its own box or the screen. The boxes are measured one by one: a list hides what runs past it, and the
  # page does not scroll sideways for it.
  def past_the_edge(selector)
    expect(page).to have_css(selector)
    evaluate_script(<<~JS, selector)
      Array.from(document.querySelectorAll(arguments[0])).flatMap((box) => {
        const r = box.getBoundingClientRect()
        const right = Math.min(r.right, document.documentElement.clientWidth)
        return Array.from(box.querySelectorAll("*")).filter((el) => !el.closest("svg"))
          .filter((el) => el.getBoundingClientRect().right > right + 0.5 || el.getBoundingClientRect().left < r.left - 0.5)
          .map((el) => el.textContent.replace(/\\s+/g, " ").trim())
      })
    JS
  end

  # The words in these boxes that are broken over two lines.
  def split_words(selector)
    evaluate_script(<<~JS, selector)
      Array.from(document.querySelectorAll(arguments[0])).flatMap((box) => {
        const walker = document.createTreeWalker(box, NodeFilter.SHOW_TEXT)
        const split = []
        for (let node; (node = walker.nextNode());) {
          for (const word of node.data.matchAll(/\\S+/g)) {
            const range = document.createRange()
            range.setStart(node, word.index)
            range.setEnd(node, word.index + word[0].length)
            const tops = Array.from(range.getClientRects()).filter((r) => r.width > 0.5).map((r) => Math.round(r.top))
            if (new Set(tops).size > 1) split.push(word[0])
          }
        }
        return split
      })
    JS
  end

  def expect_whole(selector)
    expect([ current_path, past_the_edge(selector), split_words(selector) ]).to eq([ current_path, [], [] ])
  end

  # Whether the two elements stand beside each other, not one under the other.
  def beside?(first, second)
    evaluate_script(<<~JS, first, second)
      (() => {
        const a = document.querySelector(arguments[0]).getBoundingClientRect()
        const b = document.querySelector(arguments[1]).getBoundingClientRect()
        return a.top < b.bottom && b.top < a.bottom
      })()
    JS
  end

  it "keeps the header's link to sign in on the screen" do
    with_viewport(360) do
      visit "/about"
      enlarge_the_text
      expect(page).to have_link("Sign in", class: "app-header__link")
      expect_whole(header_row)
    end
  end

  it "keeps the header's link to the account on the screen" do
    with_viewport(360) do
      sign_in_browser(host_account)
      visit "/account"
      expect(page).to have_link("Account", class: "app-header__link")
      enlarge_the_text
      expect_whole(header_row)
    end
  end

  it "breaks no word of the phase header on the seat page and the order screen" do
    with_viewport(360) do
      take_the_seat
      [ "/games/#{id}", "/games/#{id}/phases/1/orders" ].each do |path|
        visit path
        expect(page).to have_css("#{phase_header} .power-badge")
        enlarge_the_text
        expect_whole(phase_header)
      end
    end
  end

  it "breaks no word of the phase header on a game card" do
    with_viewport(360) do
      take_the_seat
      visit "/"
      expect(page).to have_css(".game-card #{phase_header} .power-badge")
      enlarge_the_text
      expect_whole(phase_header)
    end
  end

  it "breaks no word of the phase header on an ended game's board" do
    with_viewport(360) do
      end_the_game
      take_the_seat
      visit "/games/#{id}/board"
      expect(page).to have_css("#{phase_header} .power-badge")
      enlarge_the_text
      expect_whole(phase_header)
    end
  end

  it "keeps the state words of \"Who has submitted\" on the seat page" do
    with_viewport(360) do
      seat_the_table
      take_the_seat
      visit "/games/#{id}"
      expect(page).to have_css(".seat-status__state", text: "Not submitted")
      enlarge_the_text
      expect_whole(state_row)
    end
  end

  # The host page's rows sit inside the host section, so they are the narrowest. The list cuts off what passes a row, well
  # inside the screen's edge, so each badge and state is measured against its own row.
  it "keeps each power's badge and state inside its row on the host page" do
    with_viewport(360) do
      seat_the_table
      sign_in_browser(host_account)
      visit "/games/#{id}/host"
      expect(page).to have_css(".host-section #{state_row} .power-badge", count: 7)
      expect(page).to have_css(".seat-status__state", text: "Not submitted")
      enlarge_the_text
      expect_whole(".host-section #{state_row}")
    end
  end

  # Past the size where a phase's longest word fits a whole line, the word breaks rather than running off the screen.
  it "breaks a phase name too long for the line, with the text at four times" do
    with_viewport(360) do
      take_the_seat
      visit "/games/#{id}"
      expect(page).to have_css("#{phase_header}__title")
      enlarge_the_text("400%")

      past = evaluate_script(<<~JS)
        (() => {
          const range = document.createRange()
          range.selectNodeContents(document.querySelector(".phase-header__title"))
          return Math.max(...Array.from(range.getClientRects()).map((r) => r.right)) - document.documentElement.clientWidth
        })()
      JS
      expect(past).to be <= 0
    end
  end

  it "keeps each pair side by side with the text at its normal size" do
    seat_the_table
    take_the_seat
    with_viewport(360) do
      visit "/games/#{id}"
      expect(page).to have_css(".seat-status__state", text: "Not submitted")
      enlarge_the_text("100%")
      expect(beside?(".app-header__name", ".app-header__link")).to be(true)
      expect(beside?("#{phase_header}__title", "#{phase_header} .power-badge")).to be(true)

      sign_in_browser(host_account)
      visit "/games/#{id}/host"
      expect(page).to have_css(".host-section #{state_row}", count: 7)
      enlarge_the_text("100%")
      dropped = evaluate_script(<<~JS)
        Array.from(document.querySelectorAll(".host-section .seat-status__row")).flatMap((row) => {
          const badge = row.querySelector(".power-badge")
          return row.querySelector(".seat-status__state").getBoundingClientRect().top >= badge.getBoundingClientRect().bottom ? [ badge.textContent.trim() ] : []
        })
      JS
      expect(dropped).to eq([])
    end
  end
end

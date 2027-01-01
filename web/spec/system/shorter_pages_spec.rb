require "rails_helper"
require "support/rules_helpers"
require_relative "../support/cable_streams"

# The closed sections of the seat and host pages in a browser: what opens them, and what a page redrawn in place keeps
# (docs/design-system.md, "Closed section"; docs/behavior/live-updates.md, "What a redraw keeps").
RSpec.describe "Closed sections", type: :system do
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england_seat_and_token) { game.take_seat!("england") }

  BOARD_CHECK = "details#board-check-fold".freeze

  def open_seat_page
    visit "/games/#{id}/seat-link?token=#{england_seat_and_token.last}"
    visit "/games/#{id}"
    server_holds(id, "Results", "SeatStatus")
    confirmed
  end

  def summary(section) = find("#{section} > summary")

  def open?(section) = page.has_css?("#{section}[open]", wait: 0)

  # Redraws the page in place, as a form that comes back to its own page does, and returns when the redraw has happened.
  def redraw_in_place
    execute_script("document.addEventListener('turbo:load', () => { window.redrawn = true }, { once: true }); window.redrawn = false")
    execute_script("Turbo.visit(location.href, { action: 'replace' })")
    page.document.synchronize(5) { evaluate_script("window.redrawn") || raise(Capybara::ElementNotFound, "not redrawn yet") }
  end

  def reveal = game.open_phase.reveal!

  it "keeps a section a person opened through a redraw" do
    with_viewport(390, 844) do
      open_seat_page
      open_section("board-check-fold")
      execute_script("document.querySelector('[name=\"flag[note]\"]').removeAttribute('maxlength')")
      find_field("What looks wrong? (optional)").fill_in(with: "x" * 141)
      mark_document
      click_button "This doesn't match the table"

      expect(page).to have_css(".app-main .banner--danger", text: "Keep the note to 140 characters.")
      expect(evaluate_script("window.sameDocument")).to be(true)
      expect(page).to have_css("#{BOARD_CHECK}[open]")
    end
  end

  it "keeps a section opened from the keyboard, and closes it from the keyboard" do
    with_viewport(390, 844) do
      open_seat_page
      summary(BOARD_CHECK).send_keys(:enter)
      expect(page).to have_css("#{BOARD_CHECK}[open]")

      mark_document
      reveal
      expect(page).to have_css("#results-heading")
      server_holds(id, "Results", "SeatStatus")
      expect(evaluate_script("window.sameDocument")).to be(true)
      expect(page).to have_css("#{BOARD_CHECK}[open]")

      summary(BOARD_CHECK).send_keys(:space)
      expect(page).to have_no_css("#{BOARD_CHECK}[open]")
    end
  end

  it "keeps a section closed that a person opened and closed again" do
    with_viewport(390, 844) do
      open_seat_page
      2.times { summary(BOARD_CHECK).click }
      redraw_in_place

      expect(open?(BOARD_CHECK)).to be(false)
    end
  end

  # The page's own opening sends no click, so a redraw that draws it closed closes it.
  it "lets the page close a section it opened itself" do
    with_viewport(390, 844) do
      open_seat_page
      execute_script("document.querySelector('#{BOARD_CHECK}').open = true")
      expect(open?(BOARD_CHECK)).to be(true)
      redraw_in_place

      expect(page).to have_no_css("#{BOARD_CHECK}[open]")
    end
  end

  it "keeps what is opened on the board map page" do
    with_viewport(390, 844) do
      visit "/games/#{id}/seat-link?token=#{england_seat_and_token.last}"
      visit "/games/#{id}/board"
      server_holds(id, "Results")
      confirmed
      summary("details#board-words").click
      mark_document
      reveal

      expect(page).to have_text(/Fall 1901/i)
      expect(evaluate_script("window.sameDocument")).to be(true)
      expect(page).to have_css("details#board-words[open]")
    end
  end

  it "draws each closed section as a native disclosure with a heading and a full tap target" do
    with_viewport(390, 844) do
      open_seat_page
      sections = evaluate_script(<<~JS)
        Array.from(document.querySelectorAll("details")).map((section) => {
          const summary = section.querySelector(":scope > summary")
          return [ section.id !== "", section.hasAttribute("role") || summary.hasAttribute("role"),
                   summary.querySelector("h2, h3") !== null, summary.getBoundingClientRect().height >= 44 ]
        })
      JS

      expect(sections).not_to be_empty
      expect(sections).to all(eq([ true, false, true, true ]))
    end
  end

  it "catalogues the closed section" do
    visit "/styleguide"

    expect(page).to have_css("section[data-component=fold] > details.fold.fold--box", count: 1)
    expect(Rails.root.join("docs/design-system.md").readlines.grep(/`\.fold`.*#396 \(built\)/)).not_to be_empty
  end

  it "opens and closes with scripts off" do
    visit "/games/#{id}/seat-link?token=#{england_seat_and_token.last}"
    page.driver.browser.execute_cdp("Emulation.setScriptExecutionDisabled", value: true)
    begin
      visit "/games/#{id}"
      summary(BOARD_CHECK).click
      expect(page).to have_css("#{BOARD_CHECK}[open]")
      summary(BOARD_CHECK).click
      expect(page).to have_no_css("#{BOARD_CHECK}[open]")
    ensure
      page.driver.browser.execute_cdp("Emulation.setScriptExecutionDisabled", value: false)
    end
  end
end

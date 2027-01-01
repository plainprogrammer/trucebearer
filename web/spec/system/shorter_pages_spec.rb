require "rails_helper"
require_relative "../support/results_fixtures"
require_relative "../support/cable_streams"

# The closed sections of the seat and host pages in a browser: what opens them, and what a page redrawn in place keeps
# (docs/design-system.md, "Closed section"; docs/behavior/live-updates.md, "What a redraw keeps").
RSpec.describe "Closed sections", type: :system do
  include CableStreams
  include ResultsFixtures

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

  def open_host_page
    sign_in_as_host(started)
    visit "/games/#{id}/host"
    server_holds(id, "HostFlags", "Results", "SeatStatus")
    confirmed
  end

  # Each closed section on the page: it has an id, it or its summary has a role, its summary holds a heading, and is a full tap target.
  def disclosures
    evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("details")).map((section) => {
        const summary = section.querySelector(":scope > summary")
        return [ section.id !== "", section.hasAttribute("role") || summary.hasAttribute("role"),
                 summary.querySelector("h2, h3") !== null, summary.getBoundingClientRect().height >= 44 ]
      })
    JS
  end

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

  it "draws each closed section as a native disclosure with a heading and a full tap target, on both pages" do
    reveal
    reveal
    with_viewport(390, 844) do
      [ -> { open_seat_page }, -> { open_host_page } ].each do |open_page|
        open_page.()

        expect(disclosures.size).to be >= 3
        expect(disclosures).to all(eq([ true, false, true, true ]))
      end
    end
  end

  # The host's reading view has larger type for the rows it opens to. A summary is a label, like every other one.
  it "writes a closed power's words at the size of the other summaries" do
    reveal
    with_viewport(390, 844) do
      open_host_page
      sizes = evaluate_script(<<~JS)
        ["results-austria", "seats"].map((id) => getComputedStyle(document.querySelector(`details#${id} > summary > span`)).fontSize)
      JS

      expect(sizes.uniq.size).to eq(1), sizes.inspect
    end
  end

  it "keeps The other powers open through the next reveal" do
    reveal
    with_viewport(390, 844) do
      open_seat_page
      open_section("other-powers")
      mark_document
      reveal

      expect(page).to have_css("#results-heading", text: "Fall 1901")
      expect(evaluate_script("window.sameDocument")).to be(true)
      expect(page).to have_css("details#other-powers[open] [data-power='turkey']")
    end
  end

  it "keeps what the host opened when a flag arrives and when the next reveal reorders the groups" do
    reveal
    # Joining closes, so the page draws Seats closed and only the person's click can have opened it.
    %w[france turkey].each { |power| game.take_seat!(power) }
    game.close_joining!
    with_viewport(390, 844) do
      open_host_page
      open_section("results-turkey")
      expect(page).to have_no_css("details#seats[open]")
      open_section("seats")
      mark_document
      game.flag_board!(england_seat_and_token.first, 2, "Mine has moved")
      expect(page).to have_css(".drift-flag")
      expect(page).to have_css("details#results-turkey[open]")
      expect(page).to have_css("details#seats[open]")

      server_holds(id, "HostFlags", "Results", "SeatStatus")
      reveal_position!(game, units: [ %i[turkey fleet ank], %i[france army par], %i[germany army bur], %i[germany army pic] ],
                             orders: [ [ :move, :germany, :bur, { "destination" => { "province" => "par", "coast" => nil } } ],
                                       [ :support_move, :germany, :pic, { "from" => "bur", "to" => "par" } ] ])

      expect(page).to have_css("section[data-results] .result-group:first-of-type[data-power='france'] details[open]")
      expect(evaluate_script("window.sameDocument")).to be(true)
      expect(page).to have_css("details#results-turkey[open]")
      expect(page).to have_css("details#seats[open]")
    end
  end

  it "closes Seats the page had opened once joining is closed" do
    with_viewport(390, 844) do
      open_host_page
      expect(page).to have_css("details#seats[open]")
      mark_document
      game.close_joining!
      game.flag_board!(england_seat_and_token.first, 1, "Mine has moved")

      expect(page).to have_css(".drift-flag")
      expect(evaluate_script("window.sameDocument")).to be(true)
      expect(page).to have_no_css("details#seats[open]")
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

  # Two and a half screens of 844 pixels, after the first movement phase from the start, with seven powers, every seat held,
  # joining closed and no notice.
  describe "the height of the pages" do
    let(:limit) { 2110 }

    before do
      submit_every_seat!(game, game.current_phase)
      game.close_joining!
      reveal
    end

    def height = evaluate_script("document.documentElement.scrollHeight")

    def button_bottom = evaluate_script("document.querySelector('[aria-labelledby=reveal-heading] a.button').getBoundingClientRect().bottom + window.scrollY")

    it "holds the seat page to two and a half screens" do
      with_viewport(390, 844) do
        open_seat_page
        expect(page).to have_css("details#other-powers")

        expect(height).to be <= limit
      end
    end

    it "holds the host page to two and a half screens, with Reveal orders on the first, with a game name and without" do
      with_viewport(390, 844) do
        visit "/games/#{id}/seat-link?token=#{started.seat_token}"
        open_host_page
        expect(page).to have_css("details#change-game")
        expect(page).to have_link("Your own seat") # the host's seat is held, and the button sits above the Reveal block

        expect(height).to be <= limit
        expect(button_bottom).to be <= 844

        game.update!(name: "The Thursday night table at the back end") # the longest a name can be: it wraps
        visit "/games/#{id}/host"
        expect(page).to have_css("[data-game-name]")

        expect(button_bottom).to be <= 844
      end
    end
  end
end

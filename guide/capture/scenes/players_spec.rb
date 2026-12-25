require "rails_helper"
require_relative "../camera"
require Rails.root.join("spec/support/rules_helpers").to_s

# Part 1 chapters. A "Friday Night" game hosted by England; France is the player we follow.
RSpec.describe "Guide: players", type: :system do
  include RulesHelpers

  let(:started) { Game.start!(host: host_account, power: "england", name: "Friday Night") }
  let(:game) { started.game }
  let(:id) { game.public_id }

  def seat_browser(seat_and_token)
    phone!
    visit "/games/#{id}/seat-link?token=#{seat_and_token.last}"
  end

  def tap_on(cam, text, caption, see:)
    cam.tap(find(:link_or_button, text, match: :first), caption) { click_on text, match: :first }
    expect(page).to have_css("h1", text: see)
  end

  it "02 enters orders" do
    france = game.take_seat!("france")
    cam = camera("02-orders")
    seat_browser(france)
    expect(page).to have_css("h1", text: "You hold France")
    cam.shot("Your seat shows what this phase needs")
    tap_on(cam, "Enter orders", "Tap to give your units orders", see: "Your orders")
    cam.shot("Each unit you hold has a row")
    tap_on(cam, "Fleet in Brest", "Tap a unit", see: "What should it do?")
    tap_on(cam, "Move", "Choose what it does", see: "Move where?")
    tap_on(cam, "Mid-Atlantic Ocean", "Choose where it goes", see: "Your orders")
    tap_on(cam, "Army in Paris", "Next unit", see: "What should it do?")
    tap_on(cam, "Move", "Move", see: "Move where?")
    tap_on(cam, "Burgundy", "To Burgundy", see: "Your orders")
    cam.shot("A unit with no order holds")
    submit = find("button", text: /Submit orders/)
    cam.tap(submit, "Submit when you're ready") { submit.click }
    expect(page).to have_text("Submitted")
    cam.shot("You can still change an order until the reveal", hold: 2.4)
  end

  it "03 waits for the table" do
    france = game.take_seat!("france")
    others = %w[germany italy].map { |p| game.take_seat!(p) }
    cam = camera("03-waiting")
    seat_browser(france)
    expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all, wait: 5)
    status = find("h2", text: "Who has submitted")
    cam.shot("The table's status, live on every phone", scroll_to: status)
    phase = game.open_phase
    others.each_with_index do |(seat, _), i|
      seat.save_orders!(phase, {}, submit: true)
      sleep 1.2
      cam.shot(i.zero? ? "Rows turn to Submitted as players finish" : "Nobody sees anyone else's orders", scroll_to: status)
    end
  end
end

RSpec.describe "Guide: players, after the reveal", type: :system do
  include RulesHelpers

  let(:started) { Game.start!(host: host_account, power: "england", name: "Friday Night") }
  let(:game) { started.game }
  let(:id) { game.public_id }

  def order(seat_token, unit, action, where)
    visit "/games/#{id}/seat-link?token=#{seat_token}"
    visit "/games/#{id}/phases/#{game.open_phase.number}/orders"
    click_on unit
    click_on action
    click_on where
    expect(page).to have_css("h1", text: "Your orders")
  end

  it "04 reads the results" do
    france = game.take_seat!("france")
    germany = game.take_seat!("germany")
    using_session(:germany) do
      order(germany.last, "Army in Munich", "Move", "Burgundy")
      click_on "Submit orders"
    end
    # The host's own seat, unfilmed, so "Everyone has submitted" is true on screen.
    game.seats.find_by(power: "england").save_orders!(game.open_phase, {}, submit: true)
    using_session(:france) do
      phone!
      order(france.last, "Army in Paris", "Move", "Burgundy")
      order(france.last, "Fleet in Brest", "Move", "Mid-Atlantic Ocean")
      click_on "Submit orders"
      visit "/games/#{id}"
      visit "/games/#{id}"
      expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all, wait: 5, minimum: 1)
    end
    cam = camera("04-results")
    using_session(:france) { cam.shot("Everyone has submitted. The host reveals") }
    using_session(:host) do
      sign_in_as_host(started)
      visit "/games/#{id}/host"
      click_on "Reveal orders"
      click_button "Reveal orders"
      expect(page).to have_text("was revealed")
    end
    using_session(:france) do
      # The seat page lists France's units too, so without this the stills can film it and still pass.
      expect(page).to have_css("[data-results]", wait: 5)
      sleep 2
      cam.shot("Results appear on every phone", hold: 2.4)
      cam.shot("Each order, and what happened to it", scroll_to: find(".list__row, li", text: "Army in Paris", match: :first), hold: 2.6)
      cam.shot("Bounces are spelled out for both sides", scroll_to: find(".list__row, li", text: "Army in Munich", match: :first), hold: 2.6)
      cam.shot("Move the pieces on the board to match", hold: 2.4)
    end
  end

  it "05 retreats and builds" do
    cam = camera("05-retreat-build")
    retreat = Game.start!(host: host_account, power: "england", name: "Friday Night")
    seat = retreat.game.take_seat!("austria")
    retreat.game.open_phase.update_columns(position: rules_position(units: [ %i[germany army vie] ], dislodged: [ %i[austria army vie boh] ],
                                                                      season: "spring", year: 1902, phase: "retreat"))
    phone!
    visit "/games/#{retreat.game.public_id}/seat-link?token=#{seat.last}"
    cam.shot("If your unit was dislodged, you retreat it")
    click_on "Enter orders"
    cam.shot("Same screens, fewer choices")
    row = first(".unit-row")
    cam.tap(row, "Tap the dislodged unit") { row.click }
    expect(page).to have_css("h1", text: "What should it do?")
    cam.shot("Retreat, or disband it")

    build = Game.start!(host: host_account, power: "germany", name: "Friday Night")
    eng = build.game.take_seat!("england")
    build.game.open_phase.update_columns(position: rules_position(units: [ %i[england fleet nth], %i[england army nwy] ],
                                                                    ownership: { lon: :england, edi: :england, lvp: :england, nwy: :england, bel: :england },
                                                                    season: "fall", year: 1901, phase: "adjustment"))
    visit "/games/#{build.game.public_id}/seat-link?token=#{eng.last}"
    click_on "Enter orders"
    cam.shot("After Fall, you may build or disband", hold: 2.2)
    row = first(".unit-row")
    cam.tap(row, "Pick a free home center") { row.click }
    cam.shot("Choose what to build", hold: 2.2)
  end

  it "06 flags the board" do
    france = game.take_seat!("france")
    using_session(:host) do
      phone!
      sign_in_as_host(started)
      visit "/games/#{id}/host"
      expect(page).to have_css("turbo-cable-stream-source[connected]", count: 3, visible: :all, wait: 5)
    end
    cam = camera("06-flag")
    using_session(:france) do
      phone!
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}"
      check = find("section.board-check")
      cam.shot("Check your units against the pieces on the table", scroll_to: check, hold: 2.2)
      note = find_field("What looks wrong? (optional)")
      note.fill_in(with: "My fleet is in Gascony, not Brest")
      cam.shot("Something's off? Say what, if you like", scroll_to: note)
      button = find_button("This doesn't match the table")
      cam.tap(button, "Tell the host", hold: 1.4) { button.click }
      expect(page).to have_css(".banner--info", text: "You told the host at")
      execute_script("document.querySelector('.banner--info').scrollIntoView({block: 'center'})")
    end
    using_session(:host) do
      expect(page).to have_css(".drift-flag .banner--warning", text: "France says the board doesn't match the table", wait: 5)
      execute_script("document.querySelector('.drift-flag').scrollIntoView({block: 'center'})")
    end
    cam.pair("The host sees it right away, with your note", left: :france, right: :host, hold: 3.2)
  end

  it "07 keeps the seat with an account" do
    cam = camera("07-claim")
    phone!
    visit "/join/#{game.join_code}"
    click_button "France"
    expect(page).to have_css("h1", text: "You hold France")
    button = find(:button, "Sign in to claim this seat")
    cam.tap(button, "Sign in to keep your seat on any phone", hold: 1.6) { button.click }
    expect(page).to have_current_path("/sign-in")
    cam.shot("Use a passkey, or get an emailed link")
    sign_in_by_email_link("ann@example.org")
    claim = find(:button, "Claim this seat")
    cam.tap(claim, "Claim it", hold: 1.6) { claim.click }
    sleep 1
    cam.shot("The seat is yours")
    visit "/"
    cam.shot("Your games are on the home page", hold: 2.4)
  end
end

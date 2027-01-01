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
    expect(page).to have_css("#turn h2", text: "Your turn to order")
    cam.shot("Your seat says it's your turn")
    tap_on(cam, "Enter orders", "Tap to give your units orders", see: "Your orders")
    cam.shot("A row for each unit. The board map is a tap away")
    tap_on(cam, "Fleet in Brest", "Tap a unit", see: "What should it do?")
    tap_on(cam, "Mid-Atlantic Ocean", "Tap where it should go", see: "Your orders")
    tap_on(cam, "Army in Paris", "Next unit", see: "What should it do?")
    tap_on(cam, "Burgundy", "Two taps for a move", see: "Your orders")
    cam.shot("A unit with no order holds")
    submit = find("button", text: /Submit orders/)
    cam.tap(submit, "Submit when you're ready") { submit.click }
    # Submit lands on the seat page, so wait for its new state rather than for a word the order screen also had.
    expect(page).to have_css("#turn h2", text: "Orders submitted")
    cam.shot("You can still change them until the reveal", hold: 2.4)
  end

  it "03 waits for the table" do
    table = fill_table!(game)
    france = table["france"]
    germany, italy = table.values_at("germany", "italy").map(&:first)
    phase = game.open_phase
    france.first.save_orders!(phase, {}, submit: true)
    cam = camera("03-waiting")
    seat_browser(france)
    expect(page).to have_css("#turn h2", text: "Orders submitted")
    expect(page).to have_css("turbo-cable-stream-source[connected]", count: 2, visible: :all, wait: 5)
    # The whole list fits under the block, so the page is never scrolled and the header stays whole.
    cam.shot("You've submitted. The table's status is live", hold: 2.4)
    # One at a time: the test server can deliver two broadcasts out of order, and each one carries the whole list.
    submit_and_wait = lambda do |seat, submitted|
      seat.save_orders!(phase, {}, submit: true)
      expect(page).to have_css(".seat-status__state", exact_text: "Submitted", count: submitted, wait: 5)
    end
    submit_and_wait.call(germany, 2)
    cam.shot("Rows turn to Submitted as players finish")
    submit_and_wait.call(italy, 3)
    cam.shot("Nobody sees anyone else's orders")
    # The rest unfilmed, England last, as the host's own seat.
    table.values_at("austria", "russia", "turkey").map(&:first).each.with_index(4) { |seat, submitted| submit_and_wait.call(seat, submitted) }
    submit_and_wait.call(game.seats.find_by(power: "england"), 7)
    # The block at the top follows the list, one fetch behind it.
    expect(page).to have_css("#turn h2", text: "Everyone has submitted", wait: 5)
    cam.shot("Everyone is in. The host can reveal", hold: 2.2)
  end
end

RSpec.describe "Guide: players, after the reveal", type: :system do
  include RulesHelpers

  let(:started) { Game.start!(host: host_account, power: "england", name: "Friday Night") }
  let(:game) { started.game }
  let(:id) { game.public_id }

  def order(seat_token, unit, where)
    visit "/games/#{id}/seat-link?token=#{seat_token}"
    visit "/games/#{id}/phases/#{game.open_phase.number}/orders"
    click_on unit
    click_on where
    expect(page).to have_css("h1", text: "Your orders")
  end

  it "04 reads the results" do
    table = fill_table!(game)
    france, germany = table.values_at("france", "germany")
    using_session(:germany) do
      order(germany.last, "Army in Munich", "Burgundy")
      click_on "Submit orders"
      expect(page).to have_css("#turn h2", text: "Orders submitted")
    end
    # The other seats, unfilmed, so "Everyone has submitted" is true on screen.
    others = table.values_at("austria", "italy", "russia", "turkey").map(&:first) + [ game.seats.find_by(power: "england") ]
    others.each { |seat| seat.save_orders!(game.open_phase, {}, submit: true) }
    using_session(:france) do
      phone!
      order(france.last, "Army in Paris", "Burgundy")
      order(france.last, "Fleet in Brest", "Mid-Atlantic Ocean")
      click_on "Submit orders"
      expect(page).to have_css("#turn h2", text: "Everyone has submitted")
      # A full load, so the streams the reveal arrives on are sure to be listening.
      visit "/games/#{id}"
      expect(page).to have_css("#turn h2", text: "Everyone has submitted")
      expect(page).to have_css("turbo-cable-stream-source[connected]", count: 2, visible: :all, wait: 5)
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
      expect(page).to have_css("#turn h2", text: "Your turn to order", wait: 5)
      sleep 2
      cam.shot("Results appear, and the next turn is open", hold: 2.4)
      cam.shot("Your own orders come first, with what happened", scroll_to: find(".list__row, li", text: "Army in Paris", match: :first), hold: 2.6)
      others = find("#other-powers summary")
      cam.tap(others, "Tap for everyone else's", hold: 1.4) { others.click }
      expect(page).to have_css("#other-powers[open]")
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
    expect(page).to have_css("#turn h2", text: "Your turn to order")
    cam.shot("If your unit was dislodged, you retreat it")
    click_on "Enter orders"
    expect(page).to have_css("h1", text: "Your orders")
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
    expect(page).to have_css("#turn h2", text: "Your turn to order")
    click_on "Enter orders"
    expect(page).to have_css("h1", text: "Your orders")
    cam.shot("After Fall, you may build or disband", hold: 2.2)
    row = first(".unit-row")
    cam.tap(row, "Pick a free home center") { row.click }
    expect(page).to have_css("h1", text: "What to build?")
    cam.shot("Choose what to build", hold: 2.2)
  end

  it "06 flags the board" do
    france = game.take_seat!("france")
    using_session(:host) do
      phone!
      sign_in_as_host(started)
      # The host's phone holds the host's own seat, as it does after creating a game.
      visit "/games/#{id}/seat-link?token=#{started.seat_token}"
      visit "/games/#{id}/host"
      expect(page).to have_css("turbo-cable-stream-source[connected]", count: 3, visible: :all, wait: 5)
    end
    cam = camera("06-flag")
    using_session(:france) do
      phone!
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}"
      fold = find(".board-check summary")
      cam.tap(fold, "Open Check the board on your seat page") { fold.click }
      expect(page).to have_css(".board-check details[open]")
      cam.shot("Check your units against the pieces on the table", scroll_to: find("section.board-check"), hold: 2.2)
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
    cam.tap(button, "Sign in to claim your seat", hold: 1.6) { button.click }
    expect(page).to have_current_path("/sign-in")
    cam.shot("Use a passkey, or ask for an email")
    fill_in "Email address", with: "ann@example.org"
    ActionMailer::Base.deliveries.clear
    with_mail_on do
      click_button "Email me a link"
      expect(page).to have_css("h1", text: "Check your email")
    end
    # The code rather than the link: it signs in where it was asked for, which is what an app on the Home Screen needs.
    fill_in "Code from the email", with: ActionMailer::Base.deliveries.last.text_part.body.to_s[/^\d{8}\b/]
    enter = find(:button, "Sign in")
    cam.tap(enter, "Type the code where you asked for it", hold: 1.8) { enter.click }
    claim = find(:button, "Claim this seat")
    cam.tap(claim, "Claim it", hold: 1.6) { claim.click }
    held = find("h2", text: "Your account holds this seat")
    cam.shot("The seat is yours", scroll_to: held, hold: 2.4)
    visit "/"
    expect(page).to have_css("h2", text: "Your games")
    cam.shot("Your games are on the home page", hold: 2.4)
  end
end

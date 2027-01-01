require "rails_helper"
require_relative "../camera"

# Part 2 chapters: the host (England) runs "Friday Night".
RSpec.describe "Guide: hosts", type: :system do
  let(:started) { Game.start!(host: host_account, power: "england", name: "Friday Night") }
  let(:game) { started.game }
  let(:id) { game.public_id }

  def host!
    phone!
    sign_in_browser(host_account)
    # The host's phone holds the host's own seat, as it does after creating a game.
    visit "/games/#{id}/seat-link?token=#{started.seat_token}"
    visit "/games/#{id}/host"
  end

  def tap_link(cam, text, caption, hold: 1.2)
    el = page.first(:link_or_button, text, minimum: 0) || find("a, button", text: Regexp.new(text.split.map { |w| Regexp.escape(w) }.join("\\s*")), match: :first)
    cam.tap(el, caption, hold: hold) { el.click }
  end

  # The host page folds most controls into closed sections, each with an id of its own.
  def open_section(cam, id, caption)
    summary = find("##{id} summary")
    cam.tap(summary, caption, hold: 1.4) { summary.click }
    expect(page).to have_css("##{id}[open]")
  end

  it "08 creates a game" do
    cam = camera("08-create")
    phone!
    sign_in_browser(host_account)
    visit "/"
    tap_link(cam, "Create a game", "Signed in, tap Create a game")
    expect(page).to have_css("h1", text: "Create a game")
    fill_in "Game name (optional)", with: "Friday Night"
    cam.shot("Name it if you like", scroll_to: find_field("Game name (optional)"))
    tap_link(cam, "England", "Take your own power: you play too")
    expect(page).to have_css("h1", text: "Your game")
    cam.shot("This is your host page", hold: 2.4)
  end

  it "09 gets everyone in" do
    cam = camera("09-everyone-in")
    host!
    cam.shot("Show the QR code to the table", scroll_to: find(".qr-card"), hold: 2.2)
    %w[france germany italy russia].each { |p| game.take_seat!(p) }
    visit "/games/#{id}/host"
    cam.shot("Seats fill as players join", scroll_to: find(:xpath, "//*[self::h2 or self::h3][normalize-space()='Seats']"), hold: 2.2)
    tap_link(cam, "Close joining", "When everyone is in, close joining")
    expect(page).to have_css("h1", text: "Close joining")
    cam.shot("Powers nobody took can be stepped into later")
    tap_link(cam, "Close joining", "Confirm")
    expect(page).to have_text("Joining is closed")
    cam.shot("Joining is closed", scroll_to: find("p", exact_text: "Joining is closed."), hold: 2.2)
  end

  it "10 runs a phase" do
    cam = camera("10-run-phase")
    seats = fill_table!(game).values.map(&:first)
    host!
    # A submit saved before the page's three streams connect never reaches it, and the still would show the old list.
    expect(page).to have_css("turbo-cable-stream-source[connected]", count: 3, visible: :all, wait: 5)
    cam.shot("Watch who has submitted", scroll_to: find("section[aria-labelledby='reveal-heading']"))
    # One at a time: the test server can deliver two broadcasts out of order, and each one carries the whole list.
    [ *seats, game.seats.find_by(power: "england") ].each.with_index(1) do |seat, submitted|
      seat.save_orders!(game.open_phase, {}, submit: true)
      expect(page).to have_css(".seat-status__state", exact_text: "Submitted", count: submitted, wait: 5)
    end
    expect(page).to have_css("#turn h2", text: "The table is waiting for you", wait: 5)
    cam.shot("Everyone is in: the table is waiting for you", scroll_to: find("#turn h2"))
    tap_link(cam, "Review and reveal", "Tap Review and reveal")
    expect(page).to have_css("h1", text: /Reveal/)
    cam.shot("Check, then confirm")
    btn = find(:button, "Reveal orders")
    cam.tap(btn, "Reveal") { btn.click }
    expect(page).to have_text("was revealed")
    # The Reveal block sits above the results, so without the scroll this films the next turn's status list and still passes.
    cam.shot("Results go to every phone at once", scroll_to: find("[data-results]"), hold: 2.4)
  end

  it "11 helps a player" do
    cam = camera("11-help")
    game.take_seat!("france")
    host!
    tap_link(cam, "France Reissue seat", "Lost phone? Reissue the seat", hold: 1.4)
    expect(page).to have_css("h1", text: "Reissue France")
    cam.shot("The old phone loses the seat")
    btn = find(:button, "Reissue seat")
    cam.tap(btn, "Reissue") { btn.click }
    expect(page).to have_css("h1", text: "New seat code")
    cam.shot("Scan the new code on the player's phone", hold: 2.4)
    visit "/games/#{id}/host"
    open_section(cam, "step-in", "To order for someone, open Step into a seat")
    tap_link(cam, "Austria Step in nobody holds it", "Nobody holds Austria? Step in", hold: 1.4)
    expect(page).to have_css("h1", text: "Step into Austria")
    btn = find(:button, "Step into Austria")
    cam.tap(btn, "Enter its orders for the table") { btn.click }
    expect(page).to have_css("h1", text: "Austria's orders")
    cam.shot("You're ordering for Austria now", hold: 2.4)
  end

  it "12 fixes the board" do
    cam = camera("12-fix-board")
    fr = game.take_seat!("france")
    game.flag_board!(fr.first, 1, "My fleet is in Gascony, not Brest")
    host!
    expect(page).to have_css(".drift-flag")
    cam.shot("A player flagged the board", hold: 2.4)
    tap_link(cam, "Edit the board", "Open the position editor")
    expect(page).to have_css("h1", text: "Edit the board")
    tap_link(cam, "F Fleet in Brest (BRE)", "Tap the unit that's wrong")
    expect(page).to have_css("h1", text: "France's fleet in Brest")
    select_box = find_field("Move to")
    option = select_box.all("option").find { |o| o.text.include?("Gascony") }
    option.select_option
    cam.shot("Pick where it really is", scroll_to: select_box)
    btn = find(:button, "Move unit")
    cam.tap(btn, "Tap Move unit") { btn.click }
    expect(page).to have_text("Saved. France's fleet moved")
    cam.shot("Saved, and recorded in the history", hold: 2.2)
    visit "/games/#{id}/host"
    if page.has_css?(".drift-flag", wait: 1)
      d = find(:button, "Dismiss", match: :first)
      cam.tap(d, "Dismiss the flag once it's fixed") { d.click }
      sleep 1
      cam.shot("Done", hold: 2.0)
    end
  end

  it "13 undoes and ends" do
    cam = camera("13-undo-end")
    game.take_seat!("france")
    game.open_phase.reveal!
    host!
    open_section(cam, "change-game", "Undo and endings are kept here")
    tap_link(cam, "Reopen Spring 1901 · Movement", "Something wrong? Reopen the last phase", hold: 1.4)
    expect(page).to have_css("h1", text: "Reopen")
    cam.shot("Saved orders come back; players can change them", hold: 2.2)
    visit "/games/#{id}/host"
    # A new page load draws the section closed again; the film has shown the tap once.
    find("#change-game summary").click
    tap_link(cam, "Declare a draw after Spring 1901 · Movement", "When the table agrees, declare a draw", hold: 1.4)
    expect(page).to have_css("h1", text: "Declare a draw")
    btn = find(:button, "Declare a draw")
    cam.tap(btn, "Confirm the draw") { btn.click }
    expect(page).to have_text("The game ended in a draw.")
    cam.shot("Final standings on every phone", hold: 2.4)
    visit "/games/#{id}/history"
    cam.shot("The whole game stays in the history", hold: 2.4)
  end
end

require "rails_helper"
require_relative "../camera"

RSpec.describe "Guide: join a game", type: :system do
  it "films joining by QR" do
    started = Game.start!(host: host_account, power: "england", name: "Friday Night")
    game = started.game
    cam = camera("01-join")

    phone!
    sign_in_as_host(started)
    expect(page).to have_css(".qr-card svg")
    cam.shot("The host shows the game's QR code", scroll_to: find(".qr-card"))

    using_session(:france) do
      phone!
      visit "/join/#{game.join_code}"
      expect(page).to have_css("button.power-tile", count: 6)
      cam.shot("Scan it with your phone's camera")
      cam.tap(find("button.power-tile", text: "France"), "Tap the power you'll play") { click_button "France" }
      expect(page).to have_css("h1", text: "You hold France")
      expect(page).to have_css("#turn h2", text: "Your turn to order")
      cam.shot("That's your seat. It says what to do next", hold: 2.4)
    end
  end
end

require "rails_helper"
require_relative "../support/rules_helpers"

# Pull request media: the order screen's way back to the seat page, before and after submitting (web/README.md, "Pull request media").
RSpec.describe "Pull request media: the way back from the order screen", type: :system, media: true do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  it "captures the submit bar, and a player going back to their seat" do
    started = Game.start!(host: host_account, power: "england")
    token = started.game.take_seat!("russia").last
    id = started.game.public_id

    with_viewport(360, 640) do
      visit "/games/#{id}/seat-link?token=#{token}"
      visit "/games/#{id}/phases/1/orders"
      expect(page).to have_css(".submit-bar__actions a", text: "Back to your seat")
      media.screenshot("before-submit")
      media.frame("back-to-your-seat")

      click_link "Back to your seat"
      expect(page).to have_css("h1", text: "You hold Russia")
      media.frame("back-to-your-seat")

      click_link "Enter orders"
      click_button "Submit orders"
      expect(page).to have_css(".submit-bar__state", text: "Submitted")
      media.screenshot("after-submit")
    end

    media.finish("back-to-your-seat")
  end

  it "captures the narrowest width, and the submit bar in a native shell" do
    started = Game.start!(host: host_account, power: "england")
    token = started.game.take_seat!("russia").last
    id = started.game.public_id

    with_viewport(320, 640) do
      visit "/games/#{id}/seat-link?token=#{token}"
      visit "/games/#{id}/phases/1/orders"
      expect(page).to have_css(".submit-bar__actions a")
      media.screenshot("before-submit-320")
    end

    with_user_agent(NativeAgents::IOS) do
      with_viewport(360, 640) do
        visit "/games/#{id}/phases/1/orders"
        expect(page).to have_css(".submit-bar__actions a")
        expect(page).to have_no_css(".app-header")
        media.screenshot("native-shell")
      end
    end
  end
end

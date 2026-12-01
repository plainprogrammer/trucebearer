require "rails_helper"

# Issue #162: the example that proves the media helper end to end. It captures the create-and-join flow of spec 021 at phone width.
# Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media); a normal run and CI skip it. Copy its shape for a pull request
# that changes a screen: screenshots for the states worth a look, frames at each step of an interaction, one finish per clip.
RSpec.describe "Pull request media: creating and joining a game", type: :system, media: true do
  around do |example|
    original = ENV["TRUCEBEARER_PASSPHRASE"]
    ENV["TRUCEBEARER_PASSPHRASE"] = "open sesame"
    example.run
  ensure
    ENV["TRUCEBEARER_PASSPHRASE"] = original
  end

  it "captures the host's new-game page, then a host creating a game and a player joining it" do
    join_code = nil

    with_viewport(360, 640) do
      visit "/games/new"
      media.screenshot("new-game")
      media.frame("create-and-join")

      fill_in "Passphrase", with: "open sesame"
      click_button "England"
      expect(page).to have_css(".qr-card svg[role=img]")
      join_code = find(".join-code").text.delete(" ")
      media.screenshot("host-link")
      media.frame("create-and-join")
    end

    using_session(:player) do
      with_viewport(360, 640) do
        visit "/join"
        fill_in "Game code", with: join_code
        media.frame("create-and-join")

        click_button "Join"
        expect(page).to have_css("button.power-tile", count: 6)
        media.frame("create-and-join")

        click_button "France"
        expect(page).to have_css("h1", text: "You hold France")
        media.screenshot("seat")
        media.frame("create-and-join")
      end
    end

    media.finish("create-and-join")
  end
end

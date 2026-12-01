require "rails_helper"

# Spec 043 pull request media: phone-width screenshots of the empty home, the host page and the home with a game, and a short clip of
# a signed-in account creating its first game; then the claim page of a playtest game and the home after claiming it. Tagged
# media: true, so it runs only with MEDIA=1 (bin/pr-media). The same flows are proved on every run in host_accounts_screens_spec.rb.
RSpec.describe "Pull request media: hosting with an account", type: :system, media: true do
  around { |example| with_passphrase { example.run } }

  it "captures the empty home, then an account creating its first game and finding it on the home page" do
    sign_in_browser(make_account)

    with_viewport(360, 640) do
      visit "/"
      expect(page).to have_css(".empty-state")
      media.screenshot("empty-home")
      media.frame("create-first-game")

      click_link "Create a game"
      fill_in "Passphrase", with: Passphrases::PASSPHRASE
      media.frame("create-first-game")

      click_button "England"
      expect(page).to have_css("h1", text: "Your game")
      media.screenshot("host-page")
      media.frame("create-first-game")

      visit "/"
      expect(page).to have_css("a.game-card", text: "You host this game")
      media.screenshot("home-with-game")
      media.frame("create-first-game")
    end

    media.finish("create-first-game")
  end

  it "captures the claim page of a playtest game and the home page after claiming it" do
    legacy = legacy_game(power: "england")
    sign_in_browser(make_account)

    with_viewport(360, 640) do
      visit "/games/#{legacy.game.public_id}/host-link?token=#{legacy.host_token}"
      expect(page).to have_button("Claim this game")
      media.screenshot("claim-page")

      click_button "Claim this game"
      expect(page).to have_css("h1", text: "Your game")
      visit "/"
      expect(page).to have_css("a.game-card", text: "You host this game")
      media.screenshot("home-after-claim")
    end
  end
end

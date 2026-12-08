require "rails_helper"

# Pull request media for the return to Create a game: the signed-out host button, Sign in, and Create a game. Tagged media: true,
# so it runs only with MEDIA=1 (bin/pr-media --only spec/system/new_game_return_media_spec.rb <number>); a normal run and CI skip it.
RSpec.describe "Pull request media: returning to Create a game after signing in", type: :system, media: true do
  it "captures the signed-out host button, signing in by code, and landing on Create a game" do
    account = make_account(email: "ann@example.org")
    ActionMailer::Base.deliveries.clear

    with_viewport(360, 640) do
      visit "/"
      media.frame("new-game-return")
      click_link "Sign in to host a game"
      expect(page).to have_current_path("/sign-in")
      media.screenshot("sign-in-from-new-game")
      media.frame("new-game-return")

      fill_in "Email address", with: account.email
      with_mail_on do
        click_button "Email me a link"
        expect(page).to have_content("Check your email")
      end
      media.frame("new-game-return")

      fill_in "Code from the email", with: ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b\d{8}\b/]
      media.frame("new-game-return")
      click_button "Sign in"
      expect(page).to have_current_path("/games/new")
      expect(page).to have_css("h1", text: "Create a game")
      media.screenshot("new-game-after-sign-in")
      media.frame("new-game-return")
      media.finish("new-game-return")
    end
  end
end

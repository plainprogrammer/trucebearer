require "rails_helper"

# Pull request media for the return to Account: Account while signed out, Sign in, and Account again. Tagged media: true, so it runs only
# with MEDIA=1 (bin/pr-media --only spec/system/account_return_media_spec.rb <number>); a normal run and CI skip it.
RSpec.describe "Pull request media: returning to Account after signing in", type: :system, media: true do
  it "captures a signed-out visit to Account, signing in by code, and landing on Account" do
    account = make_account(email: "ann@example.org")
    ActionMailer::Base.deliveries.clear

    with_viewport(360, 640) do
      visit "/account"
      expect(page).to have_current_path("/sign-in")
      media.screenshot("sign-in-from-account")
      media.frame("account-return")

      fill_in "Email address", with: account.email
      with_mail_on do
        click_button "Email me a link"
        expect(page).to have_content("Check your email")
      end
      media.frame("account-return")

      fill_in "Code from the email", with: ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b\d{8}\b/]
      media.frame("account-return")
      click_button "Sign in"
      expect(page).to have_current_path("/account")
      expect(page).to have_content("Your account")
      media.screenshot("account-after-sign-in")
      media.frame("account-return")
      media.finish("account-return")
    end
  end
end

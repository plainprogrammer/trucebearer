require "rails_helper"

# The whole walk of a signed-out visit to Account: sign in, and land on Account (docs/behavior/access.md, "Accounts and signing in").
RSpec.describe "Signing in from a signed-out visit to Account", type: :system do
  it "lands on Account after the emailed link, and the next sign-in lands on the home page" do
    account = make_account
    ActionMailer::Base.deliveries.clear
    visit "/account"
    expect(page).to have_current_path("/sign-in")

    fill_in "Email address", with: account.email
    with_mail_on do
      click_button "Email me a link"
      expect(page).to have_content("Check your email")
    end
    visit ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/sign-in/link\?\S+}]
    click_button "Sign in"

    expect(page).to have_current_path("/account")
    expect(page).to have_content("Your account")

    click_button "Sign out"
    visit "/sign-in"
    fill_in "Email address", with: account.email
    with_mail_on do
      click_button "Email me a link"
      expect(page).to have_content("Check your email")
    end
    visit ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/sign-in/link\?\S+}]
    click_button "Sign in"
    expect(page).to have_current_path("/")
  end
end

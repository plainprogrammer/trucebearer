require "rails_helper"

# The whole walk from "Sign in to host a game": sign in, and land on Create a game (docs/behavior/access.md, "Accounts and signing in").
RSpec.describe "Signing in from the home page's host button", type: :system do
  it "lands on Create a game after the emailed link, and the next sign-in lands on the home page" do
    account = make_account
    ActionMailer::Base.deliveries.clear
    visit "/"
    click_link "Sign in to host a game"
    expect(page).to have_current_path("/sign-in")

    fill_in "Email address", with: account.email
    with_mail_on do
      click_button "Email me a link"
      expect(page).to have_content("Check your email")
    end
    visit ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/sign-in/link\?\S+}]
    click_button "Sign in"

    expect(page).to have_current_path("/games/new")
    expect(page).to have_css("h1", text: "Create a game")

    visit "/account"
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

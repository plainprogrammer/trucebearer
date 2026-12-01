require "rails_helper"

# Issue #162 media for the sign-in pull request (#161): the flows of spec 042 at phone width. Tagged media: true, so it runs only
# with MEDIA=1 (bin/pr-media --only spec/system/sign_in_media_spec.rb 161); a normal run and CI skip it. Served on localhost, as the
# passkey specs are, so the browser accepts the relying-party id. Mail is on only around the click that asks for a link: mail on
# sets TRUCEBEARER_HOST, which would change the passkey origin.
RSpec.describe "Pull request media: signing in", type: :system, media: true, localhost: true do
  def ask_for_link(address)
    ActionMailer::Base.deliveries.clear
    fill_in "Email address", with: address
    with_mail_on do
      click_button "Email me a link"
      expect(page).to have_content("Check your email")
    end
    ActionMailer::Base.deliveries.last.text_part.body.to_s
  end

  it "captures sign-up by email and the passkey offer and registration" do
    with_virtual_authenticator do
      with_viewport(360, 640) do
        visit "/sign-in"
        media.screenshot("sign-in")
        media.frame("sign-up")

        mail = ask_for_link("ann@example.org")
        media.screenshot("check-your-email")
        media.frame("sign-up")

        fill_in "Code from the email", with: mail[/\b\d{8}\b/]
        media.frame("sign-up")
        click_button "Sign in"
        expect(page).to have_content("Add a passkey")
        media.screenshot("passkey-offer")
        media.frame("sign-up")
        media.finish("sign-up")

        click_button "Add a passkey on this device"
        expect(page).to have_current_path("/account")
        expect(page).to have_content("Added")
      end
    end
  end

  # Taller than a phone's first screen, so the whole page is in the picture.
  it "captures the account page, and signing out of other devices" do
    with_virtual_authenticator do
      sign_in_by_email_link("cy@example.org")
      with_viewport(360, 900) do
        visit "/account/passkeys/new"
        click_button "Add a passkey on this device"
        expect(page).to have_content("Added")
        media.screenshot("account")

        click_button "Sign out of other devices"
        expect(page).to have_content("Your account")
        media.screenshot("account-signed-out-elsewhere")
      end
    end
  end

  it "captures signing in with a passkey and with the emailed link" do
    with_virtual_authenticator do
      with_viewport(360, 640) do
        visit "/sign-in"
        mail = ask_for_link("bea@example.org")
        visit mail[%r{/sign-in/link\?\S+}]
        media.screenshot("link-confirm")
        click_button "Sign in"
        expect(page).to have_link("Account")
        visit "/account/passkeys/new"
        click_button "Add a passkey on this device"
        expect(page).to have_current_path("/account")
        click_button "Sign out"
        expect(page).to have_link("Sign in")

        visit "/sign-in"
        media.frame("passkey-sign-in")
        click_button "Sign in with a passkey"
        expect(page).to have_link("Account")
        expect(page).to have_no_link("Sign in")
        media.frame("passkey-sign-in")
        media.screenshot("signed-in-with-passkey")
        media.finish("passkey-sign-in")
      end
    end
  end
end

# Drives the real sign-in pages in a system spec, so a spec reaches /account without a cookie trick (spec 042 plan, Phase 7).
module SignInUi
  # Signs in by the emailed link. Mail is on only around the request for the link: mail on sets TRUCEBEARER_HOST, which would change
  # the passkey origin, and the passkey steps that follow must run with the origin of the page (localhost).
  def sign_in_by_email_link(address)
    ActionMailer::Base.deliveries.clear
    visit "/sign-in"
    fill_in "Email address", with: address
    with_mail_on do
      click_button "Email me a link"
      expect(page).to have_content("Check your email")
    end
    path = ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/sign-in/link\?\S+}]
    visit path # the path, not the https://play.example.org URL the mail carries
    click_button "Sign in as #{address}"
    expect(page).to have_link("Account")
  end
end

RSpec.configure { |config| config.include SignInUi, type: :system }

require "rails_helper"

# The typed-code form, the link confirmation and "Sign out" are Turbo forms, so the page each redirects to is a visit a native shell can
# route, and the page's script ends the document's cable socket so that the next one is made with the new cookie
# (docs/behavior/live-updates.md, "The host-flag stream"). The test cable adapter delivers inside this process, so these specs exercise
# Turbo and the page, not Solid Cable's own delivery.
RSpec.describe "Signing in and out without leaving the document", type: :system do
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }

  # From any page with the header: asks for a link by Turbo visits and a Turbo form, and ends on "Check your email".
  def ask_for_link(address)
    ActionMailer::Base.deliveries.clear
    click_link "Sign in"
    fill_in "Email address", with: address
    with_mail_on do
      click_button "Email me a link"
      expect(page).to have_content("Check your email")
    end
  end

  def mailed_code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]

  def mailed_link_path = ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/sign-in/link\?\S+}]

  def type_code(code = mailed_code)
    fill_in "Code from the email", with: code
    click_button "Sign in"
  end

  describe "the next page is a visit" do
    it "arrives at the start page after the typed code of an existing account, in the same document" do
      host_account
      with_viewport(360) do
        visit "/"
        mark_document
        ask_for_link("host@example.org")
        type_code

        expect(page).to have_link("Account")
        expect(page).to have_current_path("/")
        expect(same_document?).to be(true)
      end
    end

    it "arrives at the add-a-passkey page after the typed code of a new address, in the same document" do
      with_viewport(360) do
        visit "/"
        mark_document
        ask_for_link("new@example.org")
        type_code

        expect(page).to have_current_path("/account/passkeys/new")
        expect(Account.find_by(email: "new@example.org").sessions.count).to eq(1)
        expect(same_document?).to be(true)
      end
    end

    it "arrives at the start page after the link's confirmation, in the same document" do
      host_account
      with_viewport(360) do
        visit "/"
        mark_document
        ask_for_link("host@example.org")
        turbo_visit(mailed_link_path)
        expect(page).to have_css("h1", text: "Sign in as host@example.org")
        click_button "Sign in"

        expect(page).to have_link("Account")
        expect(page).to have_current_path("/")
        expect(same_document?).to be(true)
      end
    end

    it "arrives at the start page after 'Sign out', in the same document" do
      with_viewport(360) do
        sign_in_browser(host_account)
        visit "/"
        mark_document
        click_link "Account"
        click_button "Sign out"

        expect(page).to have_link("Sign in")
        expect(page).to have_current_path("/")
        expect(Session.count).to eq(0)
        expect(same_document?).to be(true)
      end
    end
  end
end

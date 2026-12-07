require "rails_helper"

# Listing and removing passkeys: the lost-phone path.
RSpec.describe "Removing a passkey", type: :request do
  include ActiveSupport::Testing::TimeHelpers
  include_context "with the default table zone"

  let(:account) { make_account }
  let(:browser) { sign_in_session(account).first }
  let!(:passkey) { register_passkey(browser) }

  def confirm_page = Nokogiri::HTML5(browser.response.body)

  it "shows a confirmation page that says other sessions end, and removes nothing on a GET" do
    browser.get "/account/passkeys/#{passkey.id}/remove"

    expect(browser.response).to have_http_status(:ok)
    expect(confirm_page.at_css(".confirm form[action='/account/passkeys/#{passkey.id}']")).to be_present
    expect(browser.response.body).to include("signed out")
    expect(Passkey.exists?(passkey.id)).to be(true)
  end

  it "names a named passkey and the day it was added in the confirmation" do
    travel_to(Time.utc(2026, 11, 30, 12)) { passkey.update!(created_at: Time.current, label: "Work laptop") }
    browser.get "/account/passkeys/#{passkey.id}/remove"

    expect(confirm_page.at_css(".confirm__body p").text.squish).to start_with("Work laptop. Added 30 Nov 2026. After this the passkey no longer signs anyone in.")
  end

  it "reads as before for an unnamed passkey: its label, then the consequences, with no second 'Added'" do
    travel_to(Time.utc(2026, 11, 30, 12)) { passkey.update!(created_at: Time.current, label: nil) }
    browser.get "/account/passkeys/#{passkey.id}/remove"

    expect(confirm_page.at_css(".confirm__body p").text.squish).to start_with("Added 30 Nov 2026. After this the passkey no longer signs anyone in.")
  end

  it "removes the passkey, ends every other session of the account and keeps the current one" do
    _lost_phone, lost_row, = sign_in_session(account)
    _other_account, other_row, = sign_in_session(make_account(email: "bob@example.org"))

    browser.delete "/account/passkeys/#{passkey.id}"

    expect(redirect_path(browser)).to eq("/account")
    expect(Passkey.exists?(passkey.id)).to be(false)
    expect(Session.exists?(lost_row.id)).to be(false)
    expect(Session.exists?(other_row.id)).to be(true)
    browser.get "/account"
    expect(browser.response).to have_http_status(:ok)
  end

  it "allows removing the last passkey, and the account still signs in by email" do
    browser.delete "/account/passkeys/#{passkey.id}"

    expect(account.passkeys.count).to eq(0)
    with_mail_on do
      open_session.post "/sign-in/email", params: { email: account.email }
    end
    expect(ActionMailer::Base.deliveries.last.to).to eq([ account.email ])
  end

  it "is a 404, removing nothing, for another account's passkey and for one that does not exist" do
    bob = sign_in_session(make_account(email: "bob@example.org")).first

    [ passkey.id, 0, 99_999 ].each do |id|
      bob.get "/account/passkeys/#{id}/remove"
      expect(bob.response).to have_http_status(:not_found)
      bob.delete "/account/passkeys/#{id}"
      expect(bob.response).to have_http_status(:not_found)
    end
    expect(Passkey.exists?(passkey.id)).to be(true)
  end

  it "sends a signed-out browser to sign in" do
    signed_out = open_session
    signed_out.get "/account/passkeys/#{passkey.id}/remove"
    expect(redirect_path(signed_out)).to eq("/sign-in")
    signed_out.delete "/account/passkeys/#{passkey.id}"
    expect(redirect_path(signed_out)).to eq("/sign-in")
    expect(Passkey.exists?(passkey.id)).to be(true)
  end

  it "lists each passkey with when it was added and last used" do
    passkey.update!(last_used_at: Time.utc(2026, 12, 1, 9, 30))
    browser.get "/account"

    expect(browser.response.body).to include("Added").and include("Last used 1 Dec 2026")
    expect(confirm_page.at_css("a[href='/account/passkeys/#{passkey.id}/remove']")).to be_present
  end
end

require "rails_helper"

# Naming and renaming a passkey: the owner's own word for it (docs/behavior/access.md, "Accounts and signing in").
RSpec.describe "Renaming a passkey", type: :request do
  include ActiveSupport::Testing::TimeHelpers
  include_context "with the default table zone"

  let(:account) { make_account }
  let(:browser) { sign_in_session(account).first }
  let!(:passkey) { register_passkey(browser) }

  def page(session = browser) = Nokogiri::HTML5(session.response.body)
  def name_field(session = browser) = page(session).at_css("input[name=name]")
  def default_label = Passkey.default_label(passkey.created_at)
  def rename(name, session = browser, id: passkey.id) = session.patch("/account/passkeys/#{id}", params: { name: name })

  describe "the page" do
    it "shows the form with the current label, a limit, a hint and a way back" do
      browser.get "/account/passkeys/#{passkey.id}/rename"

      expect(browser.response).to have_http_status(:ok)
      field = name_field
      expect(field["value"]).to eq(passkey.label)
      expect(field["maxlength"]).to eq("40")
      expect(page.at_css("label[for='#{field['id']}']").text).to include("Name")
      expect(page.at_css("##{field['aria-describedby']}").text).to include("40 characters")
      form = field.ancestors("form").first
      expect(form["action"]).to eq("/account/passkeys/#{passkey.id}")
      expect(form.at_css("input[name=_method]")["value"]).to eq("patch")
      expect(page.css("a").find { |link| link.text == "Back" }["href"]).to eq("/account")
    end

    it "is not cached: no-store, and Turbo's cache is off for it" do
      browser.get "/account/passkeys/#{passkey.id}/rename"

      expect(browser.response.headers["Cache-Control"]).to include("no-store")
      expect(page.at_css("meta[name=turbo-cache-control]")["content"]).to eq("no-cache")
    end
  end

  describe "the save" do
    it "sets the name, goes back to the account page with 303, and the list shows it" do
      rename("Work laptop")

      expect(browser.response).to have_http_status(:see_other)
      expect(redirect_path(browser)).to eq("/account")
      expect(passkey.reload.label).to eq("Work laptop")
      browser.get "/account"
      expect(page.at_css("main").text).to include("Work laptop")
    end

    it "cleans the name as a game's name is cleaned" do
      rename("  Work\tlaptop  ")

      expect(passkey.reload.label).to eq("Work laptop")
    end

    it "restores the default for an empty field, blank and invisible-only values, an array, a hash and no name at all" do
      [ "", "   ", "​", "‍‍", [ "x" ], { "a" => "b" }, :absent ].each do |blank|
        passkey.update!(label: "iPhone")
        blank == :absent ? browser.patch("/account/passkeys/#{passkey.id}") : rename(blank)

        expect(browser.response).to have_http_status(:see_other), blank.inspect
        expect(passkey.reload.label).to eq(default_label), blank.inspect
      end
    end

    it "accepts exactly 40 characters, counted after cleaning" do
      rename("  #{'é' * 40}  ")

      expect(passkey.reload.label).to eq("é" * 40)
    end

    it "refuses 41 characters with 422, one message, the value cut to 40, the form still saving this passkey, and stores nothing" do
      passkey.update!(label: "iPhone")
      rename("x" * 41)

      expect(browser.response).to have_http_status(:unprocessable_content)
      expect(page.css("[role=alert]").map(&:text)).to eq([ "Keep the name to 40 characters or fewer." ])
      expect(name_field["value"]).to eq("x" * 40)
      expect(name_field.ancestors("form").first["action"]).to eq("/account/passkeys/#{passkey.id}")
      expect(passkey.reload.label).to eq("iPhone")
    end

    it "allows two passkeys of one account to share a name" do
      other = account.passkeys.create!(external_id: "other", public_key: "key", label: "iPhone")
      rename("iPhone")

      expect(passkey.reload.label).to eq("iPhone")
      expect(other.reload.label).to eq("iPhone")
    end

    it "changes only the label: no credential, count, use, sibling or session changes" do
      sibling = account.passkeys.create!(external_id: "sibling", public_key: "key", label: "Keys")
      _other_session, other_row, = sign_in_session(account)
      passkey.update!(sign_count: 7, last_used_at: Time.utc(2026, 12, 1))
      before = passkey.reload.attributes.except("label", "updated_at")
      session_ids = Session.order(:id).pluck(:id)

      browser.patch "/account/passkeys/#{passkey.id}", params: { name: "Work laptop", account_id: 0, external_id: "x", sign_count: 99, label: "Other" }

      expect(passkey.reload.attributes.except("label", "updated_at")).to eq(before)
      expect(passkey.label).to eq("Work laptop")
      expect(sibling.reload.label).to eq("Keys")
      expect(Session.exists?(other_row.id)).to be(true)
      expect(Session.order(:id).pluck(:id)).to eq(session_ids)
    end
  end

  describe "the list row" do
    def row_text(session = browser)
      session.get "/account"
      page(session).at_css("section[aria-labelledby=passkeys-heading] .stack p").text.squish
    end

    it "shows a named passkey's name, the day it was added and its last use" do
      travel_to(Time.utc(2026, 11, 30, 12)) { passkey.update!(created_at: Time.current, label: "Work laptop", last_used_at: Time.utc(2026, 12, 2, 12)) }

      expect(row_text).to eq("Work laptop. Added 30 Nov 2026. Last used 2 Dec 2026.")
    end

    it "says 'Not used yet' for a named passkey that was never used" do
      travel_to(Time.utc(2026, 11, 30, 12)) { passkey.update!(created_at: Time.current, label: "Work laptop", last_used_at: nil) }

      expect(row_text).to eq("Work laptop. Added 30 Nov 2026. Not used yet.")
    end

    it "shows an unnamed passkey as before, with no second 'Added'" do
      travel_to(Time.utc(2026, 11, 30, 12)) { passkey.update!(created_at: Time.current, label: nil, last_used_at: nil) }

      expect(row_text).to eq("Added 30 Nov 2026. Not used yet.")
    end

    it "has a Rename and a Remove link, each named for the passkey" do
      passkey.update!(label: "Work laptop")
      browser.get "/account"
      links = page.css("section[aria-labelledby=passkeys-heading] a").to_h { |link| [ link["aria-label"], link["href"] ] }

      expect(links["Rename the passkey: Work laptop"]).to eq("/account/passkeys/#{passkey.id}/rename")
      expect(links["Remove the passkey: Work laptop"]).to eq("/account/passkeys/#{passkey.id}/remove")
    end
  end

  describe "text, not markup" do
    it "draws markup as the characters typed on the account page, the rename page and the removal confirmation" do
      rename("<script>alert(1)</script>")

      [ "/account", "/account/passkeys/#{passkey.id}/rename", "/account/passkeys/#{passkey.id}/remove" ].each do |path|
        browser.get path
        expect(page.css("main script")).to be_empty, path
        expect(browser.response.body).to include("&lt;script&gt;"), path
      end
      browser.get "/account/passkeys/#{passkey.id}/rename"
      expect(name_field["value"]).to eq("<script>alert(1)</script>")
    end
  end

  describe "where the name shows" do
    it "is in no title, heading or header, and no app log line, of the pages around it" do
      passkey.update!(label: "Work laptop")
      lines = []
      allow(Rails.logger).to receive(:info) { |*args, &block| lines << (args.first || block&.call).to_s }
      allow(Rails.logger).to receive(:warn) { |*args, &block| lines << (args.first || block&.call).to_s }

      [ "/account/passkeys/#{passkey.id}/rename", "/account", "/", "/account/passkeys/#{passkey.id}/remove" ].each do |path|
        browser.get path
        expect(page.at_css("title").text).not_to include("Work laptop"), path
        expect(page.css("h1, h2").map(&:text).join).not_to include("Work laptop"), path
        expect(page.css("header").map(&:text).join).not_to include("Work laptop"), path
      end
      expect(lines.grep(/Work laptop/)).to be_empty
    end
  end

  describe "only the owner" do
    let(:bob) { sign_in_session(make_account(email: "bob@example.org")).first }

    it "is a 404, changing nothing, for another account's passkey, id 0 and an unknown id" do
      passkey.update!(label: "Mine")
      [ passkey.id, 0, 99_999 ].each do |id|
        bob.get "/account/passkeys/#{id}/rename"
        expect(bob.response).to have_http_status(:not_found)
        rename("Taken", bob, id: id)
        expect(bob.response).to have_http_status(:not_found)
      end
      expect(passkey.reload.label).to eq("Mine")
    end

    it "is a 404 for a passkey removed in another tab of the same session, changing nothing" do
      id = passkey.id
      browser.delete "/account/passkeys/#{id}"

      browser.get "/account/passkeys/#{id}/rename"
      expect(browser.response).to have_http_status(:not_found)
      rename("Late", browser, id: id)
      expect(browser.response).to have_http_status(:not_found)
      expect(Passkey.exists?(id)).to be(false)
    end

    it "sends a signed-out browser to sign in and changes nothing" do
      passkey.update!(label: "Mine")
      signed_out = open_session
      signed_out.get "/account/passkeys/#{passkey.id}/rename"
      expect(redirect_path(signed_out)).to eq("/sign-in")
      rename("Taken", signed_out)
      expect(redirect_path(signed_out)).to eq("/sign-in")
      expect(passkey.reload.label).to eq("Mine")
    end
  end
end

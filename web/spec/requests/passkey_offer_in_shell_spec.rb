require "rails_helper"

# Who is offered passkeys, and what a shell not offered them sees instead (docs/behavior/native-shells.md, "Passkeys in a shell").
RSpec.describe "The passkey offer in a native shell", type: :request do
  let(:app_id) { "ABCDE12345.app.trucebearer.ios" }
  let(:sentence) { "Passkeys work in your browser on this server, not in this app." }
  let(:account) { make_account }

  def native(agent) = { "User-Agent" => agent }
  def page(session = self) = Nokogiri::HTML5(session.response.body)
  def sentences(doc) = doc.at_css("main").text.scan(sentence).size
  def passkeys_section(doc) = doc.at_css("section[aria-labelledby=passkeys-heading]")
  # The sentence belongs to the Passkeys section of the account page and nowhere else in main.
  def expect_sentence_only_in_passkeys_section(doc)
    expect(passkeys_section(doc).text.scan(sentence).size).to eq(1)
    expect(sentences(doc)).to eq(1)
  end
  # A passkey control: the passkey controller's element, or the address of a passkey ceremony.
  def control?(doc) = doc.css("[data-controller~=passkey], [data-passkey-target]").any? || doc.to_html.match?(%r{/sign-in/passkey|/account/passkeys(?:/options)?"})
  # The sign-in page as a signed-out client sees it, and the add and account pages as the signed-in account sees them.
  def pages_for(agent, member = sign_in_session(account).first)
    get "/sign-in", headers: native(agent)
    sign_in = page
    member.get "/account/passkeys/new", headers: native(agent)
    add = page(member)
    member.get "/account", headers: native(agent)
    { sign_in: sign_in, add: add, account: page(member) }
  end
  def named(&block) = with_env({ "TRUCEBEARER_IOS_APP_ID" => app_id }, &block)
  def unnamed(&block) = with_env({}, &block)

  context "an iOS shell on an instance that names an app" do
    it "is offered passkeys on all three pages and sees no sentence" do
      named do
        pages = pages_for(NativeAgents::IOS)

        expect(control?(pages[:sign_in])).to be(true)
        expect(pages[:add].text).to include("Add a passkey on this device")
        expect(pages[:add].css("[data-controller~=passkey]")).not_to be_empty
        expect(pages[:account].css("a[href='/account/passkeys/new']").map(&:text)).to include("Add a passkey")
        pages.each_value { |doc| expect(sentences(doc)).to eq(0) }
      end
    end
  end

  context "an iOS shell on an instance that names no app" do
    it "sees the sentence once, in place of the control, on the sign-in page, before the email form" do
      unnamed do
        get "/sign-in", headers: native(NativeAgents::IOS)

        expect(control?(page)).to be(false)
        expect(sentences(page)).to eq(1)
        intro = response.body.index("we email you a link.")
        expect(intro).to be < response.body.index(sentence)
        expect(response.body.index(sentence)).to be < response.body.index('action="/sign-in/email"')
        expect(page.at_css("form[action='/sign-in/email']")).to be_present
      end
    end

    it "keeps the sentence after the intro and before the error and the form when the sign-in page is shown again with an error" do
      unnamed do
        post "/sign-in/email", params: { email: "not an address" }, headers: native(NativeAgents::IOS)

        expect(response).to have_http_status(:unprocessable_content)
        expect(sentences(page)).to eq(1)
        body = response.body
        alert = body.index('role="alert"')
        expect(alert).to be_present
        expect(body.index("we email you a link.")).to be < body.index(sentence)
        expect(body.index(sentence)).to be < alert
        expect(body.index(sentence)).to be < body.index('action="/sign-in/email"')
      end
    end

    it "sees the sentence and Not now on the add page, and no control and no claim that a passkey can be made" do
      unnamed do
        doc = pages_for(NativeAgents::IOS)[:add]

        expect(control?(doc)).to be(false)
        expect(sentences(doc)).to eq(1)
        expect(doc.at_css("h1").text).to eq("Add a passkey")
        expect(doc.text).not_to include("This browser can't make a passkey")
        expect(doc.text).not_to include("stays on this device")
        expect(doc.at_css("main a[href='/']").text).to eq("Not now")
      end
    end

    it "lists the account's passkeys with Remove, drops the Add link and shows the sentence once" do
      unnamed do
        member, = sign_in_session(account)
        register_passkey(member)
        _options, again = passkey_attestation(member, client: fake_client) # a second authenticator, as passkey_registration_spec does
        post_passkey(member, again)
        expect(account.passkeys.count).to eq(2)
        doc = pages_for(NativeAgents::IOS, member)[:account]

        expect(doc.css("a[href^='/account/passkeys/'][href$='/remove']").size).to eq(2)
        expect(doc.css("a[href='/account/passkeys/new']")).to be_empty
        expect_sentence_only_in_passkeys_section(doc)
      end
    end

    it "lists, renames and removes an existing passkey, as a plain form, with no passkey control" do
      unnamed do
        member, = sign_in_session(account)
        passkey = register_passkey(member)
        [ NativeAgents::IOS, NativeAgents::ANDROID ].each do |agent|
          member.get "/account", headers: native(agent)
          doc = page(member)
          expect(doc.css("a[href='/account/passkeys/#{passkey.id}/rename']").map(&:text)).to eq([ "Rename" ])
          expect(doc.css("a[href='/account/passkeys/#{passkey.id}/remove']").map(&:text)).to eq([ "Remove" ])
          expect(doc.css("a[href='/account/passkeys/new']")).to be_empty
          expect_sentence_only_in_passkeys_section(doc)

          member.get "/account/passkeys/#{passkey.id}/rename", headers: native(agent)
          expect(member.response).to have_http_status(:ok)
          expect(control?(page(member))).to be(false)
        end

        member.patch "/account/passkeys/#{passkey.id}", params: { name: "Work laptop" }, headers: native(NativeAgents::IOS)
        expect(redirect_path(member)).to eq("/account")
        expect(passkey.reload.label).to eq("Work laptop")
      end
    end

    it "keeps the no-passkey line and shows the sentence once when the account has none" do
      unnamed do
        doc = pages_for(NativeAgents::IOS)[:account]

        expect(doc.text).to include("No passkey yet. You can always sign in with an emailed link.")
        expect(doc.css("a[href='/account/passkeys/new']")).to be_empty
        expect_sentence_only_in_passkeys_section(doc)
      end
    end

    it "signs in with the emailed code as a browser does, and lands a new account on the home page" do
      unnamed do
        ActionMailer::Base.deliveries.clear
        with_mail_on do
          post "/sign-in/email", params: { email: "new@example.org" }, headers: native(NativeAgents::IOS)
          code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]
          post "/sign-in/code", params: { sign_in_code: code }, headers: native(NativeAgents::IOS)
        end

        expect(response).to redirect_to("/")
        get "/account", headers: native(NativeAgents::IOS)
        expect(response).to have_http_status(:ok)
      end
    end
  end

  it "lands a new account on the add-a-passkey page in an iOS shell when the instance names an app, as it does for a browser" do
    # with_env unsets every setting it is not given, so mail and the app setting go in one call.
    settings = { "TRUCEBEARER_IOS_APP_ID" => app_id, "TRUCEBEARER_SMTP_ADDRESS" => "smtp.example.org",
                 "TRUCEBEARER_MAIL_FROM" => "play@example.org", "TRUCEBEARER_HOST" => "play.example.org" }
    with_env(settings) do
      [ NativeAgents::IOS, NativeAgents::CHROME ].each_with_index do |agent, index|
        phone = open_session
        ActionMailer::Base.deliveries.clear
        phone.post "/sign-in/email", params: { email: "new#{index}@example.org" }, headers: native(agent)
        code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]
        phone.post "/sign-in/code", params: { sign_in_code: code }, headers: native(agent)

        expect(phone.response.location).to end_with("/account/passkeys/new"), agent
      end
    end
  end

  it "still sends a new account in a shell that is not offered passkeys to a stored return path first" do
    claim_path = "/games/abcdefghijkl/host-link?token=#{'a' * 32}"
    unnamed do
      phone = open_session.tap { |session| session.cookies["sign_in_return"] = encrypted_cookie_value("sign_in_return", claim_path) }
      _row, token, _code = SignInLink.issue!("return@example.org")
      phone.get "/sign-in/link", params: { token: token }, headers: native(NativeAgents::IOS)
      phone.post "/sign-in/link", params: { token: token }, headers: native(NativeAgents::IOS)

      expect(phone.response.location).to end_with(claim_path)
    end
  end

  context "a shell that is not an iOS shell" do
    [ [ "Android", NativeAgents::ANDROID ], [ "a Turbo Native iOS-only agent", NativeAgents::LEGACY ],
      [ "a marker with no platform", "Mozilla/5.0 Hotwire Native" ] ].each do |name, agent|
      it "sees the sentence on all three pages for #{name}, whatever the setting" do
        [ method(:named), method(:unnamed) ].each do |setting|
          setting.call do
            pages = pages_for(agent)

            pages.each_value do |doc|
              expect(control?(doc)).to be(false)
              expect(sentences(doc)).to eq(1)
            end
            expect(pages[:account].css("a[href='/account/passkeys/new']")).to be_empty
          end
        end
      end
    end
  end

  def normalize(doc)
    doc.css("input[name=authenticity_token], meta[name=csrf-token], meta[name=csp-nonce]").each(&:remove)
    doc.to_html.gsub(/\s+/, " ")
  end

  context "a browser" do
    let(:safari) { "Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.2 Mobile/15E148 Safari/604.1" }

    it "sees the same three pages with the setting set and unset, apart from per-request values, and never the sentence" do
      [ NativeAgents::CHROME, safari, nil ].each do |agent|
        member, = sign_in_session(account)
        set = named { pages_for(agent, member) }
        unset = unnamed { pages_for(agent, member) }

        set.each do |key, doc|
          expect(normalize(doc)).to eq(normalize(unset[key])), "#{agent.inspect} #{key}"
          expect(sentences(doc)).to eq(0)
          expect(sentences(unset[key])).to eq(0)
        end
      end
    end
  end

  it "leaves the passkey endpoints as they are for a shell on an instance that names no app" do
    unnamed do
      member, = sign_in_session(account)
      [ NativeAgents::IOS, NativeAgents::CHROME ].each do |agent|
        post "/sign-in/passkey/options", as: :json, headers: native(agent)
        expect(response).to have_http_status(:ok), agent
        expect(response.parsed_body["rpId"]).to eq("www.example.com"), agent

        member.post "/account/passkeys/options", as: :json, headers: native(agent)
        expect(member.response).to have_http_status(:ok), agent
        expect(member.response.parsed_body["challenge"]).to be_present, agent
      end
    end
  end

  # The offer is a page matter only: the ceremonies themselves must work for a shell that is not offered them, as for a browser.
  it "lets a shell on an instance that names no app sign in and register with a passkey, as a browser does" do
    unnamed do
      member, = sign_in_session(account)
      register_passkey(member)
      outcomes = [ NativeAgents::IOS, NativeAgents::CHROME ].map do |agent|
        phone = open_session
        _options, assertion = sign_in_assertion(phone)
        phone.post "/sign-in/passkey", params: { credential: assertion }, as: :json, headers: native(agent)
        signed_in = [ phone.response.status, phone.response.parsed_body ]

        _options, attestation = passkey_attestation(member)
        member.post "/account/passkeys", params: { credential: attestation }, as: :json, headers: native(agent)
        [ signed_in, [ member.response.status, member.response.parsed_body.keys ] ]
      end

      expect(outcomes.first).to eq(outcomes.last)
      expect(outcomes.first.first).to eq([ 200, { "redirect" => "/" } ])
      expect(outcomes.first.last.first).to be_between(200, 299)
      expect(account.passkeys.count).to eq(3)
    end
  end
end

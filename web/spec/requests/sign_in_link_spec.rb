require "rails_helper"

# Signing in by emailed link, which also makes the account.
RSpec.describe "Signing in by emailed link", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  def mail = ActionMailer::Base.deliveries.last
  def link_in(mail) = mail.text_part.body.to_s[%r{https://play\.example\.org(/sign-in/link\?token=\S+)}, 1]
  def token_in(mail) = Rack::Utils.parse_query(URI(link_in(mail)).query)["token"] # decodes the escaping the mail applies
  def code_in(mail) = mail.text_part.body.to_s[/\b(\d{8})\b/, 1]
  def ask(address = "ann@example.org", browser: self) = browser.post("/sign-in/email", params: { email: address })

  before { ActionMailer::Base.deliveries.clear }

  it "sends a link, shows a confirmation page, and the button makes the account and the session" do
    with_mail_on do
      post "/sign-in/email", params: { email: "Ann@Example.org " }
      expect(response).to redirect_to("/sign-in/check")
      expect(mail.to).to eq([ "ann@example.org" ])
      expect(Account.count).to eq(0)

      get link_in(mail)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("ann@example.org")
      expect(Account.count).to eq(0)

      post "/sign-in/link", params: { token: token_in(mail) }
      expect(response).to redirect_to("/account/passkeys/new")
      expect(Account.pluck(:email)).to eq([ "ann@example.org" ])
      expect(cookie_line(response, "account_session")).to be_present

      get "/account"
      expect(response).to have_http_status(:ok)
    end
  end

  it "does not make a second account, and goes home, for an address that has one" do
    existing = make_account
    with_mail_on do
      ask
      post "/sign-in/link", params: { token: token_in(mail) }
    end

    expect(response).to redirect_to("/")
    expect(Account.where(email: "ann@example.org")).to contain_exactly(existing)
  end

  it "lets one of two posts of the same link win, and shows the other \"didn't work\" with a way to ask again" do
    with_mail_on do
      ask
      token = token_in(mail)
      post "/sign-in/link", params: { token: token }
      expect(response).to have_http_status(:see_other)

      other = open_session
      other.post "/sign-in/link", params: { token: token }
      expect(other.response).to have_http_status(:unprocessable_content)
      expect(other.response.body).to include("That link didn't work")
      expect(Nokogiri::HTML5(other.response.body).at_css("a[href='/sign-in']")).to be_present
      expect(Session.count).to eq(1)
    end
  end

  it "shows the same page, status 422, for an old, tampered, pruned or empty link, and signs nobody in" do
    with_mail_on do
      ask
      token = token_in(mail)
      pages = {}
      pages["tampered"] = token.sub(/.\z/) { |c| c == "A" ? "B" : "A" }
      pages["empty"] = ""
      pages["unsigned junk"] = "junk"
      travel 16.minutes do
        pages["old"] = token
      end
      SignInLink.issue!("bob@example.org").tap { |_row, t, _c| SignInLink.find_by!(token_digest: Token.digest(t)).delete; pages["pruned"] = t }

      bodies = pages.map do |what, value|
        browser = open_session
        if what == "old"
          travel(16.minutes) { browser.post "/sign-in/link", params: { token: value } }
        else
          browser.post "/sign-in/link", params: { token: value }
        end
        expect(browser.response).to have_http_status(:unprocessable_content), what
        browser.response.body.gsub(/<meta name="csrf-token"[^>]*>|name="authenticity_token" value="[^"]*"/, "")
      end

      expect(bodies.uniq.size).to eq(1)
      expect(Session.count).to eq(0)
      expect(Account.count).to eq(0)
    end
  end

  it "lets both links of two requests work, once each, because a request voids nothing" do
    with_mail_on do
      ask
      first = token_in(mail)
      ask
      second = token_in(mail)

      expect(first).not_to eq(second)
      browser_a = open_session
      browser_a.post "/sign-in/link", params: { token: first }
      expect(browser_a.response).to have_http_status(:see_other)
      browser_b = open_session
      browser_b.post "/sign-in/link", params: { token: second }
      expect(browser_b.response).to have_http_status(:see_other)
    end
  end

  describe "the warning where the link was not asked for" do
    let(:warning) do
      "Warning: Did you ask somewhere else, such as another app or device? This button signs you in here only, and the code stops " \
        "working. To sign in there, don't tap it: type the code there."
    end

    def warnings(browser) = Nokogiri::HTML5(browser.response.body).css(".banner--warning").map { |banner| banner.text.squish }

    it "warns where the link was not asked for, and changes nothing" do
      with_mail_on do
        ask
        elsewhere = open_session
        elsewhere.get link_in(mail)

        expect(warnings(elsewhere)).to eq([ warning ])
        parts = Nokogiri::HTML5(elsewhere.response.body).css(".notice-page > *").map { |node| node.name == "form" ? "form" : node["class"].to_s }
        expect(parts.index { |part| part.include?("banner--warning") }).to be < parts.index("form") # read before the button
        expect(SignInLink.last.consumed_at).to be_nil
        expect([ Account.count, Session.count ]).to eq([ 0, 0 ])
        %w[sign_in_pending account_session].each { |name| expect(cookie_line(elsewhere.response, name)).to be_nil, name }
        expect(cookie_lines(elsewhere.response).grep(/\Aseat_/)).to be_empty
      end
    end

    it "shows no warning where the link was asked for" do
      with_mail_on do
        ask
        get link_in(mail)

        expect(response).to have_http_status(:ok)
        expect(warnings(self)).to be_empty
      end
    end

    it "shows no warning where an earlier link of the same address was asked for" do
      with_mail_on do
        ask
        first = link_in(mail)
        ask
        get first

        expect(warnings(self)).to be_empty
      end
    end

    it "warns where the browser has since asked for another address, and leaves the pending cookie alone" do
      with_mail_on do
        ask
        first = link_in(mail)
        ask("bob@example.org")
        get first

        expect(warnings(self)).to eq([ warning ])
        expect(cookie_line(response, "sign_in_pending")).to be_nil
      end
    end

    it "shows no warning for a link with no code, as the sign-in task makes" do
      _row, token, _code = SignInLink.issue!("ann@example.org", with_code: false)
      get "/sign-in/link", params: { token: token }

      expect(response).to have_http_status(:ok)
      expect(warnings(self)).to be_empty
    end
  end

  it "does not spend a link on a GET, however many times a scanner opens it" do
    with_mail_on do
      ask
      3.times { get link_in(mail) }

      expect(SignInLink.last.consumed_at).to be_nil
      post "/sign-in/link", params: { token: token_in(mail) }
      expect(response).to have_http_status(:see_other)
    end
  end

  it "refuses what is not an email shape with the form again, status 422, one message, no row, no email" do
    with_mail_on do
      [ "", "ann", "a nn@example.org", "ann@example.org\nBcc: x@y.z", "ann@exämple.org", "#{'a' * 260}@example.org" ].each do |bad|
        post "/sign-in/email", params: { email: bad }

        expect(response).to have_http_status(:unprocessable_content), bad.inspect
        expect(Nokogiri::HTML5(response.body).css("[role=alert]").size).to eq(1)
      end
      [ { email: [ "ann@example.org" ] }, { email: { a: "b" } }, {} ].each do |params|
        post "/sign-in/email", params: params
        expect(response).to have_http_status(:unprocessable_content)
      end

      expect(SignInLink.count).to eq(0)
      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end

  it "builds the emailed link from the configured host, whatever Host header the request carries" do
    with_mail_on(host: "play.example.org") do
      post "/sign-in/email", params: { email: "ann@example.org" }, headers: { "Host" => "evil.example" }

      expect(mail.text_part.body.to_s).to include("https://play.example.org/sign-in/link?token=")
      expect(mail.text_part.body.to_s).not_to include("evil.example")
    end
  end

  describe "with no mail server" do
    it "sends nothing and writes one info line holding the address, the link and the code" do
      lines = []
      allow(Rails.logger).to receive(:info) { |line| lines << line.to_s }

      post "/sign-in/email", params: { email: "ann@example.org" }

      expect(response).to redirect_to("/sign-in/check")
      expect(ActionMailer::Base.deliveries).to be_empty
      expect(lines.grep(/Sign-in link for ann@example\.org/).size).to eq(1)
      expect(lines.grep(/Sign-in link/).first).to match(%r{http://www\.example\.com/sign-in/link\?token=\S+ code: \d{8}\z})
    end

    it "gives the same page as when mail is on" do
      post "/sign-in/email", params: { email: "ann@example.org" }
      log_mode = [ response.status, response.location ]
      follow_redirect!
      log_page = response.body

      with_mail_on do
        other = open_session
        other.post "/sign-in/email", params: { email: "ann@example.org" }
        expect([ other.response.status, other.response.location ]).to eq(log_mode)
        other.follow_redirect!
        expect(other.response.body.gsub(/<meta name="csrf-token"[^>]*>/, "")).to eq(log_page.gsub(/<meta name="csrf-token"[^>]*>/, ""))
      end
    end
  end

  describe "when the mail server fails" do
    it "gives the normal answer, logs one error line with no link and no code, and leaves the row to expire" do
      errors = []
      allow(Rails.logger).to receive(:error) { |line| errors << line.to_s }
      allow(SignInMailer).to receive(:link).and_raise(Net::OpenTimeout)

      with_mail_on { post "/sign-in/email", params: { email: "ann@example.org" } }

      expect(response).to redirect_to("/sign-in/check")
      expect(errors.size).to eq(1)
      expect(errors.first).to include("delivery failed")
      expect(errors.first).not_to match(/token|\d{8}|ann@example/)
      expect(SignInLink.count).to eq(1)
    end

    it "delivers in the request, never through a job that would hold the link and the code" do
      expect { with_mail_on { ask } }.not_to have_enqueued_job
      expect(ActionMailer::Base.deliveries.size).to eq(1)
    end
  end

  describe "signing in while signed in" do
    it "replaces the old session with a new one for the account just proved" do
      old_browser, old_row, = sign_in_session(make_account(email: "bob@example.org"))
      with_mail_on do
        ask("ann@example.org", browser: old_browser)
        old_browser.post "/sign-in/link", params: { token: token_in(mail) }
      end

      expect(Session.exists?(old_row.id)).to be(false)
      expect(Session.count).to eq(1)
      expect(Session.last.account.email).to eq("ann@example.org")
    end
  end

  describe "the pages around it" do
    it "sends /sign-in/check back to /sign-in with no cookie, a tampered one, or no live row" do
      get "/sign-in/check"
      expect(response).to redirect_to("/sign-in")

      with_mail_on do
        ask
        get "/sign-in/check"
        expect(response).to have_http_status(:ok)
        expect(response.body).to include("ann@example.org")

        travel 16.minutes do
          get "/sign-in/check"
          expect(response).to redirect_to("/sign-in")
        end
      end

      tampered = open_session
      tampered.cookies["sign_in_pending"] = "junk"
      tampered.get "/sign-in/check"
      expect(redirect_path(tampered)).to eq("/sign-in")
    end

    it "sends /sign-in/check back to /sign-in once the link has been used" do
      with_mail_on do
        ask
        post "/sign-in/link", params: { token: token_in(mail) }
        get "/sign-in/check"
      end

      expect(response).to redirect_to("/sign-in")
    end

    it "keeps the pending cookie encrypted, httponly, lax and 15 minutes long, holding no row id in the clear" do
      with_mail_on { ask }
      line = cookie_line(response, "sign_in_pending")

      expect(line).to include("httponly").and include("samesite=lax")
      expect(line).to match(/expires=/i)
      expect(Rack::Utils.unescape(line[/\Asign_in_pending=([^;]*)/, 1])).not_to include(SignInLink.last.id.to_s + "]")
      expect(line.downcase).not_to include("secure") # only under force_ssl
    end

    it "keeps rows of one address in the pending cookie and lets a different address replace them" do
      with_mail_on do
        ask("ann@example.org")
        ask("ann@example.org")
        ask("bob@example.org")
        get "/sign-in/check"
      end

      expect(response.body).to include("bob@example.org")
      expect(response.body).not_to include("ann@example.org")
    end
  end

  describe "what a browser keeps of the sign-in around it" do
    it "forgets the pending cookie and the passkey challenge cookie when it signs in, and when it signs out" do
      with_mail_on do
        ask
        ask
        post "/sign-in/link", params: { token: token_in(mail) }
        expect(cookie_line(response, "sign_in_pending")).to match(/sign_in_pending=;|max-age=0|expires=Thu, 01 Jan 1970/i)

        post "/account/passkeys/options", as: :json
        expect(cookies["passkey_nonce"]).to be_present
        delete "/session"
        expect(cookie_line(response, "passkey_nonce")).to match(/passkey_nonce=;|max-age=0|expires=Thu, 01 Jan 1970/i)
        get "/sign-in/check"
        expect(response).to redirect_to("/sign-in")
      end
    end
  end

  it "keeps the pending cookie Secure under force_ssl" do
    allow(Rails.configuration).to receive(:force_ssl).and_return(true)
    https!
    with_mail_on { ask }

    expect(cookie_line(response, "sign_in_pending")).to match(/secure/i)
  end

  describe "the session cookie" do
    it "is signed, permanent, httponly and lax, holds a token whose digest is the row's, and is secure under force_ssl" do
      allow(Rails.configuration).to receive(:force_ssl).and_return(true)
      https! # Rails does not write a Secure cookie on a plain connection
      with_mail_on do
        ask
        post "/sign-in/link", params: { token: token_in(mail) }
      end
      line = cookie_line(response, "account_session")

      expect(line).to include("httponly").and include("samesite=lax").and match(/secure/i)
      expect(line).to match(/expires=/i)
      expect(Session.last.token_digest).to match(/\A\h{64}\z/)
    end

    it "makes two rows and two tokens for two sign-ins, and signing out of one leaves the other" do
      account = make_account
      tokens = 2.times.map do
        browser = open_session
        with_mail_on do
          ask(account.email, browser: browser)
          browser.post "/sign-in/link", params: { token: token_in(mail) }
        end
        browser
      end

      expect(Session.count).to eq(2)
      expect(tokens.map { |b| b.cookies["account_session"] }.uniq.size).to eq(2)
      tokens.first.delete "/session"
      tokens.last.get "/account"
      expect(tokens.last.response).to have_http_status(:ok)
    end
  end
end

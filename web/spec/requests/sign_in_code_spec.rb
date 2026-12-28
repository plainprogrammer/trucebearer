require "rails_helper"

# The typed code, "Send again" and what the pending cookie binds.
RSpec.describe "Signing in with a typed code", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  before { ActionMailer::Base.deliveries.clear }

  def mail = ActionMailer::Base.deliveries.last
  def code_in(mail) = mail.text_part.body.to_s[/\b(\d{8})\b/, 1]
  def token_in(mail) = Rack::Utils.parse_query(URI(mail.text_part.body.to_s[%r{/sign-in/link\?\S+}]).query)["token"]
  def ask(address = "ann@example.org", browser: self) = browser.post("/sign-in/email", params: { email: address })
  def type(code, browser: self) = browser.post("/sign-in/code", params: { sign_in_code: code })
  def wrong(code) = (code.to_i + 1).to_s.rjust(8, "0")
  def didnt_work?(browser = self) = browser.response.status == 422 && Nokogiri::HTML5(browser.response.body).at_css("[role=alert]")&.text == "That code didn't work."

  it "says in the code's hint that the link may open somewhere else" do
    with_mail_on { ask }
    get "/sign-in/check"

    hint = Nokogiri::HTML5(response.body).at_css("#sign-in-code-hint")
    expect(hint.text.squish).to eq("Eight digits. The link may open a different browser or app, so type the code to sign in here.")
  end

  it "signs in as the link does, from the browser that asked" do
    with_mail_on do
      ask
      type code_in(mail)
    end

    expect(response).to redirect_to("/account/passkeys/new")
    expect(Account.pluck(:email)).to eq([ "ann@example.org" ])
    get "/account"
    expect(response).to have_http_status(:ok)
  end

  it "goes home, and makes no second account, for an address that has one" do
    existing = make_account
    with_mail_on do
      ask
      type code_in(mail)
    end

    expect(response).to redirect_to("/")
    expect(Account.where(email: "ann@example.org")).to contain_exactly(existing)
  end

  it "accepts the code with spaces or a hyphen in it, and counts letters or the wrong length as wrong" do
    with_mail_on do
      ask
      code = code_in(mail)
      [ "#{code}x", code[0, 7], "abcdefgh", "", code.reverse == code ? "00000000" : code.reverse ].each do |bad|
        type bad
        expect(didnt_work?).to be(true), bad.inspect
      end
      type "#{code[0, 4]} #{code[4, 4]}"
    end

    expect(response).to have_http_status(:see_other)
  end

  describe "a wrong code" do
    it "shows \"That code didn't work\" with 422 and adds one try to the newest listed row" do
      with_mail_on do
        ask
        type wrong(code_in(mail))
      end

      expect(didnt_work?).to be(true)
      expect(SignInLink.last.failed_attempts).to eq(1)
      expect(Nokogiri::HTML5(response.body).at_css("form[action='/sign-in/code']")).to be_present # the page is still the one to try again on
    end

    it "refuses even the right code after the address's tenth wrong try in 24 hours, while the link still works, and says only that it didn't work" do
      with_mail_on do
        ask
        right = code_in(mail)
        link_token = token_in(mail)
        2.times do # the client limit is 10 tries in 3 minutes, so the ten wrong tries are spread over two windows
          5.times { type wrong(right) }
          travel 4.minutes
        end

        expect(SignInLink.where(email: "ann@example.org").sum(:failed_attempts)).to eq(10)
        type right
        expect(didnt_work?).to be(true)
        expect(Account.count).to eq(0)

        other = open_session
        other.post "/sign-in/link", params: { token: link_token }
        expect(other.response).to have_http_status(:see_other)
      end
    end

    it "refuses the right code of a fresh row too, once the address has used its ten tries, while the new link works" do
      with_mail_on do
        ask
        right = code_in(mail)
        2.times do
          5.times { type wrong(right) }
          travel 4.minutes
        end
        post "/sign-in/again"
        fresh = code_in(mail)
        link = token_in(mail)
        type fresh

        expect(didnt_work?).to be(true)
        other = open_session
        other.post "/sign-in/link", params: { token: link }
        expect(other.response).to have_http_status(:see_other)
      end
    end

    it "forgets the tries after 24 hours" do
      with_mail_on do
        ask
        10.times { type wrong(code_in(mail)) }
        travel 25.hours
        post "/sign-in/email", params: { email: "ann@example.org" }
        type code_in(mail)
      end

      expect(response).to have_http_status(:see_other)
    end
  end

  it "signs in a signed-in browser as the account just proved, replacing its old session" do
    old, old_row, = sign_in_session(make_account(email: "bob@example.org"))
    with_mail_on do
      ask("ann@example.org", browser: old)
      type code_in(mail), browser: old
    end

    expect(Session.exists?(old_row.id)).to be(false)
    expect(Session.last.account.email).to eq("ann@example.org")
  end

  describe "the browser that did not ask" do
    it "fails the right code with no pending cookie, a tampered one, or another browser's, like a wrong code" do
      with_mail_on do
        ask
        right = code_in(mail)

        stranger = open_session
        type right, browser: stranger
        expect(didnt_work?(stranger)).to be(true)

        tampered = open_session
        tampered.cookies["sign_in_pending"] = "junk"
        type right, browser: tampered
        expect(didnt_work?(tampered)).to be(true)

        bob = open_session
        ask "bob@example.org", browser: bob
        type right, browser: bob
        expect(didnt_work?(bob)).to be(true)

        expect(Account.count).to eq(0)
      end
    end

    it "counts a post with no valid pending cookie toward the client limit only, and no row's tries" do
      SignInLink.issue!("ann@example.org")
      one_client = { "REMOTE_ADDR" => "203.0.113.7" }

      10.times { post "/sign-in/code", params: { sign_in_code: "12345678" }, headers: one_client }
      expect(SignInLink.sum(:failed_attempts)).to eq(0)

      post "/sign-in/code", params: { sign_in_code: "12345678" }, headers: one_client
      expect(response).to have_http_status(:too_many_requests)
      expect(response.body).to include("Too many tries")
    end

    it "charges a guess to the address it was made against, even when the cookie lists rows of two addresses" do
      victim, _victim_token, victim_code = SignInLink.issue!("victim@example.org")
      mine, = SignInLink.issue!("mine@example.org")
      attacker = open_session
      attacker.cookies["sign_in_pending"] = encrypted_cookie_value("sign_in_pending", [ victim.id, mine.id ])

      attacker.post "/sign-in/code", params: { sign_in_code: victim_code }

      expect(didnt_work?(attacker)).to be(true) # only the newest row's address counts: the victim's row is not tried
      expect(victim.reload.consumed_at).to be_nil
      mine.reload
      expect(mine.failed_attempts).to eq(1)
    end
  end

  describe "the right code that is too late or already used" do
    it "fails after 15 minutes" do
      with_mail_on do
        ask
        right = code_in(mail)
        travel 16.minutes
        type right
      end

      expect(didnt_work?).to be(true)
    end

    it "fails after the link of the same email was used" do
      with_mail_on do
        ask
        right = code_in(mail)
        other = open_session
        other.post "/sign-in/link", params: { token: token_in(mail) }
        type right
      end

      expect(didnt_work?).to be(true)
    end

    it "works once only" do
      with_mail_on do
        ask
        right = code_in(mail)
        type right
        expect(response).to have_http_status(:see_other)
        again = open_session
        again.cookies["sign_in_pending"] = cookies["sign_in_pending"]
        type right, browser: again
        expect(didnt_work?(again)).to be(true)
      end
    end
  end

  describe "Send again" do
    it "emails a new link to the address of the pending row, and both emails' codes then work from this browser" do
      with_mail_on do
        ask
        first = code_in(mail)
        post "/sign-in/again"
        expect(response).to redirect_to("/sign-in/check")
        second = code_in(mail)

        expect(ActionMailer::Base.deliveries.size).to eq(2)
        expect(mail.to).to eq([ "ann@example.org" ])
        expect(first).not_to eq(second)
        type first
      end

      expect(response).to have_http_status(:see_other)
    end

    it "takes the address from the pending row, never from a field" do
      with_mail_on do
        ask
        post "/sign-in/again", params: { email: "someone-else@example.org" }
      end

      expect(ActionMailer::Base.deliveries.map(&:to)).to eq([ [ "ann@example.org" ], [ "ann@example.org" ] ])
    end

    it "sends a browser with no pending cookie back to the sign-in page, sending nothing" do
      with_mail_on { post "/sign-in/again" }

      expect(response).to redirect_to("/sign-in")
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "counts toward the same limits as asking: one ask and five agains are six requests for one address in 15 minutes" do
      with_mail_on do
        ask
        4.times { post "/sign-in/again" }
        expect(response).to redirect_to("/sign-in/check")
        post "/sign-in/again"
      end

      expect(response).to have_http_status(:too_many_requests)
    end

    it "gives the same check page for an address with an account and one without, and a code for the first makes the account" do
      make_account(email: "has@example.org")
      with_mail_on do
        known = open_session
        unknown = open_session
        ask "has@example.org", browser: known
        ask "none@example.org", browser: unknown
        known.get "/sign-in/check"
        unknown.get "/sign-in/check"
        strip = ->(body, address) { body.gsub(address, "ADDRESS").gsub(/csrf-token" content="[^"]*"|name="authenticity_token" value="[^"]*"/, "") }
        expect(strip.(known.response.body, "has@example.org")).to eq(strip.(unknown.response.body, "none@example.org"))

        type code_in(mail), browser: unknown
      end

      expect(Account.pluck(:email)).to contain_exactly("has@example.org", "none@example.org")
    end
  end

  it "shows the code field with the right input hints" do
    with_mail_on { ask }
    get "/sign-in/check"
    field = Nokogiri::HTML5(response.body).at_css("input[name=sign_in_code]")

    expect(field["inputmode"]).to eq("numeric")
    expect(field["autocomplete"]).to eq("one-time-code")
    expect(field["autocapitalize"]).to eq("off")
    expect(Nokogiri::HTML5(response.body).at_css("label[for='#{field['id']}']")).to be_present
  end
end

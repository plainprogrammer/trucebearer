require "rails_helper"

# The page an invitation link opens (web/README.md, "Admins and invitations"). Opening it writes nothing: mail scanners and
# previewers open links before the person does.
RSpec.describe "Accepting an invitation", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:admin) { make_account(email: "admin@example.org", admin: true) }
  let(:person) { make_account(email: "person@example.org") }
  let(:phone) { sign_in_session(person).first }
  let!(:made) { Invitation.make!(sent_by: admin) }
  let(:invitation) { made.first }
  let(:token) { made.last }
  let(:again) { "Ask the person who sent it for a new one." }

  before { ActionMailer::Base.deliveries.clear }

  def open_link(session, value = token) = session.get("/invitation", params: { token: value })
  def accept(session, value = token) = session.post("/invitation", params: { token: value })
  def state = [ invitation.reload.attributes, Account.order(:id).pluck(:host_invited_at) ]
  def body(session) = session.response.body
  def page(session) = Nokogiri::HTML5(session.response.body)

  it "names the account and offers one button, writing nothing" do
    phone
    expect { open_link(phone) }.not_to(change { state })

    expect(phone.response).to have_http_status(:ok)
    expect(page(phone).at_css("main h1").text).to eq("You are invited to host")
    expect(body(phone)).to include("Accept to create games on this server with your account, person@example.org.")
    expect(page(phone).css("main button").map { |button| button.text.strip }).to eq([ "Accept invitation" ])
  end

  it "accepts, marks the account and goes home with the banner" do
    accept(phone)

    expect(phone.response).to have_http_status(:see_other)
    expect(redirect_path(phone)).to eq("/")
    phone.follow_redirect!
    expect(body(phone)).to include("Your account can now create games.")
    expect(person.reload.host_invited_at).to be_present
    expect(invitation.reload.redeemed_by).to eq(person)
  end

  describe "a signed-out browser" do
    let(:visitor) { open_session }
    let(:here) { "/invitation?token=#{token}" }

    def sign_in_by_link(session, email)
      _row, link_token, _code = SignInLink.issue!(email)
      session.post "/sign-in/link", params: { token: link_token }
    end

    it "is asked to sign in, and the way back is stored" do
      expect { open_link(visitor) }.not_to(change { state })

      expect(visitor.response).to have_http_status(:ok)
      expect(body(visitor)).to include("Sign in to accept. If you have no account, signing in makes one. If you end up somewhere else afterwards, open the invitation again.")
      expect(page(visitor).at_css("main a[href='/sign-in']").text.strip).to eq("Sign in")
      expect(decrypted_cookie_value(visitor, "sign_in_return")).to eq(here)
    end

    it "comes back after signing in by an emailed link, a new account included" do
      open_link(visitor)
      sign_in_by_link(visitor, "new@example.org")

      expect(visitor.response.location).to end_with(here)
      visitor.follow_redirect!
      expect(page(visitor).css("main button").map { |button| button.text.strip }).to eq([ "Accept invitation" ])
      expect(visitor.response.headers["Referrer-Policy"]).to eq("no-referrer")
      accept(visitor)
      expect(Account.find_by(email: "new@example.org").host_invited_at).to be_present
    end

    it "comes back after signing in by code" do
      open_link(visitor)
      with_mail_on do
        visitor.post "/sign-in/email", params: { email: "code@example.org" }
        code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]
        visitor.post "/sign-in/code", params: { sign_in_code: code }
      end

      expect(visitor.response.location).to end_with(here)
    end

    it "comes back after signing in by passkey" do
      register_passkey(sign_in_session(person).first)
      open_link(visitor)
      _options, assertion = sign_in_assertion(visitor)
      post_assertion(visitor, assertion)

      expect(json(visitor)).to eq("redirect" => here)
    end

    it "replaces a path an earlier page stored" do
      visitor.get "/games/new"
      open_link(visitor)

      expect(decrypted_cookie_value(visitor, "sign_in_return")).to eq(here)
    end

    it "that posts is sent to sign in, spending nothing" do
      expect { accept(visitor) }.not_to(change { state })

      expect(visitor.response).to have_http_status(:see_other)
      expect(redirect_path(visitor)).to eq("/sign-in")
      expect(decrypted_cookie_value(visitor, "sign_in_return")).to eq(here)
    end

    it "lands only on the invitation page or the usual one, whatever the request carries" do
      [ "https://evil.example/", "//evil.example/", "/invitation?token=#{token}&to=https://evil.example/",
        "/invitation?token=#{'a' * 33}", "/invitation?token=#{'a' * 31}", "/invitation?token=#{token}\n", "/invitation" ].each_with_index do |path, index|
        browser = open_session
        browser.cookies["sign_in_return"] = encrypted_cookie_value("sign_in_return", path)
        sign_in_by_link(browser, "tamper#{index}@example.org")
        expect(redirect_path(browser)).to eq("/account/passkeys/new"), path.inspect
      end

      browser = open_session
      browser.get "/invitation", params: { token: token, return_to: "https://evil.example/", redirect: "//evil.example/" }
      sign_in_by_link(browser, "asked@example.org")
      expect(URI(browser.response.location).host).to eq("www.example.com")
      expect(browser.response.location).to end_with(here)
    end

    it "stores a return only for the exact token shape" do
      expect(SignInReturn.return_path?("/invitation?token=#{'a' * 32}")).to be(true)
      [ "/invitation?token=#{'a' * 31}", "/invitation?token=#{'a' * 33}", "/invitation?token=#{'a' * 32}&x=1", "/invitation" ].each do |path|
        expect(SignInReturn.return_path?(path)).to be(false), path
      end
    end
  end

  # The row goes behind the request's back, as another process's delete would: a write through this connection would empty the
  # query cache, and the cache is what could answer the second lookup with the row that is gone.
  it "answers a record deleted while it was being accepted as a broken link" do
    phone
    allow_any_instance_of(Invitation).to receive(:accept!).and_wrap_original do |original, account|
      ActiveRecord::Base.connection.raw_connection.execute("DELETE FROM invitations WHERE id = #{original.receiver.id.to_i}")
      original.call(account)
    end

    accept(phone)

    expect(phone.response).to have_http_status(:unprocessable_content)
    expect(body(phone)).to include(CGI.escapeHTML("That invitation link didn't work."))
    expect(person.reload.host_invited_at).to be_nil
  end

  it "keeps each of its pages out of Turbo's snapshot cache, so Back shows nothing stale" do
    pages = []
    note = lambda { |session| pages << page(session).at_css("meta[name=turbo-cache-control]")&.[]("content") }
    host = sign_in_session(make_account(email: "host@example.org", host_invited_at: Time.current)).first

    [ phone, open_session, host ].each { |session| open_link(session) && note.call(session) }
    open_link(phone, "nothing")
    note.call(phone)

    expect(pages).to eq(%w[ no-cache no-cache no-cache no-cache ])
  end

  describe "a link that lets nobody in" do
    def refused(session, words)
      expect(session.response).to have_http_status(:unprocessable_content)
      expect(page(session).at_css("main h1").text).to eq(words)
      expect(body(session)).to include(again)
      expect(page(session).css("main button")).to be_empty
    end

    {
      "used" => [ "This invitation has already been used.", ->(row, admin) { row.update_columns(redeemed_at: Time.current, redeemed_by_id: admin.id) } ],
      "expired" => [ "This invitation has expired.", ->(row, _admin) { row.update_columns(expires_at: 1.second.ago) } ],
      "withdrawn" => [ "This invitation was withdrawn.", ->(row, _admin) { row.update_columns(revoked_at: Time.current) } ]
    }.each do |label, (words, finish)|
      it "says so for a #{label} one, signed in or out, writing and storing nothing" do
        finish.call(invitation, admin)
        visitor = open_session
        phone

        [ phone, visitor ].each do |session|
          expect { open_link(session) }.not_to(change { state })
          refused(session, words)
          expect { accept(session) }.not_to(change { state })
          refused(session, words)
          expect(cookie_line(session.response, "sign_in_return")).to be_nil
        end
        expect(body(visitor).include?("If you accepted it, sign in.")).to be(label == "used")
        expect(body(phone)).not_to include("If you accepted it, sign in.")
      end
    end

    it "answers every broken token alike, a deleted record included" do
      gone_row, gone = Invitation.make!(sent_by: admin)
      gone_row.destroy

      [ "unknown", "", nil, token[0..-2], [ token ], { "a" => token }, gone ].each do |value|
        params = value.nil? ? {} : { token: value }
        phone.get "/invitation", params: params
        refused(phone, "That invitation link didn't work.")
        phone.post "/invitation", params: params
        refused(phone, "That invitation link didn't work.")
      end
      expect(state.last).to all(be_nil)
    end
  end

  it "sends the account that used it home, on the page and on a second press" do
    accept(phone)

    [ -> { open_link(phone) }, -> { accept(phone) } ].each do |request|
      expect { request.call }.not_to(change { state })
      expect(phone.response).to have_http_status(:see_other)
      expect(redirect_path(phone)).to eq("/")
    end
  end

  it "tells an account that can already create games, and keeps the invitation" do
    person.update!(host_invited_at: Time.current)

    open_link(phone)
    expect(phone.response).to have_http_status(:ok)
    expect(body(phone)).to include("Your account can already create games. This invitation has not been used.")

    expect { accept(phone) }.not_to(change { state })
    expect(phone.response).to have_http_status(:unprocessable_content)
    expect(body(phone)).to include("Your account can already create games. This invitation has not been used.")
  end

  it "sends no-referrer and no-store on every answer, the 429 included" do
    answers = []
    record = -> { answers << [ phone.response.status, phone.response.headers["Referrer-Policy"], phone.response.headers["Cache-Control"] ] }
    open_link(phone) && record.call
    accept(phone) && record.call
    open_link(phone, "unknown") && record.call
    18.times { open_link(phone, "unknown") }
    record.call

    expect(answers.map(&:first)).to eq([ 200, 303, 422, 429 ])
    answers.each { |status, referrer, cache| expect([ referrer, cache ]).to eq([ "no-referrer", "no-store" ]), status.to_s }
  end

  it "allows one client 20 requests a minute, GET and POST together" do
    10.times { open_link(phone, "unknown") }
    10.times { accept(phone, "unknown") }
    open_link(phone)
    expect(phone.response).to have_http_status(:too_many_requests)
    expect(body(phone)).to include("Too many tries.")

    travel 61.seconds
    open_link(phone)
    expect(phone.response).to have_http_status(:ok)
  end

  it "keeps the token out of the log, the database and every cookie a script could read" do
    log = StringIO.new
    logger = Logger.new(log)
    Rails.logger.broadcast_to(logger)
    begin
      visitor = open_session
      open_link(visitor)
      accept(visitor)
      sign_in_by_link = -> { _row, link_token, _code = SignInLink.issue!(person.email); visitor.post "/sign-in/link", params: { token: link_token } }
      sign_in_by_link.call
      visitor.follow_redirect!
      accept(visitor)
    ensure
      Rails.logger.stop_broadcasting_to(logger)
    end

    expect(log.string).to include("Redirected to").and include("[FILTERED]")
    expect(log.string).not_to include(token)
    expect(Invitation.connection.select_all("SELECT * FROM invitations").rows.flatten.map(&:to_s)).not_to include(token)
    expect(visitor.cookies.to_hash.values).to all(satisfy { |value| !value.include?(token) })
  end
end

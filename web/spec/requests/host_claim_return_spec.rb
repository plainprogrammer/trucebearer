require "rails_helper"

# Signing in and coming back to the claim page (spec 043 D12 with D4; ACs 4.5, 4.9 to 4.12, 5.2). Here the claim page itself stores
# the cookie, so each example is end to end: the signed-out page, the sign-in, the landing and the claim.
RSpec.describe "Returning to the claim page after sign-in", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:legacy) { legacy_game(power: "england") }
  let(:id) { legacy.game.public_id }
  let(:link) { "/games/#{id}/host-link" }
  let(:claim_path) { "#{link}?token=#{legacy.host_token}" }

  before { ActionMailer::Base.deliveries.clear }

  def sign_in_by_link(session, email)
    _row, token, _code = SignInLink.issue!(email)
    session.get "/sign-in/link", params: { token: token }
    session.post "/sign-in/link", params: { token: token }
  end

  def sign_in_by_code(session, email)
    with_mail_on do
      session.post "/sign-in/email", params: { email: email }
      code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]
      session.post "/sign-in/code", params: { sign_in_code: code }
    end
  end

  def cookie_deleted?(session) = cookie_lines(session.response).any? { |line| line.start_with?("sign_in_return=;") && line.match?(/expires=Thu, 01 Jan 1970/i) }

  # A signed-out browser that has opened the claim link, so it holds the return cookie.
  def visited_link(path = claim_path)
    open_session.tap { |phone| phone.get path }
  end

  def expect_claim_page_then_claim(phone)
    phone.get phone.response.location
    expect(phone.response).to have_http_status(:ok)
    expect(Nokogiri::HTML5(phone.response.body).at_css("button").text).to eq("Claim this game")
    expect(legacy.game.reload).to be_claimable # signing in alone claims nothing (D4)

    phone.post link, params: { token: legacy.host_token }
    expect(legacy.game.reload.host_account_id).to eq(Account.find_by!(email: "ann@example.org").id)
  end

  describe "a signed-out GET and POST store the claim path (AC-4.5)" do
    it "stores the path with the token after a GET with a token, and the bare path on the cookie path" do
      phone = visited_link
      expect(decrypted_cookie_value(phone, "sign_in_return")).to eq(claim_path)

      cookie_only = legacy_cookie_session(legacy)
      cookie_only.get link
      expect(decrypted_cookie_value(cookie_only, "sign_in_return")).to eq(link)
    end

    it "stores the path after a POST too" do
      phone = open_session
      phone.post link, params: { token: legacy.host_token }
      expect(decrypted_cookie_value(phone, "sign_in_return")).to eq(claim_path)
    end

    it "stores nothing for a token that is too long to be a target, because it is a wrong token anyway" do
      phone = open_session
      phone.get link, params: { token: "a" * 65 }
      expect(phone.response).to have_http_status(:not_found)
      expect(phone.cookies["sign_in_return"]).to be_nil
    end
  end

  describe "the three landings (AC-4.9)" do
    it "returns to the claim page after an emailed link" do
      phone = visited_link
      sign_in_by_link(phone, "ann@example.org")

      expect(phone.response).to have_http_status(:see_other)
      expect(phone.response.location).to end_with(claim_path)
      expect(cookie_deleted?(phone)).to be(true)
      expect_claim_page_then_claim(phone)
    end

    it "returns to the claim page after a typed code" do
      phone = visited_link
      sign_in_by_code(phone, "ann@example.org")

      expect(phone.response).to have_http_status(:see_other)
      expect(phone.response.location).to end_with(claim_path)
      expect(cookie_deleted?(phone)).to be(true)
      expect_claim_page_then_claim(phone)
    end

    it "answers a passkey sign-in's JSON with the claim path" do
      account = make_account
      register_passkey(sign_in_session(account).first)
      phone = visited_link
      _options, assertion = sign_in_assertion(phone)
      post_assertion(phone, assertion)

      expect(json(phone)).to eq("redirect" => claim_path)
      expect(cookie_deleted?(phone)).to be(true)
      phone.get json(phone)["redirect"]
      expect(phone.response).to have_http_status(:ok)
      expect(legacy.game.reload).to be_claimable
    end

    it "keeps the token out of the log line of the redirect" do
      phone = visited_link
      io = StringIO.new
      logger = Logger.new(io)
      Rails.logger.broadcast_to(logger)
      begin
        sign_in_by_link(phone, "ann@example.org")
      ensure
        Rails.logger.stop_broadcasting_to(logger)
      end

      expect(io.string).to include("Redirected to").and include("#{link}?token=[FILTERED]")
      expect(io.string).not_to include(legacy.host_token)
    end
  end

  it "returns a new account to the claim page and not to add-a-passkey (AC-4.10)" do
    phone = visited_link
    sign_in_by_link(phone, "new-host@example.org")

    expect(Account.exists?(email: "new-host@example.org")).to be(true)
    expect(phone.response.location).to end_with(claim_path)
    expect(phone.response.location).not_to include("passkeys")
  end

  describe "the cookie (AC-4.11)" do
    it "is encrypted, httponly, lax, expires in 30 minutes and holds one path" do
      freeze_time do
        phone = visited_link
        line = cookie_line(phone.response, "sign_in_return")

        expect(line).not_to include(legacy.host_token)
        expect(line).not_to include(id)
        expect(line.downcase).to include("httponly").and include("samesite=lax")
        expect(Time.httpdate(line[/expires=([^;]+)/i, 1]).to_i).to eq(30.minutes.from_now.to_i)
        expect(line.downcase).not_to include("secure") # only under force_ssl
        expect(decrypted_cookie_value(phone, "sign_in_return")).to eq(claim_path)
      end
    end

    it "is Secure under force_ssl" do
      allow(Rails.configuration).to receive(:force_ssl).and_return(true)
      phone = open_session
      phone.https!
      phone.get link, params: { token: legacy.host_token }

      expect(cookie_line(phone.response, "sign_in_return").downcase).to include("secure")
    end

    it "is not taken when it is expired, tampered or used, and the sign-in lands on the home page" do
      make_account # so none of the sign-ins makes one, which would land on add-a-passkey
      phone = visited_link
      travel(31.minutes) { sign_in_by_link(phone, "ann@example.org") }
      expect(redirect_path(phone)).to eq("/")

      tampered = visited_link
      tampered.cookies["sign_in_return"] = tampered.cookies["sign_in_return"].reverse
      sign_in_by_link(tampered, "ann@example.org")
      expect(redirect_path(tampered)).to eq("/")
      expect(cookie_deleted?(tampered)).to be(true)

      used = visited_link
      sign_in_by_link(used, "ann@example.org")
      expect(used.response.location).to end_with(claim_path)
      sign_in_by_link(used, "ann@example.org") # the cookie went with the first sign-in
      expect(redirect_path(used)).to eq("/")
    end

    it "is still there after a failed sign-in" do
      phone = visited_link
      phone.post "/sign-in/link", params: { token: "junk" }

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(decrypted_cookie_value(phone, "sign_in_return")).to eq(claim_path)
    end
  end

  describe "when no cookie is set (AC-4.12)" do
    it "sets none for a signed-in browser or on any failure, and signing out deletes it" do
      signed_in = sign_in_session(make_account).first
      signed_in.get link, params: { token: legacy.host_token }
      expect(cookie_line(signed_in.response, "sign_in_return")).to be_nil

      stranger = open_session
      stranger.get link, params: { token: "wrong" }
      expect(cookie_line(stranger.response, "sign_in_return")).to be_nil

      phone = visited_link
      sign_in_by_link(phone, "ann@example.org") # the cookie is spent; put it back, then sign out
      phone.cookies["sign_in_return"] = encrypted_cookie_value("sign_in_return", claim_path)
      phone.delete "/session"
      expect(cookie_deleted?(phone)).to be(true)
    end

    it "lands on the home page when the sign-in happens in a browser without the cookie" do
      make_account
      visited_link
      other = open_session
      sign_in_by_link(other, "ann@example.org")

      expect(redirect_path(other)).to eq("/")
    end
  end

  it "claims end to end by the cookie the browser already holds (AC-5.2)" do
    phone = legacy_cookie_session(legacy)
    phone.get link
    expect(page_links(phone)).to include("/sign-in")

    sign_in_by_link(phone, "ann@example.org")
    expect(phone.response.location).to end_with(link)
    expect(phone.response.location).not_to include("token")

    phone.get link
    expect(phone.response).to have_http_status(:ok)
    expect(Nokogiri::HTML5(phone.response.body).at_css("input[name=token]")).to be_nil

    phone.post link
    expect(redirect_path(phone)).to eq("/games/#{id}/host")
    expect(legacy.game.reload.host_account).to eq(Account.find_by!(email: "ann@example.org"))
    expect(cookie_line(phone.response, "host_#{id}")).to match(/expires=Thu, 01 Jan 1970/i)
    phone.get "/games/#{id}/host"
    expect(phone.response).to have_http_status(:ok)
  end

  def page_links(phone) = Nokogiri::HTML5(phone.response.body).css("a").map { |a| a["href"] }
end

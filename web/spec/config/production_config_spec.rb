require "rails_helper"

# Production turns on SSL handling, so cookies are Secure and plain http is sent to https.
RSpec.describe "The production configuration" do
  let(:live_lines) do
    File.readlines(Rails.root.join("config/environments/production.rb")).reject { |line| line.strip.start_with?("#") }.join
  end

  it "exempts nothing but the health check from the https redirect and the host check, so the association file is served on the instance's own host" do
    expect(live_lines.scan(%r{request\.path == "([^"]+)"})).to eq([ [ "/up" ], [ "/up" ] ])
  end

  it "assumes SSL behind the proxy and forces it, leaving the health check alone" do
    expect(live_lines).to match(/^\s*config\.assume_ssl = true\s*$/)
    expect(live_lines).to match(/^\s*config\.force_ssl = true\s*$/)
    expect(live_lines).to match(%r{^\s*config\.ssl_options = \{ redirect: \{ exclude: ->\(request\) \{ request\.path == "/up" \} \} \}\s*$})
  end

  # Issue #30: the public host name is one variable, TRUCEBEARER_HOST, shared with kamal-proxy's host in deploy.yml. Unset keeps
  # Rails' own default (every host), the same unset-is-harmless pattern as the other TRUCEBEARER_ variables.
  it "allows only the host named in TRUCEBEARER_HOST, when it is set and not blank, ignoring stray spaces" do
    expect(live_lines).to match(/^\s*allowed_host = ENV\["TRUCEBEARER_HOST"\]\.to_s\.strip\.presence\s*$/)
    expect(live_lines).to match(/^\s*config\.hosts = \[ allowed_host \] if allowed_host\s*$/)
  end

  # Apple's servers fetch the association file for the instance's own host, so it needs no exemption: the host list is the one host
  # and the health check is the only path that skips the check.
  it "restricts hosts to TRUCEBEARER_HOST alone and exempts no path from the host check but the health check" do
    expect(live_lines.scan(/^\s*config\.hosts\s*=.*$/).map(&:strip)).to eq([ "config.hosts = [ allowed_host ] if allowed_host" ])
    expect(live_lines.scan(/host_authorization\s*=.*$/).size).to eq(1)
    expect(live_lines).not_to match(/well-known|apple-app-site-association/)
  end

  it "skips the host check for the health check, which kamal-proxy sends straight to the container" do
    expect(live_lines).to match(%r{^\s*config\.host_authorization = \{ exclude: ->\(request\) \{ request\.path == "/up" \} \}\s*$})
  end

  # Nothing in the suite boots production, so the live lines are read, as for the settings above.
  it "reads the sign-in settings: SMTP only when mail is on, no mailer log, no placeholder host" do
    expect(live_lines).to include('require_relative "../../lib/sign_in_settings"')
    expect(live_lines).to match(/^\s*if SignInSettings\.mail_on\?\s*$/)
    expect(live_lines).to match(/^\s*config\.action_mailer\.delivery_method = :smtp\s*$/)
    expect(live_lines).to match(/^\s*config\.action_mailer\.smtp_settings = SignInSettings\.smtp_settings\s*$/)
    expect(live_lines).to match(/^\s*config\.action_mailer\.logger = nil\b/)
    expect(live_lines).not_to include("example.com")
  end

  # Rails writes the bind values of SQL to the log at the debug level, through a filter a model's filter_attributes does not
  # reach, so a saved order's text can appear in a debug log. The default of info keeps it out (docs/behavior/orders.md, "Entering orders").
  it "logs at info unless told otherwise, so orders stay out of the SQL log" do
    expect(live_lines).to match(/^\s*config\.log_level = ENV\.fetch\("RAILS_LOG_LEVEL", "info"\)\s*$/)
  end

  describe "with the SSL middleware that force_ssl adds" do
    around do |example|
      original = ENV["TRUCEBEARER_PASSPHRASE"]
      ENV["TRUCEBEARER_PASSPHRASE"] = "open sesame"
      example.run
    ensure
      ENV["TRUCEBEARER_PASSPHRASE"] = original
    end

    # Rack::MockRequest has no integration session, so the account's cookie is put in the header by hand (creating a game needs one).
    def cookie_header(account) = "account_session=#{Rack::Utils.escape(signed_cookie_value('account_session', Session.start(account).last))}"

    def cookie_lines_of(response) = Array(response.headers["set-cookie"]).flat_map { |value| value.to_s.split("\n") }

    it "answers the association file over https with no redirect, which Apple's fetch needs" do
      with_env("TRUCEBEARER_IOS_APP_ID" => "ABCDE12345.app.trucebearer.ios") do
        response = Rack::MockRequest.new(ActionDispatch::SSL.new(Rails.application))
                                    .get("https://www.example.com/.well-known/apple-app-site-association", "REMOTE_ADDR" => "203.0.113.7")

        expect(response.status).to eq(200)
        expect(response.headers["location"]).to be_nil
      end
    end

    it "marks the seat cookie of a created game Secure, and every cookie the response sets" do
      app = ActionDispatch::SSL.new(Rails.application)
      power = RulesEngine.powers.first.id.to_s
      response = Rack::MockRequest.new(app).post("https://www.example.com/games",
                                                 "REMOTE_ADDR" => "203.0.113.5", "HTTP_COOKIE" => cookie_header(make_account),
                                                 params: { passphrase: "open sesame", power: power })

      expect(response.status).to eq(302)
      lines = cookie_lines_of(response)
      expect(lines.grep(/\Aseat_/).size).to eq(1)
      expect(lines.grep(/\Ahost_/)).to be_empty
      expect(lines).to all(match(/;\s*secure/i))
    end

    it "marks the session cookie Secure on a response that writes the session (a reissue's QR flash)" do
      app = ActionDispatch::SSL.new(Rails.application)
      account = make_account
      game = Game.start!(host: account, power: "germany").game
      game.take_seat!("england")
      response = Rack::MockRequest.new(app).post("https://www.example.com/games/#{game.public_id}/host/seats/england/reissue",
                                                 "REMOTE_ADDR" => "203.0.113.6", "HTTP_COOKIE" => cookie_header(account))

      expect(response.status).to eq(302)
      expect(response.headers["location"]).to end_with("/host/seats/england/qr")
      lines = cookie_lines_of(response)
      session_lines = lines.grep(/\A#{Regexp.escape(Rails.application.config.session_options[:key])}=/)
      expect(session_lines).not_to be_empty
      expect(lines).to all(match(/;\s*secure/i))
    end
  end
end

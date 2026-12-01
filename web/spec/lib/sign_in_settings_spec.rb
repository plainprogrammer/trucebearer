require "rails_helper"

# The sign-in settings (spec 042 D11, D12): when mail is on, the SMTP hash, and the passkey origin.
RSpec.describe SignInSettings do
  describe "mail" do
    it "is on only when the server, the From address and the host are all set and not blank (AC-7.1)" do
      with_mail_on { expect(SignInSettings.mail_on?).to be(true) }

      with_env("TRUCEBEARER_SMTP_ADDRESS" => "smtp.example.org", "TRUCEBEARER_MAIL_FROM" => "  ", "TRUCEBEARER_HOST" => "play.example.org") do
        expect(SignInSettings.mail_on?).to be(false)
        expect(SignInSettings.missing_mail_variables).to eq(%w[TRUCEBEARER_MAIL_FROM])
      end
      with_env { expect(SignInSettings.missing_mail_variables).to eq(SignInSettings::MAIL_VARIABLES) }
    end

    it "warns of a half-set configuration, and of nothing when only the host is set, as every deploy sets it (AC-7.9)" do
      with_env("TRUCEBEARER_SMTP_ADDRESS" => "smtp.example.org", "TRUCEBEARER_HOST" => "play.example.org") do
        expect(SignInSettings.partly_configured?).to be(true)
      end
      with_env("TRUCEBEARER_HOST" => "play.example.org") { expect(SignInSettings.partly_configured?).to be(false) }
      with_mail_on { expect(SignInSettings.partly_configured?).to be(false) }
    end

    it "words the boot warning, naming what is missing, only for a half-set configuration (AC-7.9)" do
      with_env("TRUCEBEARER_SMTP_ADDRESS" => "smtp.example.org", "TRUCEBEARER_HOST" => "play.example.org") do
        expect(SignInSettings.boot_warning).to include("Sign-in mail is off").and include("TRUCEBEARER_MAIL_FROM")
        expect(SignInSettings.boot_warning).not_to include("TRUCEBEARER_HOST")
      end
      with_env("TRUCEBEARER_HOST" => "play.example.org") { expect(SignInSettings.boot_warning).to be_nil }
    end

    it "builds the emailed link from the host, over https, never from a request (AC-7.3)" do
      with_mail_on(host: " play.example.org ") { expect(SignInSettings.mail_link_base).to eq("https://play.example.org") }
    end
  end

  describe ".smtp_settings (AC-7.1, AC-7.10)" do
    def settings(vars) = SignInSettings.smtp_settings({ "TRUCEBEARER_SMTP_ADDRESS" => "smtp.example.org" }.merge(vars))

    it "defaults to port 587 with STARTTLS required, verified certificates and 5 second timeouts" do
      expect(settings({})).to include(address: "smtp.example.org", port: 587, enable_starttls: :always, openssl_verify_mode: "peer",
                                      open_timeout: 5, read_timeout: 5)
      expect(settings({})).not_to include(:tls)
    end

    it "uses implicit TLS on port 465 and no STARTTLS" do
      expect(settings("TRUCEBEARER_SMTP_PORT" => "465")).to include(port: 465, tls: true)
      expect(settings("TRUCEBEARER_SMTP_PORT" => "465")).not_to include(:enable_starttls)
    end

    it "sends a user name and password only when a user name is set" do
      expect(settings({})).not_to include(:user_name, :password, :authentication)
      expect(settings("TRUCEBEARER_SMTP_USERNAME" => "mailer", "TRUCEBEARER_SMTP_PASSWORD" => "s3cret"))
        .to include(user_name: "mailer", password: "s3cret", authentication: :plain)
    end
  end

  describe "the passkey origin (AC-3.5, AC-7.9)" do
    let(:request) { instance_double(ActionDispatch::Request, base_url: "http://localhost:3000") }

    it "is the setting when there is one" do
      with_env("TRUCEBEARER_PASSKEY_ORIGIN" => "https://play.example.org", "TRUCEBEARER_HOST" => "other.example.net") do
        expect(SignInSettings.passkey_origin(request)).to eq("https://play.example.org")
        expect(SignInSettings.passkey_rp_id(request)).to eq("play.example.org")
      end
    end

    it "is https and the host when only the host is set" do
      with_env("TRUCEBEARER_HOST" => "play.example.org") { expect(SignInSettings.passkey_origin(request)).to eq("https://play.example.org") }
    end

    it "is the request's own origin when nothing is set, and its host is the relying-party id" do
      expect(SignInSettings.passkey_origin(request)).to eq("http://localhost:3000")
      expect(SignInSettings.passkey_rp_id(request)).to eq("localhost")
    end

    it "refuses a value that is not an origin" do
      [ "play.example.org", "https://x.org/path", "https://x.org/", "https://x.org?q=1", "https://x y", "ftp://x.org", "" ].each do |bad|
        expect { SignInSettings.parse_origin!(bad) }.to raise_error(ArgumentError, /TRUCEBEARER_PASSKEY_ORIGIN/), bad.inspect
      end
      expect(SignInSettings.parse_origin!("http://localhost:3000")).to eq("http://localhost:3000")
      expect(SignInSettings.parse_origin!("https://play.example.org:8443")).to eq("https://play.example.org:8443")
    end

    it "refuses an origin a browser would never send, because every passkey ceremony would then fail without an error: capitals, a default port, user info" do
      [ "https://Play.Example.org", "https://play.example.org:443", "http://play.example.org:80", "https://user@play.example.org" ].each do |odd|
        expect { SignInSettings.parse_origin!(odd) }.to raise_error(ArgumentError, /TRUCEBEARER_PASSKEY_ORIGIN/), odd
      end
    end
  end
end

require "rails_helper"

# Asking for a link never says whether the address has an account, and the limits count either way (spec 042 D6, D10, Story 6).
RSpec.describe "Asking for a sign-in link", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  before { ActionMailer::Base.deliveries.clear }

  def limited?(response = self.response) = response.status == 429 && response.body.include?("Too many tries")

  def shape(browser)
    response = browser.response
    cookies = cookie_lines(response).map { |line| line.sub(/=[^;]*/, "=VALUE").sub(/expires=[^;]*/i, "expires=T") }.sort
    [ response.status, response.location.to_s, response.headers.keys.sort, cookies ]
  end

  def placeholder(text, address) = text.gsub(address, "ADDRESS").gsub(/token=\S+/, "token=TOKEN").gsub(/\b\d{8}\b/, "CODE")

  [ "mail on", "log mode" ].each do |mode|
    describe "with #{mode}" do
      def in_mode(mode, &block) = (mode == "mail on" ? with_mail_on(&block) : block.call)

      it "answers an address with an account and one without in the same way, with the same email or log line (AC-6.2)" do
        make_account(email: "has@example.org")
        lines = []
        allow(Rails.logger).to receive(:info) { |line| lines << line.to_s if line.to_s.start_with?("Sign-in link") }

        in_mode(mode) do
          known = open_session
          unknown = open_session
          known.post "/sign-in/email", params: { email: "has@example.org" }
          unknown.post "/sign-in/email", params: { email: "none@example.org" }
          expect(shape(known)).to eq(shape(unknown))

          known.get "/sign-in/check"
          unknown.get "/sign-in/check"
          expect(placeholder(known.response.body, "has@example.org").gsub(/csrf-token" content="[^"]*"/, "")).to eq(placeholder(unknown.response.body, "none@example.org").gsub(/csrf-token" content="[^"]*"/, ""))

          if mode == "mail on"
            texts = ActionMailer::Base.deliveries.map { |mail| placeholder(mail.text_part.body.to_s, mail.to.first) }
            expect(ActionMailer::Base.deliveries.size).to eq(2)
            expect(texts.uniq.size).to eq(1)
          else
            expect(lines.size).to eq(2)
            expect(lines.map { |line| placeholder(line, line[/for (\S+):/, 1]) }.uniq.size).to eq(1)
          end
        end
      end
    end
  end

  it "never asks the accounts table anything while asking for a link (D10)" do
    make_account(email: "has@example.org")
    queries = []
    counter = ->(*, payload) { queries << payload[:sql] if payload[:name] != "SCHEMA" && payload[:sql].match?(/\baccounts\b/) }

    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
      post "/sign-in/email", params: { email: "has@example.org" }
      post "/sign-in/email", params: { email: "none@example.org" }
    end

    expect(queries).to be_empty
  end

  describe "the limits (AC-6.1)" do
    let(:one_client) { { "REMOTE_ADDR" => "203.0.113.7" } }
    let(:other_client) { { "REMOTE_ADDR" => "203.0.113.8" } }

    it "allows 10 requests in 3 minutes from one client, whatever the address, and refuses the eleventh" do
      10.times { |i| post "/sign-in/email", params: { email: "person#{i}@example.org" }, headers: one_client }
      expect(response).to have_http_status(:see_other)

      post "/sign-in/email", params: { email: "another@example.org" }, headers: one_client
      expect(limited?).to be(true)

      post "/sign-in/email", params: { email: "another@example.org" }, headers: other_client
      expect(response).to have_http_status(:see_other)
    end

    it "allows 5 requests in 15 minutes for one address, from any clients, and refuses the sixth; another address is unaffected" do
      5.times { |i| post "/sign-in/email", params: { email: "ann@example.org" }, headers: { "REMOTE_ADDR" => "203.0.113.#{20 + i}" } }
      post "/sign-in/email", params: { email: "ann@example.org" }, headers: { "REMOTE_ADDR" => "203.0.113.99" }
      expect(limited?).to be(true)

      post "/sign-in/email", params: { email: "bob@example.org" }, headers: { "REMOTE_ADDR" => "203.0.113.99" }
      expect(response).to have_http_status(:see_other)
    end

    it "counts a request whether or not the address has an account" do
      make_account(email: "ann@example.org")
      5.times { post "/sign-in/email", params: { email: "ann@example.org" } }
      post "/sign-in/email", params: { email: "ANN@example.org " }
      expect(limited?).to be(true)
    end

    it "refuses the twenty-first request for one address in 24 hours, counted from the rows, and forgets after a day" do
      20.times { SignInLink.issue!("ann@example.org") }

      post "/sign-in/email", params: { email: "ann@example.org" }
      expect(limited?).to be(true)
      expect(SignInLink.where(email: "ann@example.org").count).to eq(20)

      travel 25.hours do
        post "/sign-in/email", params: { email: "ann@example.org" }
        expect(response).to have_http_status(:see_other)
      end
    end

    it "keeps the address out of the cache keys: only a digest is used (AC-6.3)" do
      post "/sign-in/email", params: { email: "ann@example.org" }
      keys = Rails.cache.instance_variable_get(:@data).keys.map(&:to_s)

      expect(keys).not_to be_empty
      expect(keys.join(" ")).not_to include("ann@example.org")
      expect(keys.join(" ")).not_to include("ann%40example.org")
    end
  end

  it "sends no-store with the 422, 429 and 401 answers too (AC-6.5)" do
    post "/sign-in/email", params: { email: "nope" }
    expect([ response.status, response.headers["Cache-Control"] ]).to match([ 422, /no-store/ ])

    post "/sign-in/code", params: { sign_in_code: "12345678" }
    expect([ response.status, response.headers["Cache-Control"] ]).to match([ 422, /no-store/ ])

    post "/account/passkeys/options", as: :json
    expect([ response.status, response.headers["Cache-Control"] ]).to match([ 401, /no-store/ ])

    10.times { post "/sign-in/email", params: { email: "person@example.org" } }
    post "/sign-in/email", params: { email: "person@example.org" }
    expect([ response.status, response.headers["Cache-Control"] ]).to match([ 429, /no-store/ ])
  end

  it "sends no-store with the request, the check page and the confirmation page (AC-6.5)" do
    post "/sign-in/email", params: { email: "ann@example.org" }
    expect(response.headers["Cache-Control"]).to include("no-store")
    get "/sign-in/check"
    expect(response.headers["Cache-Control"]).to include("no-store")
    get "/sign-in/link", params: { token: "x" }
    expect(response.headers["Cache-Control"]).to include("no-store")
  end
end

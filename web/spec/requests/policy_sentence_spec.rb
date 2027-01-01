require "rails_helper"

# The sentence where a person signs in or joins (docs/behavior/about-and-self-hosting.md, "The operator's privacy policy and terms").
RSpec.describe "The policy sentence", type: :request do
  let(:privacy) { "https://example.org/privacy" }
  let(:terms) { "https://example.org/terms" }
  let(:both) { { "TRUCEBEARER_PRIVACY_URL" => privacy, "TRUCEBEARER_TERMS_URL" => terms } }
  let(:privacy_only) { { "TRUCEBEARER_PRIVACY_URL" => privacy } }
  let(:terms_only) { { "TRUCEBEARER_TERMS_URL" => terms } }
  let(:shell) { { "User-Agent" => "Hotwire Native iOS; Turbo Native iOS; bridge-components: []" } }

  def document(path, headers: {})
    get path, headers: headers
    Nokogiri::HTML5(response.body)
  end

  def parsed = Nokogiri::HTML5(response.body)

  def main_text(page) = page.at_css("main").text.squish

  # Position of the first element that matches, in the order the page holds them.
  def position(page, selector)
    node = page.at_css(selector) or raise "no #{selector}"
    page.at_css("main").css("*").to_a.index(node)
  end

  def sentence(page) = page.css("main p.text-muted").find { |p| p.text.match?(/agree|this server's privacy/) }

  def expect_links(page, hrefs)
    links = sentence(page).css("a")
    expect(links.map { |a| [ a.text, a["href"] ] }).to eq(hrefs)
    links.each { |a| expect([ a["rel"], a["target"] ]).to eq([ "noreferrer", nil ]) }
  end

  def footer_hrefs(page) = page.css("footer.app-footer a").map { |a| a["href"] }

  def full_game
    game = create_game.game
    (RulesEngine.powers.map { |p| p.id.to_s } - [ "england" ]).each { |power| game.take_seat!(power) }
    game
  end

  describe "on the sign-in page" do
    it "says both when both are set" do
      with_env(both) do
        page = document("/sign-in")
        expect(sentence(page).text.squish).to eq("By signing in you agree to the terms of service. Read this server's privacy policy.")
        expect_links(page, [ [ "terms of service", terms ], [ "privacy policy", privacy ] ])
      end
    end

    it "says only the agreement when only the terms are set" do
      with_env(terms_only) do
        page = document("/sign-in")
        expect(sentence(page).text.squish).to eq("By signing in you agree to the terms of service.")
        expect_links(page, [ [ "terms of service", terms ] ])
      end
    end

    it "says nothing about agreeing when only the privacy policy is set" do
      with_env(privacy_only) do
        page = document("/sign-in")
        expect(sentence(page).text.squish).to eq("Read this server's privacy policy.")
        expect_links(page, [ [ "privacy policy", privacy ] ])
        expect(main_text(page)).not_to include("agree")
      end
    end

    it "says nothing when neither is set" do
      page = document("/sign-in")
      expect(main_text(page)).not_to match(/agree|this server's privacy/)
    end

    it "stands before the passkey button and the email form" do
      with_env(both) do
        page = document("/sign-in")
        line = position(page, "main p.text-muted")
        expect(line).to be < position(page, "[data-controller=passkey]")
        expect(line).to be < position(page, "form")
      end
    end

    it "stands after the passkey sentence and before the form in a shell that is offered no passkeys" do
      with_env(both) do
        page = document("/sign-in", headers: shell)
        texts = page.css("main p").map { |p| p.text.squish }
        elsewhere = texts.index { |t| t.include?("Passkeys work in your browser") }
        agreement = texts.index { |t| t.start_with?("By signing in") }
        expect(elsewhere).to be < agreement
        expect(position(page, "main p.text-muted")).to be < position(page, "form")
      end
    end

    it "stays on a refused email address in a shell that is offered no passkeys" do
      with_env(both) do
        post "/sign-in/email", params: { email: "not an address" }, headers: shell
        expect(response).to have_http_status(:unprocessable_content)
        expect(main_text(parsed)).to include("Passkeys work in your browser")
        expect(sentence(parsed)).to be_present
      end
    end

    it "stays on a refused email address" do
      with_env(both) do
        post "/sign-in/email", params: { email: "not an address" }
        expect(response).to have_http_status(:unprocessable_content)
        expect(sentence(parsed)).to be_present
      end
    end
  end

  describe "on the page an emailed link opens" do
    # The link the sign_in:link task prints: no code, and no visit to the sign-in page first.
    def link_path
      _row, token, _code = SignInLink.issue!("ann@example.org", with_code: false)
      "/sign-in/link?token=#{ERB::Util.url_encode(token)}"
    end

    it "stands above the button that signs in, with 'signing in'" do
      path = link_path
      with_env(both) do
        page = document(path)
        expect(sentence(page).text.squish).to eq("By signing in you agree to the terms of service. Read this server's privacy policy.")
        expect(position(page, "main p.text-muted")).to be < position(page, "form button")
      end
    end

    it "says nothing when neither is set" do
      expect(main_text(document(link_path))).not_to match(/agree|this server's privacy/)
    end

    it "stands beside the warning where the link was not asked for" do
      _row, token, _code = SignInLink.issue!("ann@example.org")
      with_env(both) do
        page = document("/sign-in/link?token=#{ERB::Util.url_encode(token)}")
        expect(page.at_css("main .banner--warning")).to be_present
        expect(sentence(page)).to be_present
      end
    end
  end

  describe "on Pick a power" do
    let(:game) { create_game.game }

    it "stands above the tiles, with 'joining'" do
      path = "/join/#{game.join_code}"
      with_env(both) do
        page = document(path)
        expect(sentence(page).text.squish).to eq("By joining you agree to the terms of service. Read this server's privacy policy.")
        expect_links(page, [ [ "terms of service", terms ], [ "privacy policy", privacy ] ])
        expect(position(page, "main p.text-muted")).to be < position(page, ".power-tiles")
      end
    end

    it "says nothing when neither is set" do
      expect(main_text(document("/join/#{game.join_code}"))).not_to match(/agree|this server's privacy/)
    end

    it "has no sentence when every seat is taken, and the footer still links" do
      path = "/join/#{full_game.join_code}"
      with_env(both) do
        page = document(path)
        expect(main_text(page)).to include("Every seat is taken.")
        expect(main_text(page)).not_to match(/agree|this server's privacy/)
        expect(page.css("main a[href^='https://example.org']")).to be_empty
        expect(footer_hrefs(page)).to include(privacy, terms)
      end
    end

    it "has no sentence on a refused submit once every seat is taken" do
      taken = full_game
      with_env(both) do
        post "/join/#{taken.join_code}/seat", params: { power: "france" }
        expect(response).to have_http_status(:unprocessable_content)
        expect(main_text(parsed)).not_to match(/agree|this server's privacy/)
      end
    end

    it "stays on a power taken while another is free" do
      path = "/join/#{game.join_code}"
      game.take_seat!("france")
      with_env(both) do
        post "#{path}/seat", params: { power: "france" }
        expect(response).to have_http_status(:unprocessable_content)
        expect(sentence(parsed)).to be_present
      end
    end
  end

  describe "the other pages" do
    it "links only in the footer of the code-entry page and of Check your email" do
      with_env(both) do
        page = document("/join")
        expect(page.css("main a[href^='https://example.org']")).to be_empty
        expect(footer_hrefs(page)).to include(privacy, terms)

        post "/sign-in/email", params: { email: "ann@example.org" }
        follow_redirect!
        page = parsed
        expect(page.at_css("h1").text).to eq("Check your email")
        expect(page.css("main a[href^='https://example.org']")).to be_empty
        expect(footer_hrefs(page)).to include(privacy, terms)
      end
    end
  end
end

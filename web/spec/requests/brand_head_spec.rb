require "rails_helper"
require_relative "../support/brand_icons"

# Spec 052 Stories 1 and 4 (and 5 for the static pages): the head links the brand icons, the manifest and the theme color on every page the layout draws.
RSpec.describe "The brand head", type: :request do
  around { |example| with_passphrase { example.run } }

  def expect_brand_head(response, label)
    head = Nokogiri::HTML5(response.body).at_css("head")
    links = BrandIcons.links(head)

    [ BrandIcons::ICO_LINK, BrandIcons::SVG_LINK, BrandIcons::APPLE_LINK, BrandIcons::MANIFEST_LINK ].each do |link|
      expect(links.count(link)).to eq(1), "#{label}: #{link.compact.inspect} appears #{links.count(link)} times"
    end
    expect(head.css("meta[name=theme-color]").map { |meta| meta["content"] }).to eq([ BrandIcons::THEME ]), "#{label}: theme-color"
    expect(links.select { |link| link[1] == "/icon.png" }).to be_empty, "#{label}: a link still points at /icon.png"
    expect(head.css("link[rel=icon][type='image/png']")).to be_empty, "#{label}: a png icon link"
    expect(head.at_css("meta[name=apple-mobile-web-app-capable]")).to be_nil, "#{label}: apple-mobile-web-app-capable"
    expect(head.at_css("meta[name=application-name]")["content"]).to eq("Trucebearer")
    expect(head.at_css("meta[name=mobile-web-app-capable]")).not_to be_nil
  end

  it "links the icons, the manifest and the theme color on the home page, and drops the old links (AC-1.1, AC-1.2, AC-1.6)" do
    get "/"
    expect(response).to have_http_status(:ok)
    expect_brand_head(response, "/")
  end

  it "registers no service worker (AC-1.5)" do
    get "/"
    expect(response.body).not_to match(/serviceWorker|service-worker/)
  end

  it "is on the forms, the About page and the style guide (AC-4.1)" do
    %w[/ /games/new /join /about /styleguide].each do |path|
      get path
      expect_brand_head(response, path)
    end
  end

  it "is on the 403 that POST /games gives when games are turned off (AC-4.2)" do
    original = ENV["TRUCEBEARER_PASSPHRASE"]
    ENV["TRUCEBEARER_PASSPHRASE"] = nil
    post "/games", params: { passphrase: "anything", power: "england" }

    expect(response).to have_http_status(:forbidden)
    expect_brand_head(response, "the 403")
  ensure
    ENV["TRUCEBEARER_PASSPHRASE"] = original
  end

  it "is on the stranger 404 page (AC-4.3)" do
    created = create_game
    open_session.tap do |session|
      session.get "/games/#{created.game.public_id}"
      expect(session.response).to have_http_status(:not_found)
      expect_brand_head(session.response, "the stranger page")
    end
  end

  it "is on the too-many-tries page (AC-4.5)" do
    address = { "REMOTE_ADDR" => "203.0.113.52" }
    10.times { post "/games", params: { passphrase: "wrong", power: "england" }, headers: address }
    post "/games", params: { passphrase: "wrong", power: "england" }, headers: address

    expect(response).to have_http_status(:too_many_requests)
    expect_brand_head(response, "the too-many page")
  end

  it "is on a seat page, the host page and every swept page the layout draws, at least twelve (AC-4.4)" do
    created = create_game
    game = created.game
    context = SecrecyRoutes::Context.new(id: game.public_id, code: game.join_code, host_token: created.host_token, france_token: "unused")
    checked = 0

    SecrecyRoutes.sweeps(context).each do |label, sweep|
      created.session.get sweep[:path]
      next unless created.session.response.body.include?('<body class="app">')

      expect_brand_head(created.session.response, "#{label} #{sweep[:path]}")
      checked += 1
    end

    expect(checked).to be >= 12
  end

  it "has exactly the layouts the head edit covers (AC-4.6)" do
    layouts = Dir.children(Rails.root.join("app/views/layouts")).sort
    expect(layouts).to eq(%w[application.html.erb mailer.html.erb mailer.text.erb])
  end
end

RSpec.describe "The static error pages (spec 052 Story 5)" do
  %w[400.html 404.html 406-unsupported-browser.html 422.html 500.html].each do |name|
    it "links the two favicons in #{name} and nothing else of the brand head (AC-5.1, AC-5.2)" do
      head = Nokogiri::HTML5(File.read(Rails.root.join("public", name))).at_css("head")

      expect(BrandIcons.links(head)).to eq([ BrandIcons::ICO_LINK, BrandIcons::SVG_LINK ])
      expect(head.css("link[rel=manifest], link[rel=apple-touch-icon], meta[name=theme-color]")).to be_empty
      expect(head.at_css("style")).not_to be_nil
      expect(head.at_css("meta[name=robots]")).not_to be_nil
    end
  end
end

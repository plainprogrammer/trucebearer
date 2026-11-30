require "rails_helper"
require "json"
require_relative "../support/brand_icons"

# Spec 052 Story 3 and AC-1.4: the manifest is served from one route and the service worker has none.
RSpec.describe "The manifest routes", type: :request do
  it "names a manifest route and no service-worker route (AC-1.4)" do
    names = Rails.application.routes.routes.map(&:name).compact
    targets = Rails.application.routes.routes.map { |route| route.defaults.values_at(:controller, :action).join("#") }

    expect(names).to include("pwa_manifest")
    expect(names).not_to include("pwa_service_worker")
    expect(targets).not_to include("rails/pwa#service_worker")
  end

  it "recognizes /manifest.json and nothing without the extension, and no service worker (AC-3.7)" do
    expect(Rails.application.routes.recognize_path("/manifest.json")).to include(controller: "rails/pwa", action: "manifest")
    %w[/manifest /service-worker /service-worker.js].each do |path|
      expect { Rails.application.routes.recognize_path(path) }.to raise_error(ActionController::RoutingError), path
      get path
      expect(response).to have_http_status(:not_found), path
    end
  end
end

RSpec.describe "The manifest", type: :request do
  public_dir = File.expand_path("../../public", __dir__)
  brand = JSON.parse(File.read(File.expand_path("../../../assets/brand/rails/manifest-icons.json", __dir__)))
  tokens = File.read(File.expand_path("../../../assets/brand/tokens/colors.css", __dir__))
  let(:manifest) { get("/manifest.json") && JSON.parse(response.body) }

  it "carries the app's name, identity, start, scope, display and language (AC-3.1)" do
    expect(manifest).to include("name" => "Trucebearer", "short_name" => "Trucebearer", "id" => "/", "start_url" => "/",
                                "scope" => "/", "display" => "minimal-ui", "lang" => "en")
    expect(manifest["description"]).to eq("Enter your secret orders on your phone and have each turn adjudicated, around a physical board.")
    expect(response).to have_http_status(:ok)
  end

  it "lists the brand package's icons, entry for entry, all present in public/ (AC-3.2)" do
    expect(manifest["icons"]).to eq(brand["icons"])
    manifest["icons"].each { |icon| expect(File).to exist(File.join(public_dir, icon["src"])), icon["src"] }
  end

  it "declares the size each PNG really has (AC-3.3)" do
    manifest["icons"].each { |icon| expect(BrandIcons.png_size(File.join(public_dir, icon["src"]))).to eq(icon["sizes"]), icon["src"] }
  end

  it "uses the package's colors, the layout's theme-color and the Iron token, and no other (AC-3.4)" do
    iron = tokens[/--tb-iron:\s*(#\h{6})/, 1]
    get "/"
    theme = Nokogiri::HTML5(response.body).at_css("meta[name=theme-color]")["content"]

    expect([ manifest["theme_color"], manifest["background_color"], brand["theme_color"], brand["background_color"], theme ].map(&:downcase).uniq)
      .to eq([ iron.downcase ])
  end

  it "has no placeholder color and none of the fields D4 leaves out (AC-3.5)" do
    expect(manifest.values.grep(String)).not_to include("red")
    expect(manifest.keys & %w[orientation shortcuts screenshots related_applications]).to be_empty
  end

  it "sets no cookie and is the same with or without the game cookies (AC-3.6)" do
    get "/manifest.json"
    plain = [ response.status, response.body, response.headers["Set-Cookie"] ]
    cookies["host_abc"] = "1"
    cookies["seat_abc"] = "2"
    cookies["step_in_abc"] = "3"
    get "/manifest.json"

    expect(plain.last).to be_nil
    expect(response.headers["Set-Cookie"]).to be_nil
    expect([ response.status, response.body ]).to eq(plain.first(2))
  end
end

require "rails_helper"
require_relative "../support/brand_icons"

# Spec 052 AC-1.3 and AC-2.5: every URL the head links is answered, and the seven files are served as the files they are.
RSpec.describe "The brand files, served", type: :request do
  public_dir = File.expand_path("../../public", __dir__)

  BrandIcons::NAMES.each do |name|
    it "serves /#{name} as an image with the file's own bytes (AC-2.5)" do
      get "/#{name}"

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to start_with("image/")
      expect(response.body.b).to eq(File.binread(File.join(public_dir, name)))
    end
  end

  it "answers 200 to every icon, apple-touch and manifest href of the layout's head (AC-1.3)" do
    get "/"
    hrefs = Nokogiri::HTML5(response.body).css("head link").filter_map { |link| link["href"] if link["rel"].match?(/icon|manifest/) }

    expect(hrefs.sort).to eq(%w[/apple-touch-icon.png /favicon.ico /icon.svg /manifest.json])
    hrefs.each do |href|
      get href
      expect(response).to have_http_status(:ok), href
    end
  end
end

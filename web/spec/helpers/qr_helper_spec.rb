require "rails_helper"

RSpec.describe QrHelper, type: :helper do
  let(:url) { "https://play.example.org/join/ABCDEF" }
  let(:label) { "QR code to join the game" }
  let(:svg) { helper.qr_code_svg(url, label) }

  it "is one inline svg with a name, no color, no style and no prolog" do
    expect(svg).to start_with("<svg")
    expect(svg).to include('role="img"').and include(%(aria-label="#{label}"))
    expect(svg).not_to include("fill=")
    expect(svg).not_to include("style=")
    expect(svg).not_to include("<?xml")
    expect(svg.scan("<path").size).to eq(1)
  end

  it "cannot be broken out of by a label with quotes and angle brackets" do
    text = %(say "hi" <script>alert(1)</script> & more)
    root = Nokogiri::XML(helper.qr_code_svg(url, text)).root

    expect(root.name).to eq("svg")
    expect(root["aria-label"]).to eq(text)
    plain = Nokogiri::XML(svg).root
    expect(root.attribute_nodes.map(&:name)).to eq(plain.attribute_nodes.map(&:name))
    expect(root.element_children.map(&:name)).to eq(%w[path])
  end

  it "carries a four-module quiet zone in its view box" do
    side = RQRCode::QRCode.new(url, level: :m).modules.size + 8

    expect(svg).to match(/viewBox="0 0 #{side} #{side}"/)
  end

  it "encodes the URL: the same URL gives the same drawing and another URL a different one" do
    expect(helper.qr_code_svg(url, label)).to eq(svg)
    expect(helper.qr_code_svg("https://play.example.org/join/GHJKMN", label)).not_to eq(svg)
  end

  it "shows no code and logs when the gem cannot make one (error table)" do
    allow(RQRCode::QRCode).to receive(:new).and_raise(RQRCodeCore::QRCodeRunTimeError, "too long")
    allow(Rails.logger).to receive(:error)

    expect(helper.qr_code_svg(url, label)).to be_nil
    expect(Rails.logger).to have_received(:error).with(/QR code could not be made/)
  end

  # The suite makes each distinct code once (spec/support/qr_code_cache.rb): the sweep of the secrecy spec renders the same
  # join link and the same style guide codes thousands of times, and a code is a pure function of its text and level.
  describe "the suite's cache of made codes" do
    it "makes the same code once for the same text and level, and another for other text or level" do
      first = RQRCode::QRCode.new(url, level: :m)

      expect(RQRCode::QRCode.new(url, level: :m)).to equal(first)
      expect(RQRCode::QRCode.new(url, level: :h)).not_to equal(first)
      expect(RQRCode::QRCode.new("#{url}x", level: :m)).not_to equal(first)
    end

    it "draws what an uncached gem draws" do
      cached_code = RQRCode::QRCode.new(url, level: :m)
      uncached_code = QrCodeCache.without { RQRCode::QRCode.new(url, level: :m) }

      expect(uncached_code).not_to equal(cached_code) # the switch really makes the gem work again
      expect(cached_code.as_svg(offset: 4, use_path: true)).to eq(uncached_code.as_svg(offset: 4, use_path: true))
    end

    it "caches nothing when the gem refuses, so every try refuses again" do
      too_long = "x" * 5000

      2.times { expect { RQRCode::QRCode.new(too_long, level: :m) }.to raise_error(RQRCodeCore::QRCodeRunTimeError) }
    end
  end

  describe "#qr_card" do
    it "holds the code, the caption and the link as text" do
      html = Nokogiri::HTML5.fragment(helper.qr_card(url, label: label, caption: "Caption"))

      expect(html.at_css(".qr-card svg[role=img]")).to be_present
      expect(html.at_css(".qr-card__caption").text).to eq("Caption")
      expect(html.at_css(".qr-card__link").text).to eq(url)
    end

    it "leaves out the caption slot when there is none" do
      html = Nokogiri::HTML5.fragment(helper.qr_card(url, label: label))

      expect(html.at_css(".qr-card__caption")).to be_nil
    end
  end
end

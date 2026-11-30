require "rails_helper"

RSpec.describe GlyphHelper, type: :helper do
  names = %w[succeeded bounced cut dislodged submitted not_submitted absent info warning error back chevron host history]

  def svg_of(html) = Nokogiri::HTML5.fragment(html).at_css("svg")

  describe "#glyph" do
    names.each do |name|
      [ name.to_sym, name ].each do |given|
        it "draws #{given.inspect} as one decorative inline svg (AC-2.1)" do
          fragment = Nokogiri::HTML5.fragment(helper.glyph(given))
          svg = fragment.at_css("svg")

          expect(fragment.children.size).to eq(1)
          expect(svg["class"].split).to include("glyph", "glyph--#{name.tr('_', '-')}")
          expect(svg["aria-hidden"]).to eq("true")
          expect(svg["role"]).to be_nil
          expect(svg["aria-label"]).to be_nil
        end
      end
    end

    it "is decorative by default and says so when asked (AC-2.1)" do
      expect(helper.glyph(:info)).to eq(helper.glyph(:info, decorative: true))
    end

    [ "unknown", "check", "", nil, :nope, 3 ].each do |bad|
      it "raises ArgumentError for #{bad.inspect} (AC-2.2)" do
        expect { helper.glyph(bad) }.to raise_error(ArgumentError, /\Aunknown glyph/)
      end
    end

    it "gives a glyph that is not decorative a role and its label (AC-2.3)" do
      svg = svg_of(helper.glyph(:info, decorative: false, label: "Information"))

      expect(svg["role"]).to eq("img")
      expect(svg["aria-label"]).to eq("Information")
      expect(svg["aria-hidden"]).to be_nil
    end

    [ {}, { label: nil }, { label: "" }, { label: "  " } ].each do |extra|
      it "raises ArgumentError for decorative: false with #{extra.inspect} (AC-2.4)" do
        expect { helper.glyph(:info, decorative: false, **extra) }.to raise_error(ArgumentError)
      end
    end

    it "raises ArgumentError for a label on a decorative glyph (AC-2.5)" do
      expect { helper.glyph(:info, label: "Information") }.to raise_error(ArgumentError)
      expect { helper.glyph(:info, decorative: true, label: "Information") }.to raise_error(ArgumentError)
    end

    it "escapes a label, so it is never markup (AC-2.6)" do
      html = helper.glyph(:info, decorative: false, label: %(<b>"&))
      fragment = Nokogiri::HTML5.fragment(html)

      expect(fragment.children.size).to eq(1)
      expect(fragment.at_css("b")).to be_nil
      expect(fragment.at_css("svg")["aria-label"]).to eq(%(<b>"&))
      expect(html).not_to include("<b>")
    end

    names.each do |name|
      it "leaves no comment, text, id, title, image or url() in #{name} (AC-2.7)" do
        html = helper.glyph(name)
        doc = Nokogiri::XML(html)

        expect(doc.xpath("//comment()")).to be_empty
        expect(doc.xpath("//text()")).to be_empty # not even whitespace
        expect(doc.xpath("//@id")).to be_empty
        expect(doc.xpath("//*[local-name()='title']")).to be_empty
        expect(html).not_to include("<img")
        expect(html).not_to include("url(")
      end
    end

    it "writes no self-closing tag, so the markup is the same text after an HTML parse and write (spec 082 D5; the seat list's helper spec compares them)" do
      names.each do |name|
        html = helper.glyph(name)

        expect(html).not_to include("/>")
        expect(Nokogiri::HTML5.fragment(html).to_html).to eq(html)
      end
    end

    it "reads no file when it draws (AC-2.8)" do
      helper # the view is set up before the stubs, which would catch its own reads
      allow(File).to receive(:read).and_raise("read per call")
      allow(File).to receive(:open).and_raise("open per call")
      allow(File).to receive(:binread).and_raise("binread per call")
      allow_any_instance_of(Pathname).to receive(:read).and_raise("read per call")

      names.each { |name| expect { helper.glyph(name) }.not_to raise_error }
    end
  end
end

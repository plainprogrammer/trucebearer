require "rails_helper"

# Spec 082 Stories 3 to 5: the glyph before the word, in the one writer of each component, adding no text and no input.
RSpec.describe "Glyphs in the partials", type: :view do
  def drawn(partial, **locals) = Nokogiri::HTML5.fragment(render(partial: partial, locals: locals))
  def glyph_of(node) = node.element_children.first

  describe "results/_outcome_tag" do
    { "succeeded" => "Succeeded", "bounced" => "Bounced", "cut" => "Support cut", "dislodged" => "Dislodged" }.each do |kind, word|
      it "puts the #{kind} glyph before #{word.inspect}, with nothing between (AC-3.1, AC-3.3)" do
        tag = drawn("results/outcome_tag", kind: kind).at_css(".outcome-tag")

        expect(tag.children.map(&:name)).to eq([ "svg", "text" ])
        expect(glyph_of(tag)["class"].split).to include("glyph--#{kind}")
        expect(glyph_of(tag)["aria-hidden"]).to eq("true")
        expect(tag.text).to eq(word)
      end
    end

    %w[no_route held given unmatched disrupted void disbanded ignored].each do |kind|
      it "shows #{kind} as its word alone (AC-3.2)" do
        tag = drawn("results/outcome_tag", kind: kind).at_css(".outcome-tag")

        expect(tag.element_children).to be_empty
        expect(tag.text).to eq(OutcomeHelper::OUTCOME_WORDS.fetch(kind))
      end
    end

    it "draws the same markup for the same kind every time (AC-5.1)" do
      expect(render(partial: "results/outcome_tag", locals: { kind: "bounced" })).to eq(render(partial: "results/outcome_tag", locals: { kind: "bounced" }))
    end
  end

  describe "results/_row" do
    it "draws the Dislodged glyph, then the result's own glyph, in the existing order (AC-3.5)" do
      order = { "format" => 1, "type" => "move", "power" => "england", "at" => "lvp", "destination" => { "province" => "yor", "coast" => nil } }
      row = PhaseResults::Row.new(order: order, power: "england", province: "lvp", unit: PhaseResults::UnitRef.new(type: :army),
                                  result: "bounced", submitted: true, dislodged: true)
      tags = drawn("results/row", row: row).css(".outcome-tag")

      expect(tags.map(&:text)).to eq([ "Dislodged", "Bounced" ])
      expect(tags.map { |tag| glyph_of(tag)["class"].split.last }).to eq([ "glyph--dislodged", "glyph--bounced" ])
    end
  end

  describe "shared/_seat_status" do
    let(:statuses) do
      %w[austria england france germany italy russia turkey].map { |power| Phase::Status.new(power: power, submitted: %w[england france].include?(power)) }
    end
    let(:rows) { drawn("shared/seat_status", statuses: statuses).css("li.seat-status__row") }

    it "puts the glyph of the state before its word, inside .seat-status__state (AC-4.1)" do
      expect(rows.size).to eq(7)
      rows.each do |row|
        submitted = %w[england france].include?(row["data-power"])
        state = row.at_css(".seat-status__state")

        expect(row.element_children.size).to eq(2) # the badge and the state, as before
        expect(state.children.map(&:name)).to eq([ "svg", "text" ])
        expect(state.element_children.first["class"].split).to include(submitted ? "glyph--submitted" : "glyph--not-submitted")
        expect(state.text).to eq(submitted ? "Submitted" : "Not submitted")
      end
    end

    it "draws, byte for byte, the glyph the helper draws for the state, whatever else differs (AC-5.2)" do
      html = render(partial: "shared/seat_status", locals: { statuses: statuses })

      expect(html.scan(ApplicationController.helpers.glyph(:submitted)).size).to eq(2)
      expect(html.scan(ApplicationController.helpers.glyph(:not_submitted)).size).to eq(5)
    end

    it "draws \"Nothing to do\" as its word alone, with no glyph, whether or not the power submitted (spec 046 D7)" do
      idle = [ Phase::Status.new(power: "austria", submitted: false, idle: true), Phase::Status.new(power: "england", submitted: true, idle: true) ]
      html = render(partial: "shared/seat_status", locals: { statuses: idle })
      states = Nokogiri::HTML5.fragment(html).css(".seat-status__state")

      expect(states.map(&:text)).to eq([ "Nothing to do", "Nothing to do" ])
      states.each { |state| expect(state.children.map(&:name)).to eq([ "text" ]) }
      expect(html).not_to include("<svg")
    end

    it "never draws the absent glyph (AC-4.3)" do
      expect(render(partial: "shared/seat_status", locals: { statuses: statuses })).not_to include("glyph--absent")
    end
  end

  describe "shared/_banner" do
    { "info" => [ "info", "status", "" ], "warning" => [ "warning", "alert", "Warning: " ], "danger" => [ "error", "alert", "Error: " ] }.each do |kind, (glyph, role, lead)|
      it "puts the #{glyph} glyph before the words of a #{kind} banner and keeps its role and lead word (AC-4.4, AC-4.5)" do
        banner = drawn("shared/banner", kind: kind, text: "One sentence.", marker: "sample").at_css("p.banner")

        expect(banner["class"]).to eq("banner banner--#{kind}")
        expect(banner["role"]).to eq(role)
        expect(banner.key?("data-sample")).to be(true)
        expect(banner.children.map(&:name)).to eq([ "svg", "text" ])
        expect(glyph_of(banner)["class"].split).to include("glyph--#{glyph}")
        expect(banner.text).to eq("#{lead}One sentence.")
      end
    end

    it "raises for a kind it has no glyph for (AC-4.6)" do
      expect { render(partial: "shared/banner", locals: { kind: "notice", text: "x" }) }.to raise_error(ActionView::Template::Error, /notice/)
    end
  end

  it "calls glyph with absent nowhere outside the style guide's views (AC-4.3)" do
    files = Dir.glob(Rails.root.join("{app,lib,config}/**/*.{erb,rb}")).reject { |path| path.include?("app/views/styleguide/") }
    hits = files.select { |path| File.read(path).match?(/\bglyph[\s(]+:?["']?absent\b/) }

    expect(hits).to be_empty, hits.join(", ")
  end
end

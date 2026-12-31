require "rails_helper"

# To 5: the glyph before the word, in the one writer of each component, adding no text and no input.
RSpec.describe "Glyphs in the partials", type: :view do
  def drawn(partial, **locals) = Nokogiri::HTML5.fragment(render(partial: partial, locals: locals))
  def glyph_of(node) = node.element_children.first

  describe "results/_outcome_tag" do
    { "succeeded" => "Succeeded", "bounced" => "Bounced", "cut" => "Support cut", "dislodged" => "Dislodged" }.each do |kind, word|
      it "puts the #{kind} glyph before #{word.inspect}, with nothing between" do
        tag = drawn("results/outcome_tag", kind: kind).at_css(".outcome-tag")

        expect(tag.children.map(&:name)).to eq([ "svg", "text" ])
        expect(glyph_of(tag)["class"].split).to include("glyph--#{kind}")
        expect(glyph_of(tag)["aria-hidden"]).to eq("true")
        expect(tag.text).to eq(word)
      end
    end

    %w[no_route held given unmatched disrupted void disbanded ignored].each do |kind|
      it "shows #{kind} as its word alone" do
        tag = drawn("results/outcome_tag", kind: kind).at_css(".outcome-tag")

        expect(tag.element_children).to be_empty
        expect(tag.text).to eq(OutcomeHelper::OUTCOME_WORDS.fetch(kind))
      end
    end

    it "draws the same markup for the same kind every time" do
      expect(render(partial: "results/outcome_tag", locals: { kind: "bounced" })).to eq(render(partial: "results/outcome_tag", locals: { kind: "bounced" }))
    end
  end

  describe "results/_row" do
    it "draws the Dislodged glyph, then the result's own glyph, in the existing order" do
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

    it "puts the glyph of the state before its word, inside .seat-status__state" do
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

    it "draws, byte for byte, the glyph the helper draws for the state, whatever else differs" do
      html = render(partial: "shared/seat_status", locals: { statuses: statuses })

      expect(html.scan(ApplicationController.helpers.glyph(:submitted)).size).to eq(2)
      expect(html.scan(ApplicationController.helpers.glyph(:not_submitted)).size).to eq(5)
    end

    it "draws \"Nothing to do\" as its word alone, with no glyph, whether or not the power submitted" do
      idle = [ Phase::Status.new(power: "austria", submitted: false, idle: true), Phase::Status.new(power: "england", submitted: true, idle: true) ]
      html = render(partial: "shared/seat_status", locals: { statuses: idle })
      states = Nokogiri::HTML5.fragment(html).css(".seat-status__state")

      expect(states.map(&:text)).to eq([ "Nothing to do", "Nothing to do" ])
      states.each { |state| expect(state.children.map(&:name)).to eq([ "text" ]) }
      expect(html).not_to include("<svg")
    end

    it "draws no absent glyph for a status that is not absent" do
      expect(render(partial: "shared/seat_status", locals: { statuses: statuses })).not_to include("glyph--absent")
    end

    it "draws the absent glyph, byte for byte, before the word Absent, with the class of the state, for a status with absent: true" do
      absent = [ Phase::Status.new(power: "austria", submitted: false, absent: true), Phase::Status.new(power: "england", submitted: true, absent: true),
                 Phase::Status.new(power: "france", submitted: false, idle: true, absent: true), Phase::Status.new(power: "germany", submitted: false) ]
      html = render(partial: "shared/seat_status", locals: { statuses: absent })
      states = Nokogiri::HTML5.fragment(html).css(".seat-status__state")

      expect(states.map(&:text)).to eq([ "Absent", "Submitted", "Nothing to do", "Not submitted" ])
      expect(states.first["class"]).to eq("seat-status__state seat-status__absent")
      expect(states.first.children.map(&:name)).to eq([ "svg", "text" ])
      expect(html.scan(ApplicationController.helpers.glyph(:absent)).size).to eq(1)
      expect(html.scan("seat-status__absent").size).to eq(1)
    end

    it "draws the same glyph and class before the words Not joined, for an absent status in the first turn" do
      html = render(partial: "shared/seat_status", locals: { statuses: [ Phase::Status.new(power: "austria", submitted: false, absent: true, first_turn: true) ] })
      state = Nokogiri::HTML5.fragment(html).at_css(".seat-status__state")

      expect(state.text).to eq("Not joined")
      expect(state["class"]).to eq("seat-status__state seat-status__absent")
      expect(html.scan(ApplicationController.helpers.glyph(:absent)).size).to eq(1)
    end
  end

  describe "shared/_banner" do
    { "info" => [ "info", "status", "" ], "warning" => [ "warning", "alert", "Warning: " ], "danger" => [ "error", "alert", "Error: " ] }.each do |kind, (glyph, role, lead)|
      it "puts the #{glyph} glyph before the words of a #{kind} banner and keeps its role and lead word" do
        banner = drawn("shared/banner", kind: kind, text: "One sentence.", marker: "sample").at_css("p.banner")

        expect(banner["class"]).to eq("banner banner--#{kind}")
        expect(banner["role"]).to eq(role)
        expect(banner.key?("data-sample")).to be(true)
        expect(banner.children.map(&:name)).to eq([ "svg", "text" ])
        expect(glyph_of(banner)["class"].split).to include("glyph--#{glyph}")
        expect(banner.text).to eq("#{lead}One sentence.")
      end
    end

    it "raises for a kind it has no glyph for" do
      expect { render(partial: "shared/banner", locals: { kind: "notice", text: "x" }) }.to raise_error(ActionView::Template::Error, /notice/)
    end
  end

  it "calls glyph with absent nowhere outside the style guide's views" do
    files = Dir.glob(Rails.root.join("{app,lib,config}/**/*.{erb,rb}")).reject { |path| path.include?("app/views/styleguide/") }
    hits = files.select { |path| File.read(path).match?(/\bglyph[\s(]+:?["']?absent\b/) }

    expect(hits).to be_empty, hits.join(", ")
  end

  # The partial holds the name in an array literal (`[ "Absent", :absent ]`), so a scan for `glyph(:absent)` alone would never match it. The
  # glyph helper's own table of names (GLYPH_FILES) is the one place the name is defined, and is not a draw.
  it "names the absent glyph in the views and helpers only in the seat status partial, the style guide and the glyph table" do
    pattern = /:absent\b|"absent"/
    files = Dir.glob(Rails.root.join("app/{views,helpers}/**/*.{erb,rb}")).map { |path| Pathname(path).relative_path_from(Rails.root).to_s }
    hits = files.select { |path| File.read(Rails.root.join(path)).match?(pattern) }

    allowed = [ "app/views/shared/_seat_status.html.erb", "app/helpers/glyph_helper.rb", "app/helpers/styleguide_helper.rb" ]
    expect(hits.reject { |path| allowed.include?(path) || path.start_with?("app/views/styleguide/") }).to be_empty
    expect(hits).to include("app/views/shared/_seat_status.html.erb")
    expect(":absent and \"absent\"").to match(pattern) # control
  end
end

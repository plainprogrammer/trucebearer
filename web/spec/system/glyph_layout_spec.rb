require "rails_helper"

# Spec 082 AC-7.5, AC-7.6: a glyph is as big as its text, adds no height to a tag, takes its text's colour, and causes no sideways scroll.
# A tag's height is compared only among tags that are alone in their row: .result-row__tags is a flex container whose items stretch, so a
# tag beside a taller one would borrow its height. The player group and the reading group are compared separately.
RSpec.describe "Glyph layout", type: :system do
  [ 360, 768 ].each do |width|
    it "sizes, aligns and colours the glyphs of the outcome tags at #{width} pixels wide" do
      with_viewport(width) do
        visit "/styleguide"
        measured = evaluate_script(<<~JS)
          (() => {
            const box = (el) => { const r = el.getBoundingClientRect(); return { width: r.width, height: r.height }; };
            const read = (tag) => {
              const svg = tag.querySelector("svg.glyph");
              return { word: tag.textContent, height: box(tag).height, fontSize: parseFloat(getComputedStyle(tag).fontSize),
                       glyph: svg && box(svg), stroke: svg && getComputedStyle(svg).stroke, color: getComputedStyle(tag).color };
            };
            const alone = (selector) => Array.from(document.querySelectorAll(selector + " .result-row__tags"))
              .filter((tags) => tags.querySelectorAll(".outcome-tag").length === 1).map((tags) => read(tags.querySelector(".outcome-tag")));
            return {
              scroll: document.documentElement.scrollWidth - window.innerWidth,
              all: Array.from(document.querySelectorAll("section[data-component=results] .outcome-tag")).map(read),
              player: alone("section[data-component=results] .result-group:not(.result-group--reading)"),
              reading: alone("section[data-component=results] .result-group--reading")
            };
          })()
        JS

        expect(measured["scroll"]).to be <= 0
        expect(measured["all"].select { |tag| tag["glyph"] }.map { |tag| tag["word"] }).to include("Succeeded", "Bounced", "Support cut", "Dislodged")
        measured["all"].select { |tag| tag["glyph"] }.each do |tag|
          expect(tag["glyph"]["width"]).to be_within(1).of(tag["fontSize"])
          expect(tag["glyph"]["height"]).to be_within(1).of(tag["fontSize"])
          expect(tag["stroke"]).to eq(tag["color"]) # AC-7.6: the stroke is the text colour, danger for Dislodged
        end
        %w[player reading].each do |group|
          with_glyph, without = measured[group].partition { |tag| tag["glyph"] }
          expect(with_glyph).not_to be_empty, "no #{group} row with a single glyph tag"
          expect(without).not_to be_empty, "no #{group} row with a single word-only tag"
          expect(with_glyph.map { |tag| tag["height"] }.max).to be_within(1).of(without.map { |tag| tag["height"] }.max)
        end
      end
    end
  end
end

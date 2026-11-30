require "rails_helper" # it names GlyphHelper

# Spec 082 Story 6: the credit and license of the copies are kept in web/NOTICE, and the design system describes the glyphs.
RSpec.describe "The glyphs' notice and documentation" do
  web = File.expand_path("../..", __dir__)
  notice = File.read(File.join(web, "NOTICE")).gsub("(C)", "©").split.join(" ")
  doc = File.read(File.join(web, "docs/design-system.md"))

  it "has a Glyphs section that names the source, the release, the holder, the license and the files (AC-6.1)" do
    section = notice[/Glyphs ---+ (.*?) (?=Trucebearer is an independent)/m, 1].to_s
    [ "Tabler Icons", "https://github.com/tabler/tabler-icons", "v3.53.0", "© 2020-2026 Paweł Kuna", "MIT License",
      "app/assets/images/glyphs/LICENSE", "SOURCE.txt", "unmodified" ].each { |text| expect(section).to include(text) }
    GlyphHelper::GLYPH_FILES.values.uniq.each { |file| expect(section).to include("#{file}.svg") }
    expect(notice).to include("The unit and supply-center drawings inlined by the app are copies") # the earlier sections stay
    expect(notice).to include("The app serves one font, IBM Plex Mono Medium")
    expect(notice.split("Trucebearer is an independent").last).to include("Please support the game") # the disclaimer is still last
  end

  it "describes the glyphs in the design system, in three catalog rows and a section (AC-6.4)" do
    expect(doc).to include("### Glyphs (#82)")
    expect(doc).not_to include("In the playtest these states use words alone")
    section = doc[/### Glyphs \(#82\).*?(?=\n### |\n## |\z)/m]
    [ "v3.53.0", "glyph(name, decorative: true, label: nil)", "shared/_banner", "shared/_seat_status", "results/_outcome_tag", "decision 45" ].each do |text|
      expect(section).to include(text)
    end
    GlyphHelper::GLYPH_FILES.each { |name, file| expect(section).to include("`#{name}`").and(include("#{file}.svg")) }
    { "Banner" => "shared/_banner", "Seat status" => "shared/_seat_status", "Result row" => "results/_outcome_tag" }.each do |row, partial|
      line = doc.lines.find { |l| l.start_with?("| #{row} |") }
      expect(line).to include(partial, "glyph (#82)", "built")
    end
  end
end

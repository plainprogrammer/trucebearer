# The only way to draw a glyph from the interface set (spec 082): fourteen Tabler Icons drawings (MIT), copied unchanged into
# app/assets/images/glyphs/ (see SOURCE.txt there). The game's own icons are never taken from a set; unit_icon and
# supply_center_icon draw those. The files are read once, when this module loads, as IconHelper reads its drawings.
module GlyphHelper
  GLYPH_DIR = Rails.root.join("app/assets/images/glyphs").freeze
  # Glyph name => the Tabler file it is drawn from (icons/outline/<file>.svg at the release in SOURCE.txt).
  GLYPH_FILES = {
    "succeeded" => "check", "bounced" => "arrow-bounce", "cut" => "scissors", "dislodged" => "door-exit",
    "submitted" => "circle-check", "not_submitted" => "circle-dashed", "absent" => "user-off",
    "info" => "info-circle", "warning" => "alert-triangle", "error" => "alert-octagon",
    "back" => "arrow-left", "chevron" => "chevron-right", "host" => "crown", "history" => "history"
  }.freeze
  GLYPH_SOURCES = GLYPH_FILES.transform_values { |file| GLYPH_DIR.join("#{file}.svg").read.freeze }.freeze

  # A symbol or a string. Decorative (the default) hides the drawing from assistive technology: it sits beside its word.
  # decorative: false needs a label, and a label needs decorative: false. Nothing falls back: a wrong name or a wrong
  # combination is a coding error.
  def glyph(name, decorative: true, label: nil)
    key = name.to_s
    raise ArgumentError, "unknown glyph: #{name.inspect}" unless GLYPH_FILES.key?(key)
    if decorative
      raise ArgumentError, "a decorative glyph takes no label: #{label.inspect}" unless label.nil?
    elsif !(label.is_a?(String) && !label.strip.empty?)
      raise ArgumentError, "a glyph that is not decorative needs a label: #{label.inspect}"
    end

    svg = Nokogiri::XML(GLYPH_SOURCES.fetch(key)).root # the root drops the file's leading comment
    svg.xpath(".//text()[normalize-space(.) = '']").each(&:remove) # no text node at all, so a word beside it keeps its text
    svg["class"] = "glyph glyph--#{key.tr('_', '-')}"
    if decorative
      svg["aria-hidden"] = "true"
    else
      svg["role"] = "img"
      svg["aria-label"] = label
    end
    # NO_EMPTY_TAGS writes <path ...></path>, as an HTML parser writes it back, so the markup is the same text before and after an HTML parse.
    # The attribute is escaped on output, so a label is never markup.
    svg.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML | Nokogiri::XML::Node::SaveOptions::NO_EMPTY_TAGS).html_safe
  end
end

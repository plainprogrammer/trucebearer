# The disclaimer of web/NOTICE, the file's last paragraph (spec 051 D6). The page reads it instead of holding a second copy, and
# a NOTICE without it raises here, so the paragraph cannot silently drop off the page.
module NoticeText
  OPENING = "Trucebearer is an independent, unofficial companion".freeze

  def self.disclaimer(path = Rails.root.join("NOTICE"))
    raise "#{path} is missing" unless File.file?(path)

    paragraphs = File.read(path).split(/\n{2,}/).map { |text| text.split.join(" ") }.reject(&:empty?)
    last = paragraphs.last
    raise "#{path} does not end with the disclaimer paragraph" unless last&.start_with?(OPENING)

    last
  end
end

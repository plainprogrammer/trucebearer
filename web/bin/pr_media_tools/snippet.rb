module PrMediaTools
  # The Markdown for a pull request description: PNGs and GIFs as images, MP4s as links, all by raw URL on the pr-media branch.
  # The alt text is the file name without its extension, with dashes and underscores turned into spaces.
  module Snippet
    def self.build(number, names, base_url:)
      names.select { |name| %w[ .png .gif .mp4 ].include?(File.extname(name).downcase) }.sort.map { |name| line(number, name, base_url) }.join("\n\n")
    end

    def self.line(number, name, base_url)
      url = "#{base_url}/#{number}/#{name}"
      alt = File.basename(name, ".*").tr("-_", "  ")
      File.extname(name).casecmp?(".mp4") ? "[#{alt} (MP4)](#{url})" : "![#{alt}](#{url})"
    end
    private_class_method :line
  end
end

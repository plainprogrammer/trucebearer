# A built page, read with regular expressions only (no HTML parser).
class Page
  attr_reader :html

  def initialize(html)
    @html = html
  end

  def title
    html[%r{<title[^>]*>(.*?)</title>}m, 1].to_s.strip
  end

  def headings
    html.scan(%r{<h[1-6][^>]*>(.*?)</h[1-6]>}m).map { |(text)| clean(text) }
  end

  def links
    html.scan(%r{<a\s([^>]*)>(.*?)</a>}m).map do |attrs, text|
      [attrs[/href\s*=\s*"([^"]*)"/, 1], clean(text)]
    end
  end

  def attribute_values(name)
    html.scan(/\s#{Regexp.escape(name)}\s*=\s*"([^"]*)"/).flatten
  end

  def meta(key)
    html.scan(/<meta\s[^>]*>/m).each do |tag|
      next unless tag =~ /\s(?:name|property)\s*=\s*"#{Regexp.escape(key)}"/
      return tag[/\scontent\s*=\s*"([^"]*)"/, 1]
    end
    nil
  end

  def without(css_class)
    Page.new(html.gsub(%r{<p\s[^>]*class="#{Regexp.escape(css_class)}"[^>]*>.*?</p>}m, ""))
  end

  private

  def clean(text)
    text.gsub(/<[^>]*>/, "").gsub(/\s+/, " ").strip
  end
end

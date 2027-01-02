# A host can send a content security policy without 'unsafe-inline' only while
# every one of these holds (README.md, "Hosting").
RSpec.describe "a strict content security policy" do
  let(:site) { BuiltSite.for(:filled) }
  let(:pages) { site.paths.grep(/\.html\z/) }
  let(:sheets) { site.paths.grep(/\.css\z/) }

  it "finds no inline code in any page" do
    pages.each do |path|
      html = site.read(path)
      expect(html).not_to match(/<style|\sstyle\s*=/i), "#{path} has an inline style"
      expect(html).not_to match(/<[^>]*\son\w+\s*=/i), "#{path} has an event handler"
      expect(html.scan(/<script\b[^>]*>/).reject { |tag| tag.include?(" src=") }).to eq([]), "#{path} has an inline script"
      expect(html).not_to match(/javascript:/i)
    end
  end

  it "finds nothing loaded from another host" do
    sheets.each do |path|
      css = site.read(path)
      expect(css).not_to match(/@import/)
      expect(css.scan(/url\(\s*["']?([^"')]+)/).flatten).to all(match(%r{\A/[^/]}))
    end
    pages.each do |path|
      page = site.page(path)
      links = page.html.scan(/<link\b[^>]*>/).reject { |tag| tag.include?('rel="canonical"') }.map { |tag| tag[/href="([^"]*)"/, 1] }
      expect(page.attribute_values("src") + page.attribute_values("srcset") + links).to all(match(%r{\A/[^/]}))
    end
  end
end

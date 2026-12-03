RSpec.describe "the stylesheet and what the pages load" do
  let(:site) { BuiltSite.for(:filled) }
  let(:css) { site.read("assets/site.css") }
  let(:light) { css[/:root\s*\{.*?\}/m] }
  let(:dark) { css[/@media \(prefers-color-scheme: dark\)\s*\{\s*:root\s*\{.*?\}/m] }

  def value(block, property) = block[/#{property}:\s*(#\h{6})/i, 1]

  def luminance(hex)
    hex.delete("#").scan(/../).map { |c| c.hex / 255.0 }
       .map { |c| c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4 }
       .zip([0.2126, 0.7152, 0.0722]).sum { |c, w| c * w }
  end

  def contrast(a, b)
    hi, lo = [luminance(a), luminance(b)].sort.reverse
    (hi + 0.05) / (lo + 0.05)
  end

  %i[light dark].each do |theme|
    [%w[--text --ground], %w[--quiet --ground], %w[--action --ground], %w[--on-action --action]].each do |front, back|
      it "keeps #{front} on #{back} at 4.5 to 1 or better in #{theme}" do
        block = send(theme)
        expect(contrast(value(block, front), value(block, back))).to be >= 4.5
      end
    end
  end

  it "colors each power's piece with the app's color" do
    {
      "england" => "#822635", "france" => "#744983", "germany" => "#196666", "italy" => "#866713",
      "austria" => "#586f2a", "russia" => "#994324", "turkey" => "#324e8f"
    }.each do |power, color|
      expect(css).to match(/\.power-#{power}\s*\{\s*color:\s*#{color};?\s*\}/i)
    end
  end

  it "serves Fraunces from the site, with a fallback while it loads" do
    face = css[/@font-face\s*\{.*?\}/m]
    expect(face).to include('url("/assets/fonts/Fraunces.woff2")')
    expect(face).to match(/font-display:\s*swap/)
    expect(css).to match(/font-family:\s*"Fraunces",\s*Georgia,[^;]*serif/)
    expect(site.read("assets/fonts/OFL.txt")).to include("SIL OPEN FONT LICENSE Version 1.1")
  end

  it "sizes text in rem and sets no root size" do
    expect(css).not_to match(/font(-size)?:[^;]*\dpx/)
    expect(css).not_to match(/(^|\})\s*(html|:root)\s*\{[^}]*font-size/m)
  end

  it "lets a button grow with its text" do
    button = css[/\.button\s*\{.*?\}/m]
    expect(button).to match(/min-height:\s*2\.75rem/)
    expect(button).not_to match(/(^|[\s;{])height:|white-space:\s*nowrap/)
  end

  it "moves nothing" do
    expect(css).not_to match(/animation|transition|@keyframes/)
  end

  it "loads nothing from another host" do
    expect(css).not_to match(/@import/)
    expect(css.scan(/url\(\s*["']?([^"')]+)/).flatten).to all(match(%r{\A/[^/]}))
    site.paths.grep(/\.html\z/).each do |path|
      page = site.page(path)
      link_hrefs = page.html.scan(/<link\b[^>]*>/).reject { |tag| tag.include?('rel="canonical"') }
                       .map { |tag| tag[/href="([^"]*)"/, 1] }
      loaded = page.attribute_values("src") + page.attribute_values("srcset") + link_hrefs
      expect(loaded).to all(match(%r{\A/[^/]}))
    end
  end

  it "links the stylesheet from every page" do
    site.paths.grep(/\.html\z/).each do |path|
      expect(site.read(path)).to include('<link rel="stylesheet" href="/assets/site.css">')
    end
  end

  it "has no script, no style element and no style attribute" do
    site.paths.grep(/\.html\z/).each do |path|
      expect(site.read(path)).not_to match(/<script|<style|\sstyle=/i)
    end
  end
end

RSpec.describe "the words rule" do
  let(:site) { BuiltSite.for(:filled) }
  let(:pages) { site.paths.grep(/\.html\z/) }

  it "never names the game in a title, a heading, a button, a label or a meta field" do
    pages.each do |path|
      page = site.page(path)
      labels = [page.title, *page.headings, *page.html.scan(%r{<button\b.*?</button>}m), *page.html.scan(/<meta\b[^>]*>/m),
                *page.attribute_values("alt"), *page.attribute_values("aria-label")]
      expect(labels.grep(/diplomacy/i)).to eq([]), path
    end
  end

  %w[index.html 404.html].each do |path|
    it "names the game only under the headline and in the disclaimer of #{path}" do
      expect(site.page(path).without("lead").without("disclaimer").html).not_to match(/diplomacy/i)
    end
  end

  it "never calls Trucebearer official, licensed or authorized" do
    pages.each do |path|
      expect(site.page(path).without("disclaimer").html).not_to match(/\b(official|licensed|authorized)\b/i), path
    end
  end
end

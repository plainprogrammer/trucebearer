RSpec.describe "the 404 page" do
  let(:page) { BuiltSite.for(:shipped).page("404.html") }

  it "says the page is missing and links home" do
    expect(page.title).to eq("Page not found · Trucebearer")
    expect(page.headings).to eq(["That page isn’t here."])
    expect(page.links).to include(["/", "Go to the home page"])
    expect(page.html).not_to include("Effective date")
  end

  it "has the policies' title, then the button that Play Now uses, all on the dark ground" do
    site = BuiltSite.for(:shipped)
    expect(page.html).to match(%r{<header class="title">\s*<a class="brand" href="/">})
    expect(page.html.scan(%r{rel="stylesheet" href="/assets/css/(\w+)\.css"}).flatten).to eq(%w[base titled missing])
    expect(page.html).to include('<a class="go" href="/">Go to the home page</a>')
    expect(site.read("assets/css/base.css")).to match(/^\.go \{[^}]*background: var\(--tap\)/)
    expect(site.read("assets/css/missing.css")).to match(/^main \{[^}]*background: none/)
  end

  it "has no address of its own" do
    expect(page.html).not_to include('rel="canonical"')
    expect(page.html).not_to include('property="og:url"')
  end

  # A host serves this page at any depth, so a relative address would break.
  it "starts every address at the root" do
    addresses = page.attribute_values("href") + page.attribute_values("src")
    expect(addresses).to all(match(%r{\A(/|https://)}))
  end
end

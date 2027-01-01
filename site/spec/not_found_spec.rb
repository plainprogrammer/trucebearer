RSpec.describe "the 404 page" do
  let(:page) { BuiltSite.for(:shipped).page("404.html") }

  it "says the page is missing and links home" do
    expect(page.title).to eq("Page not found · Trucebearer")
    expect(page.headings).to eq(["That page isn’t here."])
    expect(page.links).to include(["/", "Go to the home page"])
    expect(page.html).not_to include("Effective date")
  end

  it "looks like the policies" do
    expect(page.html).to match(%r{<header class="title">\s*<a class="brand" href="/">})
    expect(page.html).to include('<link rel="stylesheet" href="/assets/css/titled.css">')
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

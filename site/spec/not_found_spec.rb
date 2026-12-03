RSpec.describe "the 404 page" do
  let(:page) { BuiltSite.for(:shipped).page("404.html") }

  it "says the page is missing and links home" do
    expect(page.title).to eq("Page not found · Trucebearer")
    expect(page.headings).to eq(["That page isn't here."])
    expect(page.links).to include(["/", "Go to the home page"])
  end

  it "shares the layout" do
    expect(page.html).to include('src="/assets/brand/mark-tile.svg"')
    expect(page.html).to include('<p class="disclaimer">')
  end

  it "keeps the home page's canonical address off itself" do
    expect(page.html).not_to include('rel="canonical"')
    expect(page.html).not_to include('property="og:url"')
  end
end

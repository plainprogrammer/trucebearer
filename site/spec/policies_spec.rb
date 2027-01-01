require "digest"

RSpec.describe "the policies" do
  let(:site) { BuiltSite.for(:shipped) }

  # The addresses are the ones that answer without a redirect on the live host.
  {
    "privacy.html" => ["Privacy policy", "https://trucebearer.app/privacy", "What Trucebearer collects, why, who can see it and how to have it deleted."],
    "terms.html" => ["Terms of service", "https://trucebearer.app/terms", "The rules for using Trucebearer: who can play, fair play, hosts, and what we do and don’t promise."]
  }.each do |path, (name, address, description)|
    describe path do
      let(:page) { site.page(path) }

      it "has its title, its heading and its effective date" do
        expect(page.title).to eq("#{name} · Trucebearer")
        expect(page.headings.first).to eq(name)
        expect(page.html.scan(/<h1/).size).to eq(1)
        expect(page.html).to match(%r{</h1>\s*<p>Effective date: [^<]+</p>\s*</header>})
      end

      it "describes itself, in its own words" do
        expect(page.meta("description")).to eq(description)
      end

      it "names the address that answers" do
        expect(page.html).to include(%(<link rel="canonical" href="#{address}">))
        expect(page.meta("og:url")).to eq(address)
      end

      it "marks itself, and only itself, in the footer" do
        footer = page.html[%r{<footer.*</footer>}m]
        expect(footer.scan(/<a href="([^"]*)" aria-current="page">/).flatten).to eq(["/#{path}"])
      end

      it "links home from its logo" do
        expect(page.html).to match(%r{<a class="brand" href="/">.*?alt="Trucebearer home"></a>}m)
      end

      it "takes the contact address from the data" do
        filled = BuiltSite.for(:filled).page(path)
        mail = filled.links.select { |href, _| href.start_with?("mailto:") }
        expect(mail).not_to be_empty
        expect(mail.uniq).to eq([["mailto:table@example.org", "table@example.org"]])
        expect(filled.html).not_to include("thomps")
      end

      it "serves no note to the author" do
        expect(page.html).not_to include("<!--")
      end
    end
  end

  # A policy is a promise, so no word changes by accident. After the maintainer
  # approves a sentence, put the new checksum here in the same commit.
  {
    "privacy.html" => "d07faa3bb6cad3991200da37ca96f6af924b601e7f2ca56ee5f433ec05dc0c0c",
    "terms.html" => "14ad639d91c59298fb7c5ddbd475428945bf83a6438e4ddf9a092a49a6f2c2fc"
  }.each do |path, sum|
    it "say what was approved: #{path}" do
      words = BuiltSite.for(:filled).page(path).html[%r{<h1.*</main>}m].gsub(/<[^>]*>/, " ").gsub(/\s+/, " ").strip
      expect(Digest::SHA256.hexdigest(words)).to eq(sum), "The words of #{path} changed. That needs a sentence the maintainer approved."
    end
  end

  it "are files at the root, as the app links them" do
    expect(site.paths).to include("privacy.html", "terms.html")
    expect(site.paths.grep(%r{\A(privacy|terms)/})).to eq([])
  end
end

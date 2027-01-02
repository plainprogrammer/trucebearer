require "date"
require "digest"
require "yaml"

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

  # docs/publishing.md: whoever publishes sets the date, once for both pages.
  it "take one effective date from the data" do
    shown = %w[privacy.html terms.html].to_h { |path| [path, BuiltSite.for(:filled).page(path).html[%r{<p>Effective date: ([^<]*)</p>}, 1]] }
    expect(shown).to eq("privacy.html" => "January 2, 2030", "terms.html" => "January 2, 2030")
    %w[privacy.html terms.html].each { |path| expect(SITE_ROOT.join(path).read).not_to match(/not set yet|^effective:/), path }
  end

  it "ship a real date, or say that there is none yet" do
    date = YAML.load_file(SITE_ROOT.join("_data/policies.yml"))["effective"]
    next if date == "not set yet"
    expect(date).to be_a(String).and match(/\A[A-Z][a-z]+ \d{1,2}, \d{4}\z/)
    day = Date.strptime(date, "%B %d, %Y")
    expect(day.strftime("%B %-d, %Y")).to eq(date)
    expect(day.year).to be >= 2027, "The policies were not published before 2027: #{date}"
  end

  # A policy is a promise, so no word changes by accident. After the maintainer
  # approves a sentence, put the new checksum here in the same commit. The date
  # is the fixture's, so setting the real one changes no checksum.
  {
    "privacy.html" => "c20ad3133ae23d20a146fe694b012b18a86144cfe7e085c9b14ca1a67031aa06",
    "terms.html" => "286a9b5e3118383c85e348c877ad5e08bb52d6ff30c2651cea097a0030d629b8"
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

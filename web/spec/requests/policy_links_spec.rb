require "rails_helper"

# The operator's privacy policy and terms in the footer and on the About page
# (docs/behavior/about-and-self-hosting.md, "The operator's privacy policy and terms").
RSpec.describe "The operator's policy links", type: :request do
  let(:privacy) { "https://example.org/privacy" }
  let(:terms) { "https://example.org/terms" }
  let(:both) { { "TRUCEBEARER_PRIVACY_URL" => privacy, "TRUCEBEARER_TERMS_URL" => terms } }

  def document(path)
    get path
    Nokogiri::HTML5(response.body)
  end

  def footer_links(page) = page.css("footer.app-footer a").map { |a| [ a.text.strip, a["href"] ] }

  def open_game_path = "/join/#{create_game.game.join_code}"

  describe "the footer" do
    today = %(<footer class="app-footer">\n  <div class="app-column"><a href="/about">About this instance</a></div>\n</footer>)

    it "is exactly what it was when neither is set" do
      [ {}, { "TRUCEBEARER_PRIVACY_URL" => "", "TRUCEBEARER_TERMS_URL" => "  " },
        { "TRUCEBEARER_PRIVACY_URL" => "http://example.org/p", "TRUCEBEARER_TERMS_URL" => "nope" } ].each do |env|
        with_env(env) do
          get "/"
          expect(response.body).to include(today), env.inspect
          expect(response.body.scan("<footer").size).to eq(1)
        end
      end
    end

    it "holds a second row with both, privacy first, on every page that has one" do
      with_env(both) do
        [ "/", "/join", "/about", "/sign-in" ].each do |path|
          page = document(path)
          expect(footer_links(page)).to eq([ [ "About this instance", "/about" ], [ "Privacy policy", privacy ], [ "Terms of service", terms ] ]), path
          rows = page.css("footer.app-footer > .app-column")
          expect(rows.size).to eq(2)
          expect(rows.last.text.squish).to eq("Privacy policy · Terms of service")
          rows.last.css("a").each { |link| expect([ link["rel"], link["target"] ]).to eq([ "noreferrer", nil ]) }
        end
      end
    end

    it "holds one link and no separator when one is set" do
      with_env("TRUCEBEARER_TERMS_URL" => terms) do
        row = document("/").css("footer.app-footer > .app-column").last
        expect(row.text.squish).to eq("Terms of service")
        expect(row.css("a").map { |a| a["href"] }).to eq([ terms ])
      end
    end

    it "escapes the address in the attribute" do
      with_env("TRUCEBEARER_TERMS_URL" => "https://example.org/t?a=1&b=2") do
        get "/"
        expect(response.body).to include('href="https://example.org/t?a=1&amp;b=2"')
      end
    end
  end

  describe "the About page's Operator section" do
    def operator_section = document("/about").at_css("section[aria-labelledby=about-operator]")

    it "lists each set one as a row after the contact" do
      with_env(both) do
        allow(InstanceInfo).to receive(:current).and_return(InstanceInfo.build("TRUCEBEARER_OPERATOR_CONTACT" => "ops@example.org"))
        section = operator_section
        rows = section.css("ul.list > li > a.list__row")
        expect(rows.map { |a| [ a.text.strip, a["href"] ] }).to eq([ [ "Privacy policy", privacy ], [ "Terms of service", terms ] ])
        rows.each { |link| expect([ link["rel"], link["target"] ]).to eq([ "noreferrer", nil ]) }
        expect(section.inner_html.index("ops@example.org")).to be < section.inner_html.index("<ul")
      end
    end

    it "lists them after the sentence that no contact was given" do
      with_env("TRUCEBEARER_PRIVACY_URL" => privacy) do
        html = operator_section.inner_html
        expect(html.index("The operator has not given a contact.")).to be < html.index("Privacy policy")
        expect(html).not_to include("Terms of service")
      end
    end

    it "has no list when neither is set" do
      expect(operator_section.css("ul")).to be_empty
    end
  end

  it "shows a refused value nowhere and draws each page as if it were unset" do
    join = open_game_path
    paths = [ "/", "/sign-in", "/about", join ]
    unset = paths.to_h { |path| [ path, document(path).at_css("body").to_html ] }

    with_env("TRUCEBEARER_PRIVACY_URL" => "http://refused.example.org/p", "TRUCEBEARER_TERMS_URL" => "https://u@refused.example.org/t") do
      paths.each do |path|
        body = document(path).at_css("body").to_html
        expect(body).not_to include("refused.example.org"), path
        expect(body).to eq(unset[path]), path
      end
    end
  end
end

require "rails_helper"

# The operator's policy links at phone width (docs/behavior/about-and-self-hosting.md, "The operator's privacy policy and terms").
RSpec.describe "The operator's policy links on a phone", type: :system do
  # One call sets everything: with_env unsets every listed variable it is not given.
  around do |example|
    with_env("TRUCEBEARER_PRIVACY_URL" => "https://example.org/privacy", "TRUCEBEARER_TERMS_URL" => "https://example.org/terms") { example.run }
  end

  def no_sideways_scroll
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"]
  end

  def boxes(selector)
    evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(#{selector.to_json})).map((el) => {
        const r = el.getBoundingClientRect();
        return { name: el.textContent.trim(), width: r.width, height: r.height, top: r.top, bottom: r.bottom, right: r.right,
                 overflow: el.scrollWidth - el.clientWidth };
      })
    JS
  end

  def check_footer(page_name)
    rows = boxes("footer.app-footer > .app-column")
    expect(rows.size).to eq(2), page_name
    expect(rows.last["top"] - rows.first["bottom"]).to be >= 8, "#{page_name}: the footer rows are too close"
    links = boxes("footer.app-footer a")
    expect(links.map { |l| l["name"] }).to eq([ "About this instance", "Privacy policy", "Terms of service" ])
    small = links.select { |l| l["width"] < 43.5 || l["height"] < 43.5 }
    expect(small).to eq([]), "#{page_name}: #{small.inspect}"
    no_sideways_scroll
  end

  # A game made without this browser, so it holds no seat and is not sent away from the join page.
  def open_game = Game.start!(power: "england", name: nil, host: host_account).game

  [ 320, 360 ].each do |width|
    it "fits the sign-in, link, Pick a power and About pages at #{width} pixels" do
      _row, token, _code = SignInLink.issue!("ann@example.org", with_code: false)
      join_code = open_game.join_code

      with_viewport(width, 900) do
        visit "/sign-in"
        expect(page).to have_content("By signing in you agree to the terms of service.")
        check_footer("sign-in")

        visit "/sign-in/link?token=#{ERB::Util.url_encode(token)}"
        expect(page).to have_css("h1", text: "Sign in as")
        expect(page).to have_content("By signing in you agree")
        check_footer("sign-in link")

        visit "/join/#{join_code}"
        expect(page).to have_content("By joining you agree")
        check_footer("pick a power")

        visit "/about"
        expect(page).to have_css("h1", text: "About this instance")
        check_footer("about")
        rows = boxes("section[aria-labelledby=about-operator] a.list__row")
        expect(rows.map { |r| r["name"] }).to eq([ "Privacy policy", "Terms of service" ])
        expect(rows.select { |r| r["width"] < 43.5 || r["height"] < 43.5 }).to eq([])
        # .list hides what overflows it, so the page never scrolls sideways for a row: measure each row itself.
        expect(rows.select { |r| r["right"] > width + 0.5 || r["overflow"] > 0 }).to eq([])
      end
    end
  end
end

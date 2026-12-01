require "rails_helper"

# Spec 043 Story 9 (AC-9.1, AC-9.4, D7): the screens that host accounts add or change, at phone width. No sideways scroll, and no
# button, link or field under 44 by 44 CSS pixels. Geometry is read in the page, as in phase_screens_spec.rb.
RSpec.describe "Host accounts at phone width", type: :system do
  def tappable = "a:not(p a), button, input:not([type=hidden]), select"

  def tolerance = 0.5

  def measure_screen(label, width)
    expect(evaluate_script("window.innerWidth")).to eq(width)
    expect(page).to have_css("h1")

    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at #{width}"

    controls = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(#{tappable})")).map((el) => {
        const r = el.getBoundingClientRect();
        return { name: el.className || el.tagName, width: r.width, height: r.height };
      })
    JS
    too_small = controls.select { |c| c["width"] < 44 - tolerance || c["height"] < 44 - tolerance }
    expect(too_small).to be_empty, "#{label} under 44 by 44 at #{width}: #{too_small.map { |c| "#{c['name']} #{c['width'].round(1)}x#{c['height'].round(1)}" }.join(', ')}"
  end

  [ 360 ].each do |width|
    it "has no sideways scroll and no small tap target on the home page, new-game form and claim page" do
      account = make_account
      legacy = legacy_game(power: "england")
      claim_path = "/games/#{legacy.game.public_id}/host-link?token=#{legacy.host_token}"
      with_viewport(width) do
        visit "/"
        measure_screen("signed-out home", width)

        visit claim_path
        measure_screen("claim page, signed out", width)

        sign_in_browser(account)
        visit "/"
        expect(page).to have_css(".empty-state")
        measure_screen("empty home", width)

        visit claim_path
        expect(page).to have_button("Claim this game")
        measure_screen("claim page", width)
        click_button "Claim this game"
        expect(page).to have_css("h1", text: /your game/i)
        visit "/"
        expect(page).to have_css("a.game-card", text: "You host this game")
        measure_screen("home with a game", width)

        with_passphrase do
          visit "/games/new"
          expect(page).to have_field("Passphrase")
          measure_screen("new game with the passphrase", width)
        end
        without_passphrase do
          visit "/games/new"
          expect(page).to have_no_field("Passphrase")
          measure_screen("new game without the passphrase", width)
        end
      end
    end

    it "has no sideways scroll and no small tap target on the home page with a claimable game" do
      legacy = legacy_game(power: "england")
      with_viewport(width) do
        sign_in_browser(make_account)
        visit "/games/#{legacy.game.public_id}/seat-link?token=#{legacy.seat_token}"
        legacy_cookie(legacy)
        visit "/"
        expect(page).to have_css("h2", text: "Claim your games")
        expect(page).to have_css("a.game-card", text: "Claim it to keep hosting it.")
        measure_screen("home with a claimable game", width)
      end
    end

    it "draws the empty-state sentence in the game card's box, in the muted text colour (spec 043 D7)" do
      with_viewport(width) do
        sign_in_browser(make_account)
        visit "/"
        expect(page).to have_css("p.empty-state")

        style = evaluate_script(<<~JS)
          (() => {
            const probe = document.createElement("span");
            probe.style.color = "var(--color-text-muted)";
            document.body.append(probe);
            const muted = getComputedStyle(probe).color;
            probe.remove();
            const el = document.querySelector("p.empty-state");
            const s = getComputedStyle(el);
            return { muted, color: s.color, border: parseFloat(s.borderTopWidth), radius: s.borderTopLeftRadius,
                     background: s.backgroundColor, minHeight: parseFloat(s.minHeight), height: el.getBoundingClientRect().height };
          })()
        JS
        expect(style["border"]).to be > 0
        expect(style["color"]).to eq(style["muted"])
        expect(style["radius"]).not_to eq("0px")
        expect(style["background"]).not_to eq("rgba(0, 0, 0, 0)")
        expect(style["height"]).to be >= 44 - tolerance
      end
    end

    # AC-9.4: media specs run only with MEDIA=1, so the same flow is proved on every run here.
    it "lets a signed-in account with no games create one, land on the host page and find the game on the home page (AC-9.4)" do
      with_passphrase do
        with_viewport(width) do
          sign_in_browser(make_account)
          visit "/"
          expect(page).to have_css(".empty-state")

          click_link "Create a game"
          fill_in "Passphrase", with: Passphrases::PASSPHRASE
          click_button "England"
          expect(page).to have_css("h1", text: "Your game")
          expect(page).to have_css(".join-code")

          visit "/"
          expect(page).to have_css("a.game-card", text: "You host this game")
          expect(page).to have_no_css(".empty-state")
        end
      end
    end
  end
end

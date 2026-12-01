require "rails_helper"

# Spec 044 AC-10.3: at a phone's width the callout and the account page's seat list have no sideways scroll and every control is at
# least 44 pixels tall.
RSpec.describe "Claiming a seat at phone width", type: :system do
  it "draws the five callout states with no sideways scroll and 44-pixel controls at 360 pixels" do
    with_viewport(360) do
      visit "/styleguide"
      measured = evaluate_script(<<~JS)
        (() => {
          const boxes = Array.from(document.querySelectorAll("section.callout"));
          return {
            scroll: document.documentElement.scrollWidth - window.innerWidth,
            count: boxes.length,
            controls: boxes.flatMap((box) => Array.from(box.querySelectorAll("button, a")).map((el) => el.getBoundingClientRect().height)),
            overflow: boxes.filter((box) => box.scrollWidth > box.clientWidth).length
          };
        })()
      JS

      expect(measured["count"]).to eq(5)
      expect(measured["scroll"]).to be <= 0
      expect(measured["overflow"]).to eq(0)
      expect(measured["controls"].size).to eq(3)
      expect(measured["controls"].min).to be >= 44
    end
  end

  it "gives the callout the pale ground and padding of the host section (spec 044 D14)" do
    with_viewport(360) do
      visit "/styleguide"
      callout, host = evaluate_script(<<~JS)
        [ "section.callout", ".host-section" ].map((selector) => {
          const style = getComputedStyle(document.querySelector(selector));
          return [ style.backgroundColor, style.paddingTop, style.borderTopLeftRadius ];
        })
      JS

      expect(callout).to eq(host)
      expect(callout.first).not_to eq("rgba(0, 0, 0, 0)")
    end
  end

  it "brings a signed-out guest back to the seat page after signing in, with the claim button (AC-6.2)" do
    started = Game.start!(host: host_account, power: "england")

    with_viewport(360) do
      visit "/join"
      fill_in "Game code", with: started.game.join_code
      click_button "Join"
      click_button "France"
      expect(page).to have_css("h1", text: "You hold France")

      click_button "Sign in to claim this seat"
      expect(page).to have_current_path("/sign-in")
      sign_in_by_email_link("ann@example.org")

      expect(page).to have_current_path("/games/#{started.game.public_id}")
      expect(page).to have_css("section.callout", text: "ann@example.org")
      expect(page).to have_button("Claim this seat")
      expect(started.game.seats.find_by!(power: "france").account_id).to be_nil
    end
  end

  it "draws the account page's seat list and the release page with 44-pixel controls and no sideways scroll at 360 pixels" do
    started = Game.start!(host: host_account, power: "england", name: "The long Friday evening game of the club")
    seat = started.game.take_seat!("france").first

    with_viewport(360) do
      sign_in_by_email_link("ann@example.org")
      seat.claim_by(Account.find_by!(email: "ann@example.org"))

      [ "/account", "/account/seats/#{started.game.public_id}/release" ].each do |path|
        visit path
        measured = evaluate_script(<<~JS)
          (() => ({ scroll: document.documentElement.scrollWidth - window.innerWidth,
                    controls: Array.from(document.querySelectorAll("main a.button, main button")).map((el) => el.getBoundingClientRect().height) }))()
        JS

        expect(measured["scroll"]).to be <= 0, path
        expect(measured["controls"].min).to be >= 44, path
      end
    end
  end
end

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

  it "draws the account page's seat list and the release page with 44-pixel controls and no sideways scroll at 360 pixels" do
    started = Game.start!(power: "england", name: "The long Friday evening game of the club")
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

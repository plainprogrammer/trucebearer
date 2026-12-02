require "rails_helper"

# A native shell's pages at phone width: no header, nothing sideways, the home page's three buttons a full tap high and inside the
# column, the native row on a line of its own, and the action area still at the bottom of a tall viewport (docs/design-system.md, "Stylesheet rules", the frame inside a native shell).
RSpec.describe "Pages inside a native shell", type: :system do
  around { |example| with_passphrase { example.run } }

  # Chrome reports sub-pixel sizes.
  def tolerance = 0.5

  [ 360, 390 ].each do |width|
    it "has no header, no sideways scroll and three tap-sized buttons, the new one on its own line on the home page at #{width} pixels" do
      with_viewport(width, 800) do
        with_user_agent(NativeAgents::ANDROID) do
          visit "/"

          expect(page).to have_css("h1", text: "Trucebearer")
          expect(page).to have_no_css("header")
          widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
          expect(widths["scroll"]).to be <= widths["client"]

          boxes = evaluate_script("Array.from(document.querySelectorAll('main a.button')).map((a) => { const r = a.getBoundingClientRect(); return { left: r.left, right: r.right, top: r.top, width: r.width, height: r.height }; })")
          column = evaluate_script("(() => { const r = document.querySelector('main > .stack').getBoundingClientRect(); return { left: r.left, right: r.right }; })()")
          expect(boxes.size).to eq(3)
          boxes.each do |box|
            expect(box["height"]).to be >= 44 - tolerance
            expect(box["width"]).to be >= 44 - tolerance
            expect(box["left"]).to be >= column["left"] - tolerance
            expect(box["right"]).to be <= column["right"] + tolerance
          end
          expect(boxes.last["top"]).to be > boxes[1]["top"] + boxes[1]["height"] - tolerance # the row is on a line of its own, under the buttons

          # Only main's own top padding sits above the first content: no empty band where the header was.
          gap = evaluate_script("document.querySelector('main h1').getBoundingClientRect().top - document.querySelector('main').getBoundingClientRect().top")
          padding = evaluate_script("parseFloat(getComputedStyle(document.querySelector('main')).paddingTop)")
          expect(gap).to be_within(1).of(padding)
          expect(evaluate_script("document.querySelector('main').getBoundingClientRect().top")).to be_within(1).of(0)
        end
      end
    end
  end

  it "has the header back once the user agent override is cleared" do
    with_viewport(360, 800) do
      with_user_agent(NativeAgents::ANDROID) { visit "/" }
      visit "/"

      expect(page).to have_css("body > header.app-header")
    end
  end

  it "keeps the action area at the bottom of a tall viewport on an order screen, with no header" do
    sign_in_browser(host_account)
    with_viewport(360, 800) do
      visit "/games/new"
      fill_in "Passphrase", with: Passphrases::PASSPHRASE
      click_button "England"
      expect(page).to have_css("h1", text: "Your game")
      game = Game.order(:id).last

      with_user_agent(NativeAgents::ANDROID) do
        visit "/games/#{game.public_id}/phases/1/orders"

        expect(page).to have_css(".app-actions")
        expect(page).to have_no_css("header")
        bottom = evaluate_script("document.querySelector('.app-actions').getBoundingClientRect().bottom")
        expect(bottom).to be_within(tolerance).of(evaluate_script("window.innerHeight"))
      end
    end
  end
end

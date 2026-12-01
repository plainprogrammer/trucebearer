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
end

require "rails_helper"
require_relative "../support/rules_helpers"

# The submit bar with the link back to the seat page, at phone widths (docs/design-system.md, "Component catalog").
RSpec.describe "The submit bar's link to the seat page", type: :system do
  include RulesHelpers

  positions = {
    "movement" => { units: [ %i[russia army mos], %i[russia army war], %i[russia fleet sev], %i[russia fleet bot], %i[russia army ukr] ],
                    season: "spring", phase: "movement" },
    "adjustment" => { units: [ %i[russia army mos] ], ownership: { mos: :russia, stp: :russia, war: :russia, sev: :russia },
                      season: "fall", year: 1901, phase: "adjustment" }
  }
  # The row count of each position, and a height at which the page is long enough to scroll a row under the bar.
  focus_cases = { "movement" => [ 5, 640 ], "adjustment" => [ 3, 480 ] }

  def open_orders(position)
    started = Game.start!(host: host_account, power: "england")
    started.game.open_phase.update_columns(position: rules_position(**position))
    token = started.game.take_seat!("russia").last
    visit "/games/#{started.game.public_id}/seat-link?token=#{token}"
    visit "/games/#{started.game.public_id}/phases/1/orders"
    expect(page).to have_css(".submit-bar")
    started.game.public_id
  end

  def boxes
    evaluate_script(<<~JS)
      (() => {
        const rect = (el) => { const r = el.getBoundingClientRect(); return { x: r.x, y: r.y, width: r.width, height: r.height, bottom: r.bottom }; };
        const button = document.querySelector(".submit-bar__button");
        const words = document.createRange();
        words.selectNode(button.firstChild);
        return { button: rect(button), link: rect(document.querySelector(".submit-bar a")), words: rect(words),
                 count: rect(button.querySelector(".submit-bar__count")), inner: window.innerHeight,
                 position: getComputedStyle(document.querySelector(".app-actions")).position,
                 sideways: document.documentElement.scrollWidth > document.documentElement.clientWidth };
      })()
    JS
  end

  positions.each do |name, position|
    [ 360, 320 ].each do |width|
      it "puts Submit and the link on one row, Submit the wider, in a #{name} phase at #{width} pixels" do
        with_viewport(width, 640) do
          open_orders(position)
          expect(page).to have_css(".submit-bar a")
          expect(page).to have_css(".submit-bar__state", text: "You will build 0 of 3") if name == "adjustment"
          b = boxes

          expect(b["position"]).to eq("sticky")
          expect(b["sideways"]).to be(false)
          expect(b["link"]["y"]).to be_within(0.5).of(b["button"]["y"])
          expect(b["link"]["height"]).to be_within(0.5).of(b["button"]["height"])
          expect(b["button"]["x"]).to be < b["link"]["x"]
          expect(b["button"]["width"]).to be > b["link"]["width"]
          expect(b["count"]["y"]).to be >= b["words"]["bottom"] - 1
          [ b["button"], b["link"] ].each do |box|
            expect(box["width"]).to be >= 43.5
            expect(box["height"]).to be >= 43.5
            expect(box["bottom"]).to be <= b["inner"] + 0.5
          end
        end
      end
    end

    it "keeps a focused unit row clear of the bar in a #{name} phase" do
      rows, height = focus_cases.fetch(name)
      with_viewport(360, height) do
        open_orders(position)
        expect(page).to have_css("a.unit-row", count: rows)
        covered = 0
        rows.times do |index|
          rects = evaluate_script(<<~JS, index)
            (() => {
              const row = document.querySelectorAll("a.unit-row")[arguments[0]];
              const bar = document.querySelector(".app-actions");
              window.scrollBy(0, row.getBoundingClientRect().top - bar.getBoundingClientRect().top - 10);
              const started = row.getBoundingClientRect().bottom > bar.getBoundingClientRect().top;
              row.focus();
              return { started, bottom: row.getBoundingClientRect().bottom, bar: bar.getBoundingClientRect().top };
            })()
          JS
          covered += 1 if rects["started"]
          expect(rects["bottom"]).to be <= rects["bar"] + 0.5
        end
        expect(covered).to be > 0
      end
    end
  end

  # Words that are drawn on more than one line, which is how a button too narrow for its label breaks them.
  def split_words
    evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".submit-bar button, .submit-bar a")).flatMap((control) => {
        const walker = document.createTreeWalker(control, NodeFilter.SHOW_TEXT);
        const split = [];
        while (walker.nextNode()) {
          for (const word of walker.currentNode.textContent.matchAll(/\S+/g)) {
            const range = document.createRange();
            range.setStart(walker.currentNode, word.index);
            range.setEnd(walker.currentNode, word.index + word[0].length);
            if (range.getClientRects().length > 1) split.push(word[0]);
          }
        }
        return split;
      })
    JS
  end

  [ 360, 320 ].each do |width|
    it "keeps both controls whole and on screen at twice the text size, at #{width} pixels" do
      with_viewport(width, 640) do
        open_orders(positions["movement"])
        execute_script("document.documentElement.style.fontSize = '200%'")

        expect(split_words).to be_empty
        outside = evaluate_script(<<~JS)
          Array.from(document.querySelectorAll(".submit-bar button, .submit-bar a"))
            .filter((el) => el.getBoundingClientRect().right > document.documentElement.clientWidth + 0.5)
            .map((el) => el.textContent.trim())
        JS
        expect(outside).to be_empty
        expect(evaluate_script(<<~JS)).to be(true), "the link should stack under Submit"
          document.querySelector(".submit-bar a").getBoundingClientRect().top >=
            document.querySelector(".submit-bar__button").getBoundingClientRect().bottom - 0.5
        JS
      end
    end
  end

  it "keeps the ordinary scroll padding on a screen too short to stick the bar" do
    with_viewport(360, 440) do
      open_orders(positions["movement"])
      padding = evaluate_script("getComputedStyle(document.documentElement).scrollPaddingBottom")
      expect(evaluate_script("getComputedStyle(document.querySelector('.app-actions')).position")).to eq("static")
      expect(padding.to_f).to be < 100
    end
  end

  it "goes to the seat page from the link" do
    with_viewport(360, 640) do
      id = open_orders(positions["movement"])
      click_link "Back to your seat"

      expect(page).to have_current_path("/games/#{id}")
      expect(page).to have_css("h1", text: "You hold Russia")
    end
  end
end

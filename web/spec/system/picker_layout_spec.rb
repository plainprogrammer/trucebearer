require "rails_helper"
require_relative "../support/rules_helpers"

# A unit's first screen at phone width (docs/design-system.md, "Component catalog").
RSpec.describe "A unit's first screen at phone width", type: :system do
  include RulesHelpers

  let(:started) { Game.start!(host: host_account, power: "england") }

  # England's army in London with its own fleets at sea and a French fleet in the Channel: a "by convoy" row and both headings.
  def channel = [ [ :england, :army, :lon ], [ :england, :fleet, :nth ], [ :england, :fleet, :mao ], [ :france, :fleet, :eng ] ]

  def first_screen(units, province)
    started.game.current_phase.update_columns(position: rules_position(units: units))
    visit "/games/#{started.game.public_id}/seat-link?token=#{started.seat_token}"
    visit "/games/#{started.game.public_id}/phases/1/orders/#{province}"
    expect(page).to have_css("h1", text: "What should it do?")
    expect(page).to have_css(".picker .picker__choice", minimum: 1)
  end

  # Every button, row and choice's words, with its size and how far its own content runs past it.
  def boxes
    evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".picker .button, .picker .list__row, .picker .picker__choice")).map((el) => {
        const r = el.getBoundingClientRect()
        return { name: el.textContent.replace(/\\s+/g, " ").trim(), control: !el.classList.contains("picker__choice"),
                 width: r.width, height: r.height, over: el.scrollWidth - el.clientWidth }
      })
    JS
  end

  # How many lines each button's words take. A split word shows as a second line.
  def button_lines
    evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".picker .button .picker__choice")).map((el) => {
        const range = document.createRange()
        range.selectNodeContents(el)
        return new Set(Array.from(range.getClientRects()).filter((r) => r.width > 1).map((r) => Math.round(r.top))).size
      })
    JS
  end

  def button_tops = evaluate_script("Array.from(document.querySelectorAll('.picker .button')).map((el) => Math.round(el.getBoundingClientRect().top))")

  def sideways = evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")

  # Doubles the text in a wide face, as a Linux or Android phone has, so the words are as wide here as there.
  def double_the_text
    execute_script(<<~JS)
      document.documentElement.style.setProperty("--font-sans", 'Verdana, "DejaVu Sans", sans-serif')
      document.documentElement.style.fontSize = "200%"
    JS
  end

  # What in the picker leaves the screen. Only the picker is measured: the rest of the page, its header among it, is the same
  # on every screen.
  def past_the_edge
    evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".picker, .picker *"))
        .filter((el) => el.getBoundingClientRect().right > document.documentElement.clientWidth + 0.5)
        .map((el) => el.textContent.replace(/\\s+/g, " ").trim())
    JS
  end

  # The words in a row, choice or note, that are broken over two lines.
  def split_words
    evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".picker .picker__choice, .picker .picker__note")).flatMap((el) => {
        const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT)
        const split = []
        for (let node; (node = walker.nextNode());) {
          for (const word of node.data.matchAll(/\\S+/g)) {
            const range = document.createRange()
            range.setStart(node, word.index)
            range.setEnd(node, word.index + word[0].length)
            if (range.getClientRects().length > 1) split.push(word[0])
          }
        }
        return split
      })
    JS
  end

  it "keeps the buttons in one row, and wraps them without splitting a word when the text is doubled" do
    with_viewport(360) do
      first_screen([ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ], "lon")
      expect([ button_tops.size, button_tops.uniq.size ]).to eq([ 2, 1 ]) # Hold and Support
      first_screen([ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ], "nth")
      expect([ button_tops.size, button_tops.uniq.size ]).to eq([ 3, 1 ]) # Hold, Support and Convoy

      double_the_text
      expect(button_tops.uniq.size).to be > 1
      expect(button_lines).to all(eq(1))
      expect(past_the_edge).to eq([])
    end
  end

  it "splits no word of a by-convoy row or its note when the text is doubled" do
    with_viewport(360) do
      first_screen(channel, "lon")
      expect(page).to have_css(".picker__note")

      double_the_text
      expect(split_words).to eq([])
      expect(past_the_edge).to eq([])
    end
  end

  it "shows every place an army can walk to without scrolling" do
    with_viewport(390, 844) do
      first_screen(channel, "lon")
      walk, bar = evaluate_script(<<~JS)
        [ Array.from(document.querySelectorAll(".picker ul.list")[0].querySelectorAll(".list__row")).map((el) => el.getBoundingClientRect().bottom),
          document.querySelector(".app-actions").getBoundingClientRect().top ]
      JS

      expect(page).to have_css("h2", text: "Move to")
      expect(walk.size).to eq(3) # Wales, Wales by convoy, Yorkshire
      expect(walk).to all(be <= bar)
    end
  end

  it "cuts off no row or button and breaks no button word, in the longest rows of each kind" do
    positions = {
      "two coasts and three buttons" => [ [ [ :england, :fleet, :mao ], [ :england, :army, :bre ] ], "mao", "Spain (SPA), north coast" ],
      "a by-convoy row and places that need a convoy" => [ channel, "lon", "Wales (WAL) by convoy" ],
      "the longest coast" => [ [ [ :england, :fleet, :nwy ] ], "nwy", "St Petersburg (STP), north coast" ],
      "the longest by-convoy row" => [ [ [ :england, :army, :ank ], [ :france, :fleet, :bla ] ], "ank", "Constantinople (CON) by convoy" ]
    }

    with_viewport(360) do
      positions.each do |name, (units, province, row)|
        first_screen(units, province)
        expect(page).to have_css(".picker__choice", exact_text: row), name

        clipped = boxes.select { |box| box["over"] > 0 }
        small = boxes.select { |box| box["control"] && (box["width"] < 43.5 || box["height"] < 43.5) }
        expect(clipped).to be_empty, "#{name}: cut off: #{clipped}"
        expect(small).to be_empty, "#{name}: under 44 by 44: #{small}"
        expect(button_lines).to all(eq(1)), name
        expect(sideways).to be <= 0, name
      end
    end
  end
end

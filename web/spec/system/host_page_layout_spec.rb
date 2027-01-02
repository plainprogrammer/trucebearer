require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# The step-in rows and the banner that says how a game ended, at phone widths (docs/design-system.md, "Component catalog"). A list
# hides what overflows it, so a row's words are measured against the row and never against the page's scroll width.
RSpec.describe "The host page at phone width", type: :system do
  include RulesHelpers
  include ResultsFixtures

  # A wide face, as a Linux or Android phone has, so the words are as wide here as there.
  def widen_the_font
    execute_script("document.documentElement.style.setProperty('--font-sans', 'Verdana, \"DejaVu Sans\", sans-serif')")
  end

  # Each step-in row and each of its parts (badge, words, note): where it is and how many lines its text takes.
  def step_in_rows
    evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("[data-step-in-entry] .list__row")).map((row) => {
        const box = (el) => { const r = el.getBoundingClientRect(); return { left: r.left, right: r.right, top: r.top, bottom: r.bottom, height: r.height } }
        const lines = (el) => {
          const range = document.createRange()
          range.selectNodeContents(el)
          return new Set(Array.from(range.getClientRects()).filter((r) => r.width > 1).map((r) => Math.round(r.top))).size
        }
        return { name: Array.from(row.children).map((el) => el.textContent.trim()).join(" "), power: row.firstElementChild.textContent.trim(), row: box(row),
                 parts: Array.from(row.children).map((el) => ({ ...box(el), lines: lines(el), over: el.scrollWidth - el.clientWidth })) }
      })
    JS
  end

  def expect_whole_parts(row, label)
    row["parts"].each do |part|
      expect(part["lines"]).to eq(1), "#{label}, #{row['name']}: a part wraps"
      expect(part["over"]).to be <= 0, "#{label}, #{row['name']}: a part is cut off"
      expect(part["left"]).to be >= row["row"]["left"], "#{label}, #{row['name']}: a part starts outside the row"
      expect(part["right"]).to be <= row["row"]["right"] + 0.5, "#{label}, #{row['name']}: a part ends outside the row"
    end
  end

  def centre(part) = (part["top"] + part["bottom"]) / 2.0

  # Opens each game's step-in list at both widths, in the app's font and the wide one, and yields every row.
  def each_step_in_row(games)
    [ 360, 390 ].each do |width|
      with_viewport(width) do
        games.each do |started|
          visit "/games/#{started.game.public_id}/host"
          open_section("step-in")
          expect(page).to have_css("[data-step-in-entry] .list__row", count: 6)
          [ "the app's font", "a wide font" ].each do |font|
            widen_the_font if font == "a wide font"
            step_in_rows.each { |row| yield row, "#{width}, #{font}" }
          end
        end
      end
    end
  end

  # Two hosts, so that every one of the seven powers has a row: a list leaves out the host's own.
  def two_games = %w[germany england].map { |power| Game.start!(host: host_account, power: power) }

  it "keeps \"Step in\" whole and puts \"nobody holds it\" on its own line under it, for every power nobody holds" do
    games = two_games
    sign_in_browser(host_account)
    seen = []

    each_step_in_row(games) do |row, label|
      badge, words, note = row["parts"]
      seen << row["power"]
      expect(row["parts"].size).to eq(3), "#{label}, #{row['name']}"
      expect_whole_parts(row, label)
      expect(centre(words)).to be_within(1).of(centre(badge)), "#{label}, #{row['name']}: \"Step in\" left the badge's line"
      expect(note["top"]).to be >= [ badge["bottom"], words["bottom"] ].max - 0.5, "#{label}, #{row['name']}: the note is not under \"Step in\""
    end

    expect(seen.uniq).to match_array(RulesEngine.powers.map { |power| power.id.to_s.capitalize })
  end

  it "keeps the row of a power somebody holds on one line, its badge and \"Step in\"" do
    games = two_games
    games.each do |started|
      RulesEngine.powers.map { |power| power.id.to_s }.excluding(started.game.host_seat.power).each { |power| started.game.take_seat!(power) }
    end
    sign_in_browser(host_account)

    each_step_in_row(games) do |row, label|
      badge, words = row["parts"]
      expect(row["parts"].size).to eq(2), "#{label}, #{row['name']}"
      expect_whole_parts(row, label)
      expect(centre(words)).to be_within(1).of(centre(badge)), "#{label}, #{row['name']}"
      expect(words["left"] - badge["right"]).to be_within(0.5).of(12), "#{label}, #{row['name']}"
      expect(row["row"]["height"]).to be < 50, "#{label}, #{row['name']}: the row grew"
    end
  end

  # How far each banner that says a game ended, or was retired, sits from what is drawn above and below it.
  def ending_gaps
    evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("main [data-game-over], main [data-retired]")).map((banner) => {
        const beside = (side) => {
          for (let el = banner; el && el.tagName !== "MAIN"; el = el.parentElement) {
            let other = el[side]
            while (other && other.getBoundingClientRect().height === 0) other = other[side]
            if (other) return other.getBoundingClientRect()
          }
        }
        const box = banner.getBoundingClientRect()
        const above = beside("previousElementSibling")
        const below = beside("nextElementSibling")
        return { above: above && Math.round(box.top - above.bottom), below: below && Math.round(below.top - box.bottom) }
      })
    JS
  end

  # The centers that win the game, all Germany's.
  def win!(game)
    owned = RulesEngine.supply_centers.first(RulesEngine.victory_centers).to_h { |center| [ center.to_sym, :germany ] }
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: owned)
  end

  def finish(game, ending)
    case ending
    when "a won game" then win!(game)
    when "a drawn game"
      game.open_phase.reveal!
      game.declare_draw!(1)
    when "a game retired before it ended"
      game.open_phase.reveal!
      game.retire!
    when "a won game retired afterwards"
      win!(game)
      game.retire!
    end
  end

  # Every page that draws the banner of this ending, with how many it draws. A won game's history says how it ended; a drawn game's
  # says it in the draw's own row, and a game retired before it ended says it in the history's rows.
  def banner_pages(id, ending, banners)
    pages = { "host" => [ "/games/#{id}/host", banners ], "host results" => [ "/games/#{id}/host/phases/1/results", banners ],
              "seat" => [ "/games/#{id}", banners ], "seat results" => [ "/games/#{id}/phases/1/results", banners ] }
    pages["history"] = [ "/games/#{id}/history", 1 ] if ending.start_with?("a won game")
    pages
  end

  { "a won game" => 1, "a drawn game" => 1, "a game retired before it ended" => 1, "a won game retired afterwards" => 2 }.each do |ending, banners|
    it "keeps the usual gap above and below the banner of #{ending}, on every page that draws it" do
      started = Game.start!(host: host_account, power: "germany")
      id = started.game.public_id
      finish(started.game, ending)
      sign_in_as_host(started)
      visit "/games/#{id}/seat-link?token=#{started.seat_token}"

      [ 360, 390 ].each do |width|
        with_viewport(width) do
          banner_pages(id, ending, banners).each do |name, (path, count)|
            visit path
            expect(page).to have_css("main .banner", minimum: 1)
            expect(ending_gaps).to eq([ { "above" => 16, "below" => 16 } ] * count), "#{ending}, the #{name} page at #{width}"
          end
        end
      end
    end
  end
end

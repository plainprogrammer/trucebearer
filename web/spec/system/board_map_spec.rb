require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"
require_relative "../support/stylesheets"

# The board map in a browser: its layout at a phone's width, the colors the image is really painted in, and the way there and
# back (docs/architecture.md, "Reference map").
RSpec.describe "The board map", type: :system do
  include RulesHelpers
  include ResultsFixtures

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let(:token) { game.take_seat!("france").last }
  let(:position) do
    { units: [ [ :france, :army, :par ], [ :germany, :army, :mun ], [ :england, :fleet, :lon ] ],
      ownership: { "par" => "france", "mun" => "germany" }, season: "spring", phase: "movement" }
  end

  def sit_down
    game.open_phase.update_columns(position: rules_position(**position))
    visit "/games/#{id}/seat-link?token=#{token}"
    expect(page).to have_css("h1", text: "You hold France")
  end

  def rgb(hex) = "rgb(#{Contrast.rgb(hex).join(', ')})"

  def win!
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
  end

  # An over game has no open phase and a retired one takes no new seat, so the seat is taken first and sit_down is not used.
  def sit_down_after
    token
    yield
    visit "/games/#{id}/seat-link?token=#{token}"
    expect(page).to have_css("h1", text: "You hold France")
  end

  it "lays out at phone width: the picture as wide as the column, nothing sideways, every control a full target, zoom allowed" do
    with_viewport(390) do
      sit_down
      visit "/games/#{id}/board"
      expect(page).to have_css("img.board-map")
      expect(page).to have_css("h1", text: "Board map")

      measured = evaluate_script(<<~JS)
        (() => {
          const box = (el) => el.getBoundingClientRect();
          const image = document.querySelector("img.board-map");
          const main = document.querySelector("main");
          const style = getComputedStyle(main);
          return {
            image: box(image).width,
            column: box(main).width - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight),
            height: box(image).height,
            loaded: image.complete && image.naturalWidth > 0,
            sideways: document.documentElement.scrollWidth > document.documentElement.clientWidth,
            small: [...document.querySelectorAll("body a, body summary, body button")]
              .filter((el) => box(el).height < 43.5).map((el) => el.textContent.trim()),
            viewport: document.querySelector("meta[name='viewport']").content
          };
        })()
      JS

      expect(measured["image"]).to be_within(1).of(measured["column"])
      expect(measured["height"]).to be_within(2).of(measured["image"] * 937.5 / 1000)
      expect(measured["loaded"]).to be(true)
      expect(measured["sideways"]).to be(false)
      expect(measured["small"]).to eq([])
      expect(measured["viewport"]).not_to match(/user-scalable|maximum-scale/)
    end
  end

  it "keeps the words closed until they are asked for, and opens them without a script of the app's" do
    with_viewport(390) do
      sit_down
      visit "/games/#{id}/board"
      expect(page).to have_no_css("details.board-words[open]")

      find("details.board-words summary").click

      expect(page).to have_css("details.board-words[open] section[data-power='france']", text: "Army in Paris (PAR)")
      # A list hides what overflows it, so a clipped row never widens the page: each row's words are measured against the row.
      measured = evaluate_script(<<~JS)
        (() => {
          const rows = [...document.querySelectorAll("details.board-words .unit-row")];
          const right = (el) => el.getBoundingClientRect().right;
          return {
            rows: rows.length,
            clipped: rows.filter((row) => [...row.querySelectorAll(".unit-row__unit, .unit-row__unit *")].some((el) => right(el) > right(row) + 0.5))
              .map((row) => row.textContent.trim()),
            sideways: document.documentElement.scrollWidth > document.documentElement.clientWidth
          };
        })()
      JS
      expect(measured).to eq("rows" => 3, "clipped" => [], "sideways" => false)
    end
  end

  it "is painted in the intended colors: the tints beat the map's own rule, and every part of an icon takes its token" do
    sit_down
    visit "/games/#{id}/board"
    address = find("img.board-map")["src"]
    visit address
    expect(page).to have_css("#par", visible: :all)

    painted = evaluate_script(<<~JS)
      (() => {
        const of = (selector, property) => getComputedStyle(document.querySelector(selector))[property];
        const france = "g.map-unit[data-province='par']";
        const owned = "g.map-center[data-center='par']";
        const unowned = "g.map-center[data-center='bel']";
        return {
          tinted: of("#par", "fill"), unownedProvince: of("#bel", "fill"), noCenter: of("#bur", "fill"),
          silhouette: of(france + " .unit-icon__silhouette", "fill"), outline: of(france + " .unit-icon__silhouette", "stroke"),
          tile: of(france + " .unit-icon__tag-tile", "fill"), tileEdge: of(france + " .unit-icon__tag-tile", "stroke"),
          initial: of(france + " .unit-icon__tag-initial", "fill"),
          disk: of(owned + " .supply-center-icon__disk", "fill"), edge: of(owned + " .supply-center-icon__edge", "fill"),
          center: of(owned + " .supply-center-icon__center", "fill"),
          emptyDisk: of(unowned + " .supply-center-icon__disk", "fill"), emptyEdge: of(unowned + " .supply-center-icon__edge", "fill"),
          emptyCenter: of(unowned + " .supply-center-icon__center", "fill")
        };
      })()
    JS

    colors = BoardMap.colors
    france, white, ink, land = colors.values_at("power-france", "on-power", "text", "ice-pale").map { |hex| rgb(hex) }
    expect(painted).to eq(
      "tinted" => rgb(BoardMap.tint("france")), "unownedProvince" => land, "noCenter" => land,
      "silhouette" => france, "outline" => white, "tile" => white, "tileEdge" => france, "initial" => france,
      "disk" => france, "edge" => france, "center" => white,
      "emptyDisk" => white, "emptyEdge" => ink, "emptyCenter" => ink
    )
  end

  it "paints the abbreviations with their outline, none wider than the checks assume" do
    sit_down
    visit "/games/#{id}/board"
    address = find("img.board-map")["src"]
    visit address
    expect(page).to have_css("#par", visible: :all)

    labels = evaluate_script(<<~JS)
      [...document.querySelectorAll("#labels text")].map((label) => {
        const style = getComputedStyle(label);
        return { text: label.textContent, wide: label.getComputedTextLength(), size: parseFloat(style.fontSize),
                 fill: style.fill, stroke: style.stroke, line: parseFloat(style.strokeWidth), order: style.paintOrder };
      })
    JS

    ink, white = BoardMap.colors.values_at("text", "on-power").map { rgb(_1) }
    expect(labels.size).to eq(81)
    expect(labels.map { _1.values_at("fill", "stroke") }.uniq).to eq([ [ ink, white ] ])
    expect(labels.reject { _1["order"].start_with?("stroke") }).to eq([])
    expect(labels.reject { (_1["line"] - (_1["size"] * 0.2)).abs < 0.01 }).to eq([])
    expect(labels.reject { _1["wide"] <= (0.66 * _1["text"].length * _1["size"]) + 0.01 }).to eq([])
  end

  it "goes from the order screen to the map and back with the saved order still there" do
    with_viewport(390) do
      sit_down
      game.seats.find_by(power: "france").save_orders!(game.open_phase, { "par" => json_of(rules_order(:hold, :france, :par)) })
      visit "/games/#{id}/phases/1/orders"
      expect(page).to have_css(".unit-row__order", text: "Hold")

      click_link "See the board map"
      expect(page).to have_css("h1", text: "Board map")
      click_link "Back to your orders"

      expect(page).to have_css("h1", text: "Your orders")
      expect(page).to have_css(".unit-row__order", text: "Hold")
    end
  end

  { "a won game" => -> { win! }, "a game retired before it ended" => -> { game.retire! } }.each do |which, ending|
    it "shows the link on the seat page of #{which} as a full target that fits" do
      with_viewport(390) do
        sit_down_after { instance_exec(&ending) }
        expect(page).to have_link("See the board map")

        # A list hides what overflows it, so a clipped link never widens the page: the link is measured as well as the page.
        measured = evaluate_script(<<~JS)
          (() => {
            const link = document.querySelector("a.board-map-link");
            const box = link.getBoundingClientRect();
            const view = document.documentElement.clientWidth;
            return {
              full: box.height >= 43.5,
              clipped: link.scrollWidth > link.clientWidth,
              outside: box.left < 0 || box.right > view,
              sideways: document.documentElement.scrollWidth > view
            };
          })()
        JS

        expect(measured).to eq("full" => true, "clipped" => false, "outside" => false, "sideways" => false)
      end
    end
  end

  it "goes from an over game's seat page to the map and back, by the map's button and by Back" do
    with_viewport(390) do
      sit_down_after { win! }

      click_link "See the board map"
      expect(page).to have_css("h1", text: "Board map")
      expect(page).to have_css(".phase-header__title", text: /final board/i)
      click_link "Back to your seat"
      expect(page).to have_css("h1", text: "You hold France")

      click_link "See the board map"
      expect(page).to have_css("h1", text: "Board map")
      page.go_back

      # Waits for what only the seat page has, before it says what is gone.
      expect(page).to have_css("h1", text: "You hold France")
      expect(page).to have_link("See the board map")
      expect(page).to have_no_css("img.board-map")
    end
  end
end

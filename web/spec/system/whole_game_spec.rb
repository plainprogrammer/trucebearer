require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/whole_game"

# A whole game, from every seat: seven browsers at 360 pixels, one for each power, each with its own cookies. The host creates the
# game and holds England; six players join by code. Every order is entered through the pickers by the seat that owns it, every
# submit, reveal and draw through the app's own buttons. Each phone checks its own phase and duties, that no other seat's orders
# show before the reveal (docs/behavior/secrecy.md, "Order secrecy"), and every power's orders in the results after it.
RSpec.describe "A whole game, played from every seat", type: :system do
  include RulesHelpers
  include WholeGame

  let(:helpers) { ApplicationController.helpers }

  def game = Game.order(:id).last

  def seat_path = "/games/#{game.public_id}"

  # The host's browser signs in and creates the game holding England; the six others join by code; the host closes joining.
  def seat_the_table
    join_code = nil
    as(WholeGame::HOST) do
      sign_in_browser(host_account)
      visit "/games/new"
      click_button "England"
      expect(page).to have_css("h1", text: "Your game")
      join_code = find(".join-code").text.delete(" ")
    end
    (WholeGame::POWERS - [ WholeGame::HOST ]).each do |power|
      as(power) do
        visit "/join"
        fill_in "Game code", with: join_code
        click_button "Join"
        click_button power.capitalize
        expect(page).to have_css("h1", text: "You hold #{power.capitalize}")
      end
    end
    as(WholeGame::HOST) do
      visit "#{seat_path}/host"
      click_link "Close joining"
      click_button "Close joining"
      expect(page).to have_text("Joining is closed.")
    end
  end

  def as(power, &block) = Capybara.using_session(power) { with_viewport(360, &block) }

  # Plays one scripted phase: every seat enters and submits its orders, every seat checks it can see none of the others', and the
  # host reveals. Returns the resolved orders, for the next phase's results check.
  def play_phase(script, after: nil)
    phase = game.open_phase
    expect(phase.title).to eq(script[:title])
    position = phase.position
    orders = WholeGame::POWERS.to_h { |power| [ power, script[:orders].fetch(power, []).map { |line| [ line, resolve_order(position, power, line) ] } ] }
    duties = WholeGame::POWERS.to_h { |power| [ power, Duties.for(position, power) ] }

    WholeGame::POWERS.each do |power|
      as(power) do
        visit seat_path
        expect(page).to have_css(".phase-header__title", text: /\A#{Regexp.escape(script[:title])}\z/i)
        expect_results(after) if after
        if duties[power].idle?
          expect(orders[power]).to be_empty, "#{power} has nothing to order in #{script[:title]}, but the script gives it orders"
          duties[power].reasons.each { |reason| expect(page).to have_text(reason) }
          # A power whose dislodged units are all stuck has one line for each instead. A guard only: the script strands none.
          expect(page).to have_text("has nowhere to retreat", count: duties[power].disband_only_units.size)
          expect(page).to have_no_link("Enter orders")
        else
          enter_orders(power, orders[power], duties[power])
        end
      end
    end

    WholeGame::POWERS.each do |power|
      as(power) do
        visit seat_path
        within("#seat-status") do
          expect(page).to have_no_text("Not submitted")
          expect(page).to have_no_text("Absent")
          expect(page).to have_no_text("Not joined")
        end
        next if duties[power].idle?

        # The order screen shows this seat's own orders in words (the check can see words), and none of another seat's.
        visit "#{seat_path}/phases/#{phase.number}/orders"
        visible = find("main").text
        orders[power].each { |_line, hash| expect(visible).to include(secret_words(hash)) if secret_words(hash) }
        others = orders.except(power).values.flatten(1).map(&:last).filter_map { |hash| secret_words(hash) }
        others.each { |text| expect(visible).not_to include(text), "#{power} saw another seat's order before the reveal: #{text}" }
      end
    end

    as(WholeGame::HOST) do
      visit "#{seat_path}/host"
      click_link "Reveal orders"
      click_button "Reveal orders"
      expect(page).to have_css(".banner--info", text: "#{script[:title]} was revealed")
    end
    { title: script[:title], orders: orders }
  end

  # Every power's orders of the phase just revealed show on this phone's seat page.
  def expect_results(revealed)
    expect(page).to have_css("section[data-results] h2", text: "Results: #{revealed[:title]}")
    # There is no such section when this phone's power is the only one with results, as the one power that retreated is.
    open_section("other-powers") if page.has_css?("details#other-powers", wait: 0)
    within("section[data-results]") do
      revealed[:orders].each do |power, list|
        list.each do |_line, hash|
          expect(page).to have_css("section.result-group[data-power=#{power}]", text: words(hash))
        end
      end
    end
  end

  # One tap on a choice or a unit row, waiting for the page it leads to.
  def tap_and_see(element, heading)
    element.click
    expect(page).to have_css("h1", exact_text: heading)
  end

  def enter_orders(power, lines, duties)
    tap_and_see(find_link("Enter orders"), "Your orders")
    lines.each do |line, hash|
      step = parse_line(line)
      coast = ", #{OrderLabelHelper::COASTS.fetch(step.from_coast)}" if step.from_coast
      row = step.kind == :build ? "Build in #{label(step.destination)}" : "#{step.unit.capitalize} in #{label(step.order)}#{coast}"
      first = if step.kind == :build then "What to build?"
      elsif duties.order_kind == :disband then "Disband this unit?"
      else "What should it do?"
      end
      tap_and_see(find(".unit-row__unit", exact_text: row), first)
      case step.kind
      when :hold then choose_word("Hold")
      when :disband then choose_word("Disband")
      when :build then choose_word([ step.unit.capitalize, (", #{OrderChoices::COAST_WORDS.fetch(step.coast).downcase}" if step.coast) ].join)
      when :move, :retreat
        choose_word(step.kind == :move ? "Move" : "Retreat", leads: "#{step.kind.capitalize} where?")
        choose_province(step.destination)
        landed = find("h1", text: /\A(Your orders|Which coast\?|How does it get there\?)\z/).text
        if landed == "Which coast?"
          choose_word("#{OrderChoices::COAST_WORDS.fetch(step.coast)} (#{step.coast.upcase})")
        elsif landed == "How does it get there?"
          choose_word(step.via ? "By convoy" : "By land")
        end
      when :support
        choose_word("Support", leads: "Support which unit?")
        choose_province(step.target.last, leads: "Support it how?")
        step.destination ? choose_province(step.destination) : choose_word("Hold in place")
      when :convoy
        choose_word("Convoy", leads: "Convoy which army?")
        choose_province(step.target.last, leads: "Convoy it where?")
        choose_province(step.destination)
      end
      expect(page).to have_css("h1", exact_text: "Your orders")
      expect(page).to have_css(".unit-row", text: words(hash)) unless step.kind == :disband
    end
    if (shortfall = duties.shortfall(lines.size))
      expect(page).to have_text(shortfall)
    end
    click_button "Submit orders"
    expect(page).to have_css("#turn h2") # landed on the seat page
    expect(page).to have_css("#seat-status [data-power='#{power}'] .seat-status__state", text: "Submitted", exact_text: true)
    expect(game.seats.find_by(power: power).orders_for(game.open_phase).values.map(&:to_h)).to match_array(lines.map(&:last))
  end

  # A choice whose words are exactly these, with no province.
  # leads: the heading of the page the choice leads to, when it is not the last pick.
  def choose_word(words, leads: nil)
    choice = find(".picker__choice", exact_text: words)
    leads ? tap_and_see(choice, leads) : choice.click
  end

  # A choice that names this province, by its abbreviation (a unit or a destination).
  def choose_province(id, leads: nil)
    choice = find(".picker__choice", text: "(#{id.upcase})")
    leads ? tap_and_see(choice, leads) : choice.click
  end

  def label(id) = "#{RulesEngine.province_name(id)} (#{id.upcase})"

  # An order in the app's own words, as plain text, without the unit's remarks (a "needs a convoy" note) that a row may add.
  def words(hash) = Nokogiri::HTML.fragment(helpers.order_words(RulesEngine.load_order(hash), nil).to_s).text

  # Words that only this order would put on an order screen: its words, or for a build the home center it is in ("Build a fleet"
  # alone could be any power's). A hold or a disband reads the same for every unit, so it has none.
  def secret_words(hash)
    case hash["type"]
    when "hold", "disband" then nil
    when "build" then "Build in #{label(hash['at'])}"
    else words(hash)
    end
  end

  # The final standings, read from the table: power => [centers, units], or "Out".
  def standings
    all(".sc-table tbody tr").to_h do |row|
      cells = row.all("td").map(&:text)
      [ row.find("th").text.strip.downcase, cells == [ "Out" ] ? "Out" : cells.map(&:to_i) ]
    end
  end

  it "plays two years through every phase type, and the host declares a draw" do
    seat_the_table
    revealed = nil
    WholeGame::DRAW_GAME.each { |script| revealed = play_phase(script, after: revealed) }
    expect(game.open_phase.title).to eq("Spring 1903 · Movement")

    as(WholeGame::HOST) do
      visit "#{seat_path}/host"
      open_section("change-game")
      click_link "Declare a draw after Fall 1902 · Adjustment"
      click_button "Declare a draw"
      expect(page).to have_text("The game ended in a draw.")
    end

    expected = { "russia" => [ 8, 6 ], "austria" => [ 5, 5 ], "france" => [ 5, 4 ], "germany" => [ 5, 4 ],
                 "england" => [ 4, 4 ], "italy" => [ 4, 4 ], "turkey" => [ 2, 2 ] }
    WholeGame::POWERS.each do |power|
      as(power) do
        visit seat_path
        expect(page).to have_text("Game over: the table agreed a draw.")
        expect(page).to have_no_link("Enter orders")
        expect_results(revealed)
        expect(standings).to eq(expected)
      end
    end
  end

  it "plays a phase, then from a near-win position Russia takes an eighteenth center and wins" do
    seat_the_table
    revealed = play_phase(WholeGame::DRAW_GAME.first)

    # The one shortcut: the board a dozen years on, set through the models. Russia holds 17 centers and has a fleet next to Belgium.
    russia = %w[mos war sev stp rum bul swe nwy con ank smy bud vie tri ser gre ber]
    ownership = russia.to_h { |c| [ c, "russia" ] }.merge(
      %w[lon edi lvp].to_h { |c| [ c, "england" ] }, %w[bre par mar spa por].to_h { |c| [ c, "france" ] },
      %w[kie mun den hol].to_h { |c| [ c, "germany" ] }, %w[rom nap ven tun].to_h { |c| [ c, "italy" ] }
    )
    units = [ [ :russia, :fleet, :nth ], [ :russia, :army, :ber ], [ :russia, :army, :war ], [ :russia, :army, :vie ],
              [ :russia, :fleet, :con ], [ :russia, :army, :ser ], [ :england, :fleet, :lon ], [ :england, :army, :lvp ],
              [ :france, :army, :par ], [ :france, :fleet, :bre ], [ :germany, :army, :mun ], [ :germany, :fleet, :kie ],
              [ :italy, :army, :ven ], [ :italy, :fleet, :nap ] ]
    game.open_phase.update_columns(position: rules_position(units: units, ownership: ownership, season: "fall", year: 1905))

    final = { title: "Fall 1905 · Movement", orders: {
      "russia" => [ "F nth-bel", "A ber S A war-sil" ], "england" => [ "F lon-eng" ], "france" => [ "A par-bur" ],
      "germany" => [ "A mun H" ], "italy" => [ "F nap-ion" ]
    } }
    last = play_phase(final, after: revealed)
    expect(game).to be_over

    WholeGame::POWERS.each do |power|
      as(power) do
        visit seat_path
        expect(page).to have_text("Game over: Russia won with 18 supply centers.")
        expect(page).to have_no_link("Enter orders")
        expect_results(last)
        table = standings
        expect(table["russia"]).to eq([ 18, 6 ])
        expect(table.values_at("austria", "turkey")).to eq(%w[Out Out])
      end
    end
  end
end

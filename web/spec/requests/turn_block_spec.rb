require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# What the seat page says is asked now, and what the host is told (docs/behavior/orders.md, "The turn block").
RSpec.describe "The turn block", type: :request do
  include RulesHelpers
  include ResultsFixtures

  let!(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:england_seat_and_token) { game.take_seat!("england") }
  let!(:france_seat_and_token) { game.take_seat!("france") }
  let(:england) { england_seat_and_token.first }
  let(:france) { france_seat_and_token.first }
  let(:germany) { game.seats.find_by(power: "germany") }
  let(:phase) { game.current_phase }
  let!(:phone) { open_session.tap { |session| session.get "/games/#{id}/seat-link?token=#{england_seat_and_token.last}" } }

  def page_of(session, path = "/games/#{id}")
    session.get path
    Nokogiri::HTML5(session.response.body)
  end

  def turn(session = phone, path = "/games/#{id}") = page_of(session, path).at_css("#turn")

  def heading(node) = node.at_css("h2")&.text

  def lines(node) = node.css("p").map { |line| line.text.squish }

  def buttons(node) = node.css("a.button").map { |link| [ link.text, link["href"], link["class"] ] }

  def submit(*seats) = seats.each { |seat| seat.save_orders!(game.current_phase, {}, submit: true) }

  def set_position(**position) = phase.update_columns(position: rules_position(**position))

  # Seats the other four powers and submits for them, so no row reads "Not joined".
  def fill_table = submit(*%w[austria italy russia turkey].map { |power| game.take_seat!(power).first })

  let(:orders_path) { "/games/#{id}/phases/1/orders" }

  it "says it is the seat's turn, with the count and a primary Enter orders button" do
    block = turn

    expect(heading(block)).to eq("Your turn to order")
    expect(lines(block)).to eq([ "Order your units, then submit. 0 of 3 ordered." ])
    expect(buttons(block)).to eq([ [ "Enter orders", orders_path, "button" ] ])
  end

  it "counts the orders saved so far" do
    england.save_orders!(phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) })

    expect(lines(turn)).to eq([ "Order your units, then submit. 1 of 3 ordered." ])
  end

  it "puts the block under the phase header and before the results" do
    reveal_position!(game, units: [ %i[england army lon], %i[france army par], %i[germany army ber] ], orders: [])
    page = page_of(phone)
    nodes = page.css(".phase-header, #turn, section[data-results]")

    expect(nodes.map { |node| node["id"] || node["class"].split.first }).to eq([ "phase-header", "turn", "results" ])
  end

  it "says the orders are submitted while others are not, links down to the list and offers Change orders" do
    submit(england)
    page = page_of(phone)
    block = page.at_css("#turn")

    expect(heading(block)).to eq("Orders submitted")
    expect(lines(block)).to eq([ "Waiting for the others. You can change your orders until the host reveals. See who has submitted." ])
    expect(block.at_css("p a")["href"]).to eq("#who-has-submitted")
    expect(page.at_css("#who-has-submitted").text).to eq("Who has submitted")
    expect(buttons(block)).to eq([ [ "Change orders", orders_path, "button button--secondary" ] ])
  end

  it "says everyone has submitted to a seat that is not the host" do
    fill_table
    submit(england, france, germany)
    block = turn

    expect(heading(block)).to eq("Everyone has submitted")
    expect(lines(block)).to eq([ "Waiting for the host to reveal." ])
    expect(buttons(block)).to eq([ [ "Change orders", orders_path, "button button--secondary" ] ])
  end

  it "says everyone else has submitted to the last seat" do
    fill_table
    submit(france, germany)
    block = turn

    expect(heading(block)).to eq("Everyone else has submitted")
    expect(lines(block)).to eq([ "Order your units, then submit. 0 of 3 ordered." ])
    expect(buttons(block).map(&:first)).to eq([ "Enter orders" ])
  end

  it "says the table is waiting for your orders to a host who is last" do
    submit(england, france)
    block = turn(host)

    expect(heading(block)).to eq("The table is waiting for your orders")
    expect(buttons(block).map(&:first)).to eq([ "Enter orders" ])
  end

  it "tells the host the table is waiting, with one tap to the host page and a link to the host's own orders" do
    fill_table
    submit(england, france, germany)
    block = turn(host)

    expect(heading(block)).to eq("The table is waiting for you")
    expect(lines(block)).to eq([ "No one is left to submit. Reveal when you're ready. Change your own orders" ])
    expect(block.at_css("p a")["href"]).to eq(orders_path)
    expect(buttons(block)).to eq([ [ "Go to host controls", "/games/#{id}/host", "button" ] ])
  end

  it "gives an idle host the reason first, and no link to orders" do
    set_position(units: [ %i[england army lon], %i[france army par] ])
    submit(england, france)
    block = turn(host)

    expect(heading(block)).to eq("The table is waiting for you")
    expect(lines(block)).to eq([ "You have no units.", "No one is left to submit. Reveal when you're ready." ])
    expect(block.css("p a")).to be_empty
    expect(buttons(block).map(&:first)).to eq([ "Go to host controls" ])
  end

  describe "a seat with nothing to order" do
    it "says so with the reason and no button in a movement phase" do
      set_position(units: [ %i[germany army ber], %i[france army par] ])
      block = turn

      expect(heading(block)).to eq("Nothing to order")
      expect(lines(block)).to eq([ "You have no units.", "Wait for the host to reveal." ])
      expect(buttons(block)).to be_empty
    end

    it "says so in a retreat phase" do
      set_position(units: [ %i[germany army vie] ], dislodged: [ %i[austria army vie boh] ], phase: "retreat")

      expect(lines(turn)).to eq([ "None of your units was dislodged.", "Wait for the host to reveal." ])
    end

    it "says so in an adjustment phase" do
      set_position(units: [ %i[england fleet lon] ], ownership: { lon: :england }, season: "fall", phase: "adjustment")

      expect(lines(turn)).to eq([ "You have no builds or disbands due.", "Wait for the host to reveal." ])
    end
  end

  describe "the words for each kind of phase" do
    it "orders dislodged units" do
      set_position(units: [ %i[germany army yor] ], dislodged: [ %i[england army lon yor] ], phase: "retreat")

      expect(lines(turn)).to eq([ "Order your dislodged units, then submit. 0 of 1 ordered." ])
    end

    it "chooses builds" do
      set_position(units: [ %i[england fleet nth] ], ownership: { lon: :england, edi: :england, lvp: :england }, season: "fall", phase: "adjustment")

      expect(lines(turn)).to eq([ "Choose your builds, then submit. 0 of 2 chosen." ])
    end

    it "chooses disbands" do
      set_position(units: [ %i[england fleet nth], %i[england army yor] ], ownership: { lon: :england }, season: "fall", phase: "adjustment")

      expect(lines(turn)).to eq([ "Choose your disbands, then submit. 0 of 1 chosen." ])
    end
  end

  it "draws no block in a retired game" do
    host.post "/games/#{id}/host/retire"

    expect(turn).to be_nil
  end

  it "draws no block in an over game" do
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })

    expect(turn).to be_nil
  end

  it "has no Skip to orders link, no Keep this page sentence and no count line" do
    reveal_position!(game, units: [ %i[england army lon], %i[france army par], %i[germany army ber] ], orders: [])
    text = page_of(phone).at_css("main").text

    expect(text).not_to include("Skip to orders")
    expect(text).not_to include("Keep this page")
    expect(text).not_to match(/units ordered/)
  end

  it "gives a seat that is not the host no host words and no link to the host page, in any state" do
    fill_table
    states = {
      "Your turn to order" => -> { },
      "Orders submitted" => -> { submit(england) },
      "Everyone has submitted" => -> { submit(france, germany) },
      "Everyone else has submitted" => -> { england.save_orders!(phase, { "lon" => json_of(move(:england, :lon, :nth)) }) },
      "Nothing to order" => -> { set_position(units: [ [ :france, :army, :par ], [ :germany, :army, :mun ] ]) }
    }

    states.each do |expected, reach|
      reach.call
      page = page_of(phone)

      expect(heading(page.at_css("#turn"))).to eq(expected)
      expect(page.text).not_to include("The table is waiting")
      expect(page.css("a[href='/games/#{id}/host']")).to be_empty
    end
  end

  it "draws the rows the block was made from, its own address and a polite live region" do
    submit(france)
    page = page_of(phone)
    block = page.at_css("#turn")
    rows = page.css("#seat-status li").map { |row| "#{row['data-power']}:#{row.at_css('.seat-status__state').text}" }

    expect(block["data-turn-block-rows-value"]).to eq(rows.join("|"))
    expect(block["data-turn-block-phase-value"]).to eq("1")
    expect(block["data-turn-block-url-value"]).to eq("/games/#{id}")
    expect(block["aria-live"]).to eq("polite")
  end

  # Seats are held by England, France and the German host, so four rows read "Not joined"
  # (docs/behavior/orders.md, "The turn block").
  describe "before the table has joined" do
    let(:heading_text) { "Not everyone has joined" }
    let(:host_line) { "Everyone who has joined has submitted. If you reveal now, the first turn plays without the rest." }
    let(:player_line) { "Everyone who has joined has submitted. Waiting for the host to reveal." }
    let(:host_path) { "/games/#{id}/host" }

    def expect_host_page_to_say_filling
      block = turn(host, host_path)

      expect(heading(block)).to eq(heading_text)
      expect(lines(block)).to eq([ host_line ])
      expect(buttons(block)).to eq([ [ "Review and reveal", "/games/#{id}/host/phases/1/reveal", "button" ] ])
    end

    # A player's page also carries none of the host's words and no link to the host page.
    def expect_player_page_to_say_joined_in
      page = page_of(phone)
      block = page.at_css("#turn")

      expect(heading(block)).to eq("Orders submitted")
      expect(lines(block)).to eq([ player_line ])
      expect(buttons(block)).to eq([ [ "Change orders", orders_path, "button button--secondary" ] ])
      expect(page.text).not_to include(heading_text, "If you reveal now")
      expect(page.css("a[href='#{host_path}']")).to be_empty
    end

    it "tells the host on the host page who has not joined, not that the table is waiting" do
      submit(england, france, germany)

      expect_host_page_to_say_filling
    end

    it "says the same on the host's seat page, with the link to the host's own orders" do
      submit(england, france, germany)
      block = turn(host)

      expect(heading(block)).to eq(heading_text)
      expect(lines(block)).to eq([ "#{host_line} Change your own orders" ])
      expect(block.at_css("p a")["href"]).to eq(orders_path)
      expect(buttons(block)).to eq([ [ "Go to host controls", host_path, "button" ] ])
    end

    it "gives an idle host the reason first, and no link to orders" do
      set_position(units: [ %i[england army lon], %i[france army par], %i[austria army vie] ])
      submit(england, france)
      block = turn(host)

      expect(heading(block)).to eq(heading_text)
      expect(lines(block)).to eq([ "You have no units.", host_line ])
      expect(block.css("p a")).to be_empty
      expect(buttons(block)).to eq([ [ "Go to host controls", host_path, "button" ] ])
    end

    it "tells a player who has submitted that those who joined are in" do
      submit(england, france, germany)

      expect_player_page_to_say_joined_in
    end

    it "tells the last player it is their turn, not that everyone else has submitted" do
      submit(france, germany)
      block = turn

      expect(heading(block)).to eq("Your turn to order")
      expect(lines(block)).to eq([ "Order your units, then submit. 0 of 3 ordered." ])
      expect(buttons(block).map(&:first)).to eq([ "Enter orders" ])
    end

    it "says the same in a first turn the host reopened" do
      phase.reveal!
      host.post "/games/#{id}/host/phases/1/reopen"
      expect(game.current_phase.number).to eq(1)
      submit(england, france, germany)

      expect_host_page_to_say_filling
    end

    it "says the usual words in a later turn, where the rows read Absent" do
      phase.reveal! # from the starting board, so the powers nobody holds keep their units
      submit(england, france, germany)
      page = page_of(phone)

      expect(page.css("#seat-status li").map { |row| row.at_css(".seat-status__state").text }).to include("Absent")
      expect(heading(page.at_css("#turn"))).to eq("Everyone has submitted")
      expect(heading(turn(host, host_path))).to eq("The table is waiting for you")
    end

    it "says the same words after joining is closed" do
      submit(england, france, germany)
      game.close_joining!

      expect_host_page_to_say_filling
      expect_player_page_to_say_joined_in
    end
  end

  describe "on the host page" do
    let(:host_path) { "/games/#{id}/host" }

    it "tells the host the table is waiting, above the results, with Review and reveal" do
      reveal_position!(game, units: [ %i[england army lon], %i[france army par], %i[germany army ber] ], orders: [])
      submit(england, france, germany)
      page = page_of(host, host_path)
      block = page.at_css("#turn")

      expect(heading(block)).to eq("The table is waiting for you")
      expect(lines(block)).to eq([ "No one is left to submit." ])
      expect(buttons(block)).to eq([ [ "Review and reveal", "/games/#{id}/host/phases/2/reveal", "button" ] ])
      expect(page.css("#turn, section[data-results]").map { |node| node["id"] || "results" }).to eq(%w[turn results])
      expect(block["data-turn-block-url-value"]).to eq(host_path)
    end

    it "keeps the block's place, empty, while a row reads Not submitted" do
      submit(england, france)
      block = turn(host, host_path)

      expect(block.element_children).to be_empty
      expect(block["data-turn-block-rows-value"]).to include("germany:Not submitted")
    end

    it "draws no block for an over game" do
      host.post "/games/#{id}/host/retire"

      expect(turn(host, host_path)).to be_nil
    end

    it "reads the submissions once for the list and the block" do
      reads = []
      counter = ->(*, payload) { reads << payload[:sql] if payload[:sql].include?(%(FROM "submissions")) && !payload[:cached] }

      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { host.get host_path }

      expect(reads.size).to eq(1)
    end
  end

  it "reads the submissions once for the list and the block" do
    reads = []
    counter = ->(*, payload) { reads << payload[:sql] if payload[:sql].include?(%(FROM "submissions")) && !payload[:cached] }

    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { phone.get "/games/#{id}" }

    expect(reads.size).to eq(1)
  end
end

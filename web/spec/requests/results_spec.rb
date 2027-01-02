require "rails_helper"
require_relative "../support/results_fixtures"

# What a seat reads after the host reveals, and what it does not read before.
RSpec.describe "Results after the reveal", type: :request do
  include ResultsFixtures

  let!(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }
  let(:france_phone) do
    open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france.last } }
  end
  let(:host) { created.session }
  let(:hold) { ->(power, at) { { "format" => 1, "type" => "hold", "power" => power, "at" => at } } }

  def page(session) = Nokogiri::HTML5(session.response.body)

  def reveal(number = 1) = host.post("/games/#{id}/host/phases/#{number}/reveal")

  def stranger_body? = ->(response) { response.status == 404 && response.body.include?("We can't find that page.") }

  it "shows the Game over line above the last phase's rows only, once a won fall has been revealed" do
    reveal_position!(game, units: [], orders: [])
    owned = RulesEngine.supply_centers.first(RulesEngine.victory_centers).to_h { |center| [ center.to_sym, :germany ] }
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: owned)
    expect(game.phases.count).to eq(2)

    host.get "/games/#{id}/phases/2/results"
    expect(page(host).css("section[data-results] > div > [data-game-over]").map { |node| node.text.squish }).to eq([ "Game over: Germany won with 18 supply centers." ])
    host.get "/games/#{id}/phases/1/results"
    expect(page(host).css("[data-game-over]")).to be_empty
  end

  it "shows France's seat page England's order and the tag Succeeded once the host has revealed" do
    england = game.seats.find_by(power: "england")
    england.save_orders!(game.current_phase, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
    reveal

    france_phone.get "/games/#{id}"
    section = page(france_phone).at_css("section[data-results]")
    row = page(france_phone).css(".result-group[data-power=england] .result-row").find { |r| r.text.include?("Move to North Sea (NTH)") }

    expect(section).not_to be_nil
    expect(section.at_css("h2").text).to include("Spring 1901 · Movement")
    expect(row).not_to be_nil
    expect(row.at_css(".outcome-tag").text).to eq("Succeeded")
  end

  describe "the way back from a results page" do
    def blocks(session, path)
      session.get path
      page(session).css(".turn-block")
    end

    it "names the open phase above the results and leads the seat to its seat page" do
      reveal
      block = blocks(france_phone, "/games/#{id}/phases/1/results").first

      expect(block.at_css("h2").text).to eq("#{game.reload.current_phase.title} is open")
      expect(block.css("a.button").map { |link| [ link.text, link["href"], link["class"] ] }).to eq([ [ "Go to your seat", "/games/#{id}", "button" ] ])
      expect(page(france_phone).css(".turn-block, section[data-results]").map(&:name)).to eq(%w[section section])
      expect(page(france_phone).css("main > .stack > section").first["class"]).to include("turn-block")
    end

    it "offers none once the game is retired" do
      reveal
      host.post "/games/#{id}/host/retire"

      expect(blocks(france_phone, "/games/#{id}/phases/1/results")).to be_empty
    end

    it "offers none in a game that is over" do
      centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
      reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })

      expect(blocks(host, "/games/#{id}/phases/1/results")).to be_empty
    end

    it "is not on the host's results or on replaced results" do
      reveal
      expect(blocks(host, "/games/#{id}/host/phases/1/results")).to be_empty

      host.post "/games/#{id}/host/phases/1/reopen"
      reveal # replaced results are read once the phase has been revealed again
      expect(blocks(france_phone, "/games/#{id}/phases/1/replaced/1")).to be_empty
      expect(france_phone.response).to have_http_status(:ok)
    end
  end

  it "serves the player version on the phase's own URL, with a link back and no store header" do
    england = game.seats.find_by(power: "england")
    england.save_orders!(game.current_phase, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
    reveal

    france_phone.get "/games/#{id}/phases/1/results"
    results = page(france_phone)

    expect(france_phone.response).to have_http_status(:ok)
    expect(france_phone.response.headers["Cache-Control"]).to include("no-store")
    expect(results.at_css("h1").text).to eq("Results")
    expect(results.css(".result-group--reading")).to be_empty
    expect(results.at_css(".result-group[data-power=england] .outcome-tag").text).to eq("Succeeded")
    expect(results.at_css("a[href='/games/#{id}']")).to be_present
  end

  it "gives the stranger response for the open phase, a later one, 7, 01, 1.5 and abc" do
    reveal
    [ "2", "3", "7", "01", "1.5", "abc", "0" ].each do |number|
      path = "/games/#{id}/phases/#{number}/results"
      france_phone.get path
      stranger = open_session.tap { |session| session.get path }

      expect(stranger_body?.call(france_phone.response)).to be(true), number
      expect(comparable(france_phone.response, id)).to eq(comparable(stranger.response, id)), number
    end
  end

  it "has no results section, no Earlier results list and no reveal row before any reveal" do
    france_phone.get "/games/#{id}"
    host.get "/games/#{id}/host"

    [ france_phone, host ].each do |session|
      expect(page(session).css("section[data-results]")).to be_empty
      expect(session.response.body).not_to include("Earlier results")
    end
    host.get "/games/#{id}/history"
    expect(page(host).css("[data-timeline] li, [data-event-log] li")).to be_empty
  end

  it "puts the Enter orders button above the seat page's results, so no skip link is needed" do
    reveal
    france_phone.get "/games/#{id}"
    nodes = page(france_phone).css("#turn a.button, section[data-results]")

    expect(nodes.map(&:name)).to eq(%w[a section])
    expect(nodes.first.text).to eq("Enter orders")
    expect(page(france_phone).css("section[data-results] a.button")).to be_empty
  end

  it "lists earlier phases newest first with links that work, and none with one revealed phase" do
    reveal
    france_phone.get "/games/#{id}"
    expect(france_phone.response.body).not_to include("Earlier results")

    reveal(2)
    france_phone.get "/games/#{id}"
    section = page(france_phone).at_css("section[data-results]")
    links = section.css("ul.list a").map { |link| [ link.text, link["href"] ] }

    expect(section.at_css("h2").text).to include("Fall 1901")
    expect(links).to eq([ [ "Spring 1901 · Movement", "/games/#{id}/phases/1/results" ] ])
    france_phone.get links.first.last
    expect(france_phone.response).to have_http_status(:ok)
    expect(page(france_phone).at_css("section[data-results] h2").text).to include("Spring 1901")
  end

  it "gives the host no Earlier results list: each revealed phase is a row of the history page, a link that works" do
    reveal
    reveal(2)
    host.get "/games/#{id}/host"
    doc = page(host)

    expect(host.response.body).not_to include("Earlier results")
    expect(doc.at_css("[data-history]")).to be_nil
    expect(doc.at_css("[data-seat-history]")).to be_nil
    expect(doc.at_css("section[data-results] h2").text).to include("Fall 1901") # the latest phase's results section is still drawn
    host.get "/games/#{id}/history"
    links = page(host).css("[data-timeline] > li > a").map { |link| [ link.text.squish.sub(/ \d{1,2}:\d{2} [AP]M [A-Z]+\z/, ""), link["href"] ] }
    expect(links).to eq([ [ "Fall 1901 · Movement revealed", "/games/#{id}/host/phases/2/results" ], [ "Spring 1901 · Movement revealed", "/games/#{id}/host/phases/1/results" ] ]) # newest first
    links.each do |_, href|
      host.get href
      expect(host.response).to have_http_status(:ok)
    end
    france_phone.get "/games/#{id}"
    expect(france_phone.response.body).to include("Earlier results") # the seat page keeps its list
  end

  describe "the four views of a revealed phase" do
    let(:views) do
      -> { { "seat page" => [ france_phone, "/games/#{id}" ], "host page" => [ host, "/games/#{id}/host" ],
             "seat results" => [ france_phone, "/games/#{id}/phases/1/results" ], "host results" => [ host, "/games/#{id}/host/phases/1/results" ] } }
    end

    def each_view
      views.call.each do |name, (session, path)|
        session.get path
        yield name, session
      end
    end

    it "draws a retreat-phase result, each row with the word of its result" do
      retreat = rules_position(units: [ %i[turkey army ser], %i[italy army gre], %i[russia army vie], %i[germany army tyr], %i[germany army bur] ],
                               phase: "retreat",
                               dislodged: [ %i[austria army ser bul], %i[austria army gre bul], %i[austria army vie gal], %i[italy army tyr mun], %i[france army bur mun] ])
      to = ->(at, province) { rules_order(:retreat, :austria, at, destination: { "province" => province.to_s, "coast" => nil }) }
      orders = [ to.(:ser, :alb), to.(:gre, :alb), to.(:vie, :boh), rules_order(:disband, :france, :bur) ]
      revealed_phase_with_result(game, RulesEngine.adjudicate(retreat, orders), position: retreat)
      each_view do |name, session|
        expect(session.response.status).to eq(200), name
        rows = page(session).css(".result-row").map { |row| [ row["data-province"], row.css(".outcome-tag").map(&:text) ] }
        expect(rows).to match_array([ [ "ser", [ "Bounced" ] ], [ "gre", [ "Bounced" ] ], [ "vie", [ "Succeeded" ] ], [ "bur", [ "Disbanded" ] ], [ "tyr", [ "Disbanded" ] ] ]), name
      end
    end

    it "draws an adjustment-phase result with succeeded, ignored and refused builds and two disbands" do
      adjustment = rules_position(units: [ %i[england fleet nth], %i[france army par], %i[france army mar] ],
                                  ownership: { lon: :england, lvp: :england, edi: :england }, season: "fall", phase: "adjustment")
      build = ->(at) { rules_order(:build, :england, at, unit_type: "army", coast: nil) }
      orders = [ build.(:lon), build.(:lvp), build.(:edi), build.(:wal), rules_order(:disband, :france, :par) ]
      revealed_phase_with_result(game, RulesEngine.adjudicate(adjustment, orders), position: adjustment)
      each_view do |name, session|
        expect(session.response.status).to eq(200), name
        words = page(session).css(".result-row").map { |row| row.css(".outcome-tag").map(&:text) }.flatten
        england = [ "Succeeded", "Succeeded", "Not carried out", "Not a legal order" ]
        france_group = [ "Disbanded", "Disbanded" ]
        # Both of France's views are France's phone, so its own group comes first there.
        expect(words).to eq(name.start_with?("seat") ? france_group + england : england + france_group), name
      end
    end

    it "shows no practice note on any results view" do
      revealed_phase_with(game, outcomes: [ [ hold.("england", "lon"), :held, true, false ] ])
      each_view do |name, session|
        expect(page(session).css(".practice-note")).to be_empty, name
        expect(page(session).text).not_to include("Practice results"), name
      end
    end

    it "shows one paradox banner for a paradox result and none otherwise" do
      revealed_phase_with(game, outcomes: [], paradox: true)
      each_view do |name, session|
        expect(page(session).css("section[data-results] [data-paradox]").size).to eq(1), name
        expect(page(session).at_css("section[data-results] [data-paradox]").text).not_to include("can't be trusted"), name
        expect(page(session).css("section[data-results]").text).not_to match(/official|licensed|authorized|confirmed|verified|\bfinal\b|real results/i), name
      end

      other = create_game(power: "england")
      revealed_phase_with(other.game, outcomes: [])
      other.session.get "/games/#{other.game.public_id}/host"
      expect(page(other.session).css("[data-paradox]")).to be_empty
    end

    it "says nothing that calls the results real or official" do
      revealed_phase_with(game, outcomes: [ [ hold.("england", "lon"), :held, true, false ] ])
      each_view do |name, session|
        text = page(session).css("section[data-results]").text
        expect(text).not_to match(/official|licensed|authorized|confirmed|verified|\bfinal\b|real results/i), name
        expect(text).not_to include("Practice results"), name
      end
    end
  end

  it "answers the stranger page on both results routes for the open phase, and for a stranger once revealed" do
    stranger = open_session
    [ "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results" ].each do |path|
      [ france_phone, stranger ].each do |session|
        session.get path
        expect(stranger_body?.call(session.response)).to be(true), path
      end
    end

    reveal
    [ "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results" ].each do |path|
      stranger.get path
      expect(stranger_body?.call(stranger.response)).to be(true), path
    end
  end
end

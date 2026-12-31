require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Over HTTP: the board map's page and image, who may have them, what they say, and the links to them from the order screen
# and from the seat page of an over game (docs/architecture.md, "Reference map").
RSpec.describe "The board map", type: :request do
  include RulesHelpers
  include ResultsFixtures

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let(:path) { "/games/#{id}/board" }
  let(:orders_path) { "/games/#{id}/phases/1/orders" }
  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers) }

  def page(session = host) = Nokogiri::HTML5(session.response.body)

  def phone_for(token) = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: token } }

  def france_phone = @france_phone ||= phone_for(france_and_token.last)

  def fingerprint = BoardMap.new(Game.find(game.id).map_board.position).fingerprint

  def image_path(print = fingerprint) = "#{path}/#{print}.svg"

  def directives(response) = response.headers["Cache-Control"].split(",").map(&:strip).sort

  def stranger_page?(response) = response.status == 404 && response.body.include?("We can't find that page.")

  # Replaces the open phase's position after revealing phase 1, as a host's board edit would.
  def open_with!(position)
    game.open_phase.reveal!
    game.open_phase.update_columns(position: position)
  end

  def spring_retreat
    rules_position(phase: "retreat", units: [ [ :germany, :army, :par ] ], dislodged: [ [ :france, :army, :par, :bur ] ],
                   ownership: { "par" => "france" })
  end

  def words(session = host) = page(session).at_css("details.board-words")

  describe "the page" do
    it "shows the heading, the phase, the image, the legend, the words and the way back, in that order" do
      host.get path

      expect(host.response).to have_http_status(:ok)
      main = page.at_css("main")
      expect(main.at_css("h1").text).to eq("Board map")
      expect(main.at_css(".phase-header__title").text).to eq("Spring 1901 · Movement")
      order = main.css("h1, .phase-header, img.board-map, h2#board-legend, details.board-words").map(&:name)
      expect(order).to eq(%w[h1 div img h2 details])
      expect(main.css("h2#board-legend + p .power-badge").map(&:text)).to eq(PowerBadgeHelper::POWER_NAMES.values)
      expect(main.text).to include("A ringed dot is a supply center: it takes the color of the power that owns it, and is white when nobody does.")
      expect(page.css(".app-actions a").map { |a| [ a.text.strip, a["href"] ] }).to eq([ [ "Back to your orders", orders_path ] ])
    end

    it "points its image at the current board's address, with words that say the board is written below" do
      host.get path

      image = page.at_css("img.board-map")
      expect(image["src"]).to eq(image_path)
      expect(image["alt"]).to eq("The board, Spring 1901 · Movement. The same board is written in words below.")
    end

    it "is not stored or kept by Turbo, and hears of a reveal" do
      host.get path

      expect(host.response.headers["Cache-Control"]).to include("no-store")
      expect(page.at_css("meta[name='turbo-cache-control']")["content"]).to eq("no-cache")
      expect(page.at_css("turbo-cable-stream-source#results-stream")).to be_present
      expect(page.css("script:not([type='importmap']):not([type='module'])")).to be_empty
    end

    it "shows no seat's orders, submitted state or count: the page is the same before and after that seat saves and submits" do
      france_phone.get path
      before = france_phone.response.body.gsub(/name="csrf-token" content="[^"]*"/, "")

      france.save_orders!(game.open_phase, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
      france_phone.get path

      expect(france_phone.response.body.gsub(/name="csrf-token" content="[^"]*"/, "")).to eq(before)
    end

    it "mentions the dislodged mark only when a unit is dislodged" do
      host.get path
      expect(page.text).not_to include("A dashed red ring")

      open_with!(spring_retreat)
      host.get path

      expect(page.text).to include("A dashed red ring marks a dislodged unit.")
      expect(words.text).to include("Army in Paris (PAR), dislodged")
    end

    it "draws the step-in bar as the seat page does" do
      host.post "/games/#{id}/host/seats/france/phases/1/step-in"
      host.get path

      expect(page.at_css("main").text).to include("Still stepped into France's seat.")
      expect(page.css("main form[action='/games/#{id}/host/seats/france/step-in']")).not_to be_empty
    end
  end

  describe "the board in words" do
    before do
      open_with!(rules_position(units: [ %i[germany army mun], [ :russia, :fleet, :stp, :nc ], %i[france army par] ],
                                ownership: { "mun" => "germany", "ber" => "germany", "par" => "france" }))
      host.get path
    end

    def part(power) = words.at_css("section[data-power='#{power}']")

    it "lists each power's units with type, place, abbreviation and coast, and its supply centers" do
      expect(words.at_css("summary").text).to eq("The board in words")
      expect(words["open"]).to be_nil
      expect(words.css("section[data-power]").map { |s| s["data-power"] }).to eq(PowerBadgeHelper::POWER_NAMES.keys)
      expect(part("russia").css(".unit-row__unit").map(&:text)).to eq([ "Fleet in St Petersburg (STP), north coast" ])
      expect(part("germany").text.squish).to include("Army in Munich (MUN)", "Supply centers: Berlin (BER), Munich (MUN)")
      expect(part("italy").text.squish).to include("No units or supply centers.")
    end

    it "says when a power with units owns no supply center" do
      expect(part("russia").css("p").map(&:text)).to include("No supply centers.")
    end

    it "leaves out the unowned line when every supply center has an owner" do
      game.open_phase.update_columns(position: rules_position(units: [], ownership: RulesEngine.supply_centers.to_h { |c| [ c.to_s, "italy" ] }))
      host.get path

      expect(words.at_css("section[data-unowned]")).to be_nil
    end

    it "then lists the supply centers nobody owns" do
      unowned = words.at_css("section[data-unowned]").text.squish

      expect(unowned).to start_with("Supply centers nobody owns: ")
      expect(unowned).to include("London (LON)")
      expect(unowned).not_to include("Paris (PAR)")
    end
  end

  describe "a game with no phase open" do
    it "says Final board and goes back to the seat after a solo victory" do
      reveal_position!(game, units: [ %i[germany army mun] ], orders: [], season: "fall", phase: "retreat",
                             ownership: centers.to_h { |center| [ center, :germany ] })
      host.get path

      expect(page.at_css(".phase-header__title").text).to eq("Final board")
      expect(page.at_css("img.board-map")["alt"]).to eq("The final board. The same board is written in words below.")
      expect(page.css(".app-actions a").map { |a| [ a.text.strip, a["href"] ] }).to eq([ [ "Back to your seat", "/games/#{id}" ] ])
      expect(page.at_css("turbo-cable-stream-source#results-stream")["signed-stream-name"]).to eq(stream_name_of("/games/#{id}"))
    end

    it "says Final board after a draw, without dislodged units, and listens for a reopening" do
      open_with!(spring_retreat)
      game.declare_draw!(1)
      host.get path

      expect(page.at_css(".phase-header__title").text).to eq("Final board")
      expect(words.text).not_to include("dislodged")
      expect(page.at_css("turbo-cable-stream-source#results-stream")["signed-stream-name"]).to eq(stream_name_of("/games/#{id}"))
    end

    it "shows the unrevealed board of a retired game, and listens for nothing" do
      open_with!(spring_retreat)
      game.retire!
      host.get path

      expect(page.at_css(".phase-header__title").text).to eq("Final board")
      expect(words.text).to include("dislodged")
      expect(page.at_css("turbo-cable-stream-source")).to be_nil
      host.get image_path
      expect(host.response).to have_http_status(:ok)
    end

    # The stream the seat page names, which the map page of the same ended game names too.
    def stream_name_of(address)
      host.get address
      name = page.at_css("turbo-cable-stream-source#results-stream")["signed-stream-name"]
      host.get path
      name
    end
  end

  describe "the image" do
    it "is the drawing of the current board, kept by the phone alone, for good" do
      host.get image_path

      expect(host.response).to have_http_status(:ok)
      expect(host.response.media_type).to eq("image/svg+xml")
      expect(directives(host.response)).to eq(%w[immutable max-age=31536000 private])
      expect(host.response.body).to eq(BoardMap.new(game.current_phase.position).svg)
    end

    it "is the same bytes for every seat, whatever any seat has ordered" do
      host.get image_path
      before = host.response.body
      france.save_orders!(game.open_phase, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
      game.seats.find_by(power: "germany").save_orders!(game.open_phase, { "mun" => json_of(rules_order(:hold, :germany, :mun)) })

      [ host, france_phone ].each do |seat|
        seat.get image_path
        expect(seat.response.body).to eq(before)
      end
    end

    it "holds no game id, game name, phase title or power a seat took" do
      host.get image_path

      expect(host.response.body).not_to include(id, "Spring 1901", "Movement")
    end

    it "redirects a seat from any other fingerprint to the current one, without drawing or reading the cache" do
      current = image_path
      expect_any_instance_of(BoardMap).not_to receive(:cached_svg)
      expect(Rails.cache).not_to receive(:read)

      [ "0" * 64, "old", "not.a.hash", "%27%3Cscript%3E" ].each do |other|
        host.get "#{path}/#{other}.svg"

        expect(host.response).to have_http_status(:see_other), other
        expect(host.response.location).to end_with(current)
        expect(host.response.headers["Cache-Control"]).to include("no-store")
        expect(host.response.headers["Cache-Control"]).not_to include("immutable")
      end
    end

    it "draws once for two requests of the same board" do
      host.get image_path
      expect_any_instance_of(BoardMap).not_to receive(:svg)

      france_phone.get image_path

      expect(france_phone.response).to have_http_status(:ok)
    end

    it "reads the board once for each request" do
      current = image_path
      [ path, current ].each do |address|
        reads = 0
        allow_any_instance_of(Game).to receive(:map_board).and_wrap_original { |original| (reads += 1) && original.call }

        host.get address

        expect(reads).to eq(1), address
      end
    end

    %i[read write].each do |step|
      it "is drawn without the cache when the cache's #{step} raises, with the same headers and one warning" do
        current = image_path
        allow(Rails.cache).to receive(step).and_call_original
        allow(Rails.cache).to receive(step).with(a_string_starting_with("board-map/"), any_args).and_raise(IOError, "secret detail")
        expect(Rails.logger).to receive(:warn).with("Board map cache failed: IOError").once

        host.get current

        expect(host.response).to have_http_status(:ok)
        expect(host.response.body).to eq(BoardMap.new(game.current_phase.position).svg)
        expect(directives(host.response)).to eq(%w[immutable max-age=31536000 private])
      end
    end
  end

  describe "who may have them" do
    let(:missing) { GameFlow::MISSING_ID }
    let(:seatless_host) { sign_in_session(created.account).first }
    # A refusal deletes a failing cookie, so each request with one is made by a fresh phone.
    def strangers
      old = france_and_token.last
      game.reissue_seat!(france)
      other = create_game.session
      { "no cookie" => -> { open_session }, "a junk cookie" => -> { junk_session(id) }, "another game's seat" => -> { other },
        "a reissued seat's old cookie" => lambda do
          open_session.tap { |phone| phone.cookies["seat_#{id}"] = signed_cookie_value("seat_#{id}", old) }
        end,
        "a signed-in host with no seat" => -> { seatless_host } }
    end

    it "answers everyone with no right to the seat page as a stranger, whatever they accept, and draws and reads nothing" do
      current = image_path
      addresses = [ path, current, "#{path}/#{'0' * 64}.svg" ]
      people = strangers
      expect_any_instance_of(Game).not_to receive(:map_board)
      expect(BoardMap).not_to receive(:new)
      expect(Rails.cache).not_to receive(:read)

      people.each do |who, phone|
        addresses.product([ "image/svg+xml", "text/html" ]).each do |address, accept|
          [ address, address.sub(id, missing) ].each do |asked|
            person = phone.call
            person.get asked, headers: { "Accept" => accept }
            expect(stranger_page?(person.response)).to be(true), "#{who} #{accept} #{asked} got #{person.response.status}"
          end
        end
      end
    end

    it "gives the same page for a game that exists and one that does not" do
      [ "", "/#{'0' * 64}.svg" ].each do |suffix|
        there = open_session.tap { |session| session.get "#{path}#{suffix}" }
        nowhere = open_session.tap { |session| session.get "/games/#{missing}/board#{suffix}" }

        expect(comparable(there.response, id)).to eq(comparable(nowhere.response, missing))
      end
    end

    it "sends a host holding another seat's cookie to the step-in confirmation, and drops that cookie" do
      current = image_path
      [ path, current ].each do |address|
        phone = sign_in_session(created.account).first
        phone.cookies["seat_#{id}"] = signed_cookie_value("seat_#{id}", france_and_token.last)

        phone.get address

        expect(phone.response).to have_http_status(:see_other), address
        expect(phone.response.location).to end_with("/games/#{id}/host/seats/france/phases/1/step-in")
        expect(phone.cookies["seat_#{id}"]).to be_blank
      end
    end
  end

  describe "the link on the order screen" do
    def link(session = host) = page(session).css("main a[href='#{path}']")

    it "stands above the unit rows, outside the action area, and leads back to the orders as saved" do
      host.put orders_path, params: { orders: { "mun" => json_of(rules_order(:hold, :germany, :mun)) } }
      host.get orders_path

      expect(link.map(&:text)).to eq([ "See the board map" ])
      expect(link.first["class"]).to eq("button button--secondary board-map-link")
      expect(page.css(".app-actions a[href='#{path}']")).to be_empty
      html = page.at_css("main").inner_html
      expect(html.index(path)).to be < html.index("unit-row")

      host.get path
      host.get page.at_css(".app-actions a")["href"]
      expect(page.at_css("main").text).to include("Hold")
    end

    it "stands after the reasons when there is nothing to order" do
      open_with!(rules_position(units: [ %i[germany army vie] ], dislodged: [ %i[austria army vie boh] ], phase: "retreat"))
      host.get "/games/#{id}/phases/2/orders"

      expect(page.css(".unit-row")).to be_empty
      expect(link.size).to eq(1)
    end

    it "is not on a stepped-in order screen" do
      host.post "/games/#{id}/host/seats/france/phases/1/step-in"
      host.get "/games/#{id}/host/seats/france/phases/1/orders"

      expect(host.response).to have_http_status(:ok)
      expect(page.css("a[href='#{path}']")).to be_empty
    end
  end

  describe "the link on the seat page" do
    let(:seat_path) { "/games/#{id}" }

    def seat_page
      france_phone.get seat_path
      expect(france_phone.response).to have_http_status(:ok)
      page(france_phone)
    end

    def win!
      reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat",
                             ownership: centers.to_h { |center| [ center, :germany ] })
    end

    def draw!
      game.open_phase.reveal!
      game.declare_draw!(1)
    end

    # The one link, and where the given marks fall around it in the page's source.
    def expect_link_between(found, after:, before:)
      links = found.css("main a[href='#{path}']")
      expect(links.map { |a| [ a.text, a["class"] ] }).to eq([ [ "See the board map", "button button--secondary board-map-link" ] ])
      expect(found.css(".app-actions a[href='#{path}']")).to be_empty
      html = found.at_css("main").inner_html
      at = html.index(%(href="#{path}"))
      after.each { |mark| expect(html.index(mark)).to be < at, mark }
      before.each { |mark| expect(html.index(mark)).to be > at, mark }
    end

    %i[win! draw!].each do |ending|
      it "links a game ended by #{ending} after the standings and before the results" do
        send(ending)

        expect_link_between(seat_page, after: [ "data-game-over", "sc-table" ], before: [ "data-results" ])
      end

      it "links a game ended by #{ending} and then retired" do
        send(ending)
        game.retire!

        expect_link_between(seat_page, after: [ "data-retired", "data-game-over", "sc-table" ], before: [ "data-results" ])
      end
    end

    it "links a game retired before its first reveal, after the step-in notice and the history" do
      host.post "/games/#{id}/host/seats/france/phases/1/step-in"
      host.delete "/games/#{id}/host/seats/france/step-in"
      game.retire!

      found = seat_page

      expect(found.at_css("[data-results]")).to be_nil
      expect_link_between(found, after: [ "data-retired", "The host entered your orders", "#{seat_path}/history" ], before: [])
    end

    it "links a game retired unfinished, before its results" do
      game.open_phase.reveal!
      game.retire!

      expect_link_between(seat_page, after: [ "data-retired", "#{seat_path}/history" ], before: [ "data-results" ])
    end

    it "links a game retired on a reopened phase" do
      game.open_phase.reveal!
      game.reopen_latest!(1)
      game.retire!

      expect_link_between(seat_page, after: [ "data-retired", "#{seat_path}/history" ], before: [])
    end

    it "has no link while a phase is open, a reopened won game included" do
      expect(seat_page.css("a[href='#{path}']")).to be_empty

      win!
      game.reload.reopen_latest!(1)

      expect(seat_page.css("a[href='#{path}']")).to be_empty
    end

    it "has no link once a draw is taken back" do
      draw!
      expect(seat_page.css("a[href='#{path}']")).not_to be_empty

      game.reload.reopen_latest!(1)

      expect(seat_page.css("a[href='#{path}']")).to be_empty
    end
  end
end

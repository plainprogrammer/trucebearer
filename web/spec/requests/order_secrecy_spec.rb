require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Nobody but a seat sees its orders before the reveal, the host included.
#
# The list of places an order could leak is shown to be complete, not just believed to be, by three checks that work together:
# every route the app answers is classified in spec/support/secrecy_routes.rb (a new route fails here until it is); the sweep
# below requests every readable route as every kind of viewer and requires the answers not to depend on England's orders; and
# spec/models/saved_order_boundary_spec.rb limits which files may name the saved-orders model.
RSpec::Matchers.define_negated_matcher :not_include, :include

RSpec.describe "Order secrecy", type: :request do
  include RulesHelpers

  # The sweep makes thousands of requests, and the log lines of each (about a seventh of the time a sweep takes) are read by no
  # example here: what a response carries is compared, not what the log says. Warnings and errors still reach the log.
  around do |example|
    level = Rails.logger.level
    Rails.logger.level = Logger::WARN
    example.run
  ensure
    Rails.logger.level = level
  end

  describe "the route table" do
    it "classifies every route the app answers, and names the one that is not" do
      keys = Rails.application.routes.routes.map { |route| SecrecyRoutes.key_for(route) }.uniq
      unclassified = keys.reject { |key| SecrecyRoutes.classified?(key) }

      expect(unclassified).to be_empty, "classify these in spec/support/secrecy_routes.rb: #{unclassified.join(', ')}"
    end

    it "lists no route of its own that does not exist" do
      keys = Rails.application.routes.routes.map { |route| SecrecyRoutes.key_for(route) }
      expect(SecrecyRoutes::APP.keys - keys).to be_empty
    end

    it "would fail for a route nobody classified" do
      expect(SecrecyRoutes.classified?("GET /games/:public_id/standings")).to be(false)
      expect(SecrecyRoutes.classified?("GET /games/:public_id/phases/:number/orders")).to be(true)
      expect(SecrecyRoutes.classified?("MOUNT /cable")).to be(true)
    end

    it "gives every GET it classifies a path to sweep, so a new page cannot be classified and then never requested" do
      unswept = SecrecyRoutes::APP.select { |key, entry| key.start_with?("GET ") && !entry[:sweep].respond_to?(:call) && entry[:sweep] != :count_page }.keys

      expect(unswept).to be_empty, "give these a sweep path in spec/support/secrecy_routes.rb: #{unswept.join(', ')}"
    end

    it "lets only the reopening's and the draw's confirmations skip the sweep, and says what they show: a count, to the host" do
      counted = SecrecyRoutes::APP.select { |_key, entry| entry[:sweep] == :count_page }.keys

      expect(counted).to match_array([ "GET /games/:public_id/host/phases/:number/reopen", "GET /games/:public_id/host/phases/:number/draw" ])
      expect(SecrecyRoutes::APP.select { |_key, entry| entry[:shows] == :count }.keys).to match_array(counted)
      expect(SecrecyRoutes::APP["GET /games/:public_id/host/phases/:number/reopen"][:why]).to include("the one sanctioned count")
      expect(SecrecyRoutes::APP["GET /games/:public_id/host/phases/:number/draw"][:why]).to include("sanctioned count")
    end

    it "does not let a framework prefix swallow a game route" do
      expect(SecrecyRoutes.classified?("GET /rails/games/:public_id/results")).to be(false)
      expect(SecrecyRoutes.classified?("GET /rails/mailers/*path")).to be(true)
    end

    # The app loads none of these three (config/application.rb), so a route under one of their prefixes would be new and has to be
    # looked at like any other.
    it "pre-classifies nothing under Active Storage, Action Mailbox or the conductor" do
      %w[active_storage/blobs/:signed_id action_mailbox/relay/inbound_emails conductor/action_mailbox/inbound_emails].each do |path|
        expect(SecrecyRoutes.classified?("GET /rails/#{path}")).to be(false), path
      end
    end

    it "classifies the cable mount among the app's own routes, as showing no order" do
      expect(SecrecyRoutes::APP["MOUNT /cable"][:shows]).to eq(:none)
      expect(SecrecyRoutes::FRAMEWORK.none? { |pattern, _why| "MOUNT /cable".match?(pattern) }).to be(true)
    end

    it "marks exactly the seat page, the host page, the history, the two results routes and the replaced results as able to show a revealed phase's orders" do
      all = SecrecyRoutes::APP.select { |_key, entry| entry[:revealed] == :all }.keys

      expect(all).to match_array([ "GET /games/:public_id", "GET /games/:public_id/host", "GET /games/:public_id/history",
                                   "GET /games/:public_id/phases/:number/results", "GET /games/:public_id/host/phases/:number/results",
                                   "GET /games/:public_id/phases/:number/replaced/:reopening" ])
      expect(SecrecyRoutes::APP.reject { |_key, entry| %i[all none].include?(entry[:revealed]) }.keys).to be_empty # every entry says
    end

    it "marks as showing orders only the seat page, the orders page, the picker and the endpoint" do
      showing = SecrecyRoutes::APP.select { |_key, entry| entry[:shows] == :own }.keys

      expect(showing).to match_array([ "GET /games/:public_id", "GET /games/:public_id/phases/:number/orders",
                                       "GET /games/:public_id/phases/:number/orders/:province", "PUT /games/:public_id/phases/:number/orders" ])
    end

    it "marks as showing one seat's orders to the host, inside a step-in, only the three stepped-in routes" do
      stepped_in = SecrecyRoutes::APP.select { |_key, entry| entry[:shows] == :stepped_in }.keys

      expect(stepped_in).to match_array([ "GET /games/:public_id/host/seats/:power/phases/:number/orders",
                                          "PUT /games/:public_id/host/seats/:power/phases/:number/orders",
                                          "GET /games/:public_id/host/seats/:power/phases/:number/orders/:province" ])
    end
  end

  # A game with the host on Germany, England and France seated, and a viewer of every kind that is not England.
  describe "the sweep" do
    # The host viewers are signed in now, so the sweep also reaches account pages that raise a 404 (a passkey that is not
    # theirs). With detailed exceptions the test app draws a debug page with source lines that move between requests; without them it
    # draws the public 404, which is what a person gets.
    around do |example|
      original = Rails.application.env_config["action_dispatch.show_detailed_exceptions"]
      Rails.application.env_config["action_dispatch.show_detailed_exceptions"] = false
      example.run
    ensure
      Rails.application.env_config["action_dispatch.show_detailed_exceptions"] = original
    end

    let(:game_name) { "Quartzfield table" } # the sweep's game has a name, to see where it shows (it is not the style guide sample's)
    let!(:created) { create_game(power: "germany", name: game_name) }
    let(:game) { created.game }
    let(:id) { game.public_id }
    let!(:england_seat_and_token) do
      seat, = game.take_seat!("england")
      [ seat, game.reissue_seat!(seat) ] # a reissue row is in the history before any baseline
    end
    let!(:france_seat_and_token) { game.take_seat!("france") }
    # A position edit is in the history before any baseline. An owner edit keeps orders, so England's orders stay what the examples set.
    let!(:position_edit) { game.edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => "germany" }) }
    let(:england_seat) { england_seat_and_token.first }
    let(:phase) { game.current_phase }
    let(:open_number) { 1 } # the number of the open phase the viewers are built for (2 after a reveal)
    let(:context) do
      SecrecyRoutes::Context.new(id: id, code: game.join_code, host_account: created.account, france_token: france_seat_and_token.last, pending_invitation: invitations.first.id, finished_invitation: invitations.last.id, account: invited.id)
    end

    # An admin who holds no seat and hosts nothing, with a pending invitation, a finished one and an invited account, so
    # every admin page shows a real record to the one viewer who may see it.
    let(:invited) { make_account(email: unique_email, host_invited_at: Time.current) }
    let(:admin) { make_account(email: unique_email, admin: true) }
    let(:invitations) do
      pending_one, = Invitation.make!(sent_by: admin, email: unique_email)
      finished, = Invitation.make!(sent_by: admin)
      finished.withdraw!
      [ pending_one, finished ]
    end

    let(:viewers) do
      invitations && invited
      host_without_seat = sign_in_session(created.account).first
      france = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france_seat_and_token.last } }
      # The host with France's seat cookie is sent away, and its first own-seat request deletes that cookie, so the
      # sweep puts it back before every request (see `snapshot`); otherwise the next snapshot would be a host with no seat.
      wearing_france = open_session.tap do |session|
        session.get "/games/#{id}/seat-link", params: { token: france_seat_and_token.last }
        sign_in_session(created.account, session: session)
        @wearing_france_cookie = session.cookies["seat_#{id}"]
      end
      # Stepped into France before the baseline, so its bar and cookie are the same in every snapshot.
      stepped_in = open_session.tap do |session|
        sign_in_session(created.account, session: session)
        session.post "/games/#{id}/host/seats/france/phases/#{open_number}/step-in"
      end
      # Two viewers with a claim proof at most, never a right: an account that does not host the game, and a browser
      # holding a valid host_ cookie of a playtest game (another game: no game that has a host account can have a valid one).
      non_host = sign_in_session(make_account(email: unique_email)).first
      legacy_cookie = legacy_cookie_session(legacy_game)
      { "another seat" => france, "the host, with a seat of its own" => created.session, "the host, with no seat" => host_without_seat,
        "a stranger" => open_session, "the host, with France's seat cookie" => wearing_france, "the host, stepped into France" => stepped_in,
        "a non-host account" => non_host, "a valid legacy host cookie" => legacy_cookie, "an admin" => sign_in_session(admin).first }
    end
    let(:england_phone) do
      Rails.cache.clear # the sweep's viewers can use up the link routes' per-client limit
      open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: england_seat_and_token.last } }
    end

    it "has a reissue row and a step-in row in the history page the sweep compares, in the host's block of the open phase" do
      viewers
      created.session.get "/games/#{id}/history"
      history = Nokogiri::HTML5(created.session.response.body).at_css("[data-open-block]")

      expect(history.css("[data-event-log] > li").map { |row| reading_text(row) }.join(" ")).to include("reissued").and include("stepped in")
    end

    it "has a position edit in the history page the sweep compares" do
      position_edit
      created.session.get "/games/#{id}/history"
      history = Nokogiri::HTML5(created.session.response.body).at_css("[data-open-block]")

      expect(history.css("[data-event-log] > li").map { |row| reading_text(row) }.join(" ")).to include("The host changed the board: BEL given to Germany")
    end

    it "serves the About page identically to all nine viewers and to one with no cookie, setting no game cookie" do
      pages = viewers.to_h do |name, session|
        session.get "/about"
        [ name, normalized(session.response) ]
      end
      none = open_session
      none.get "/about"
      pages["no cookie"] = normalized(none.response)

      expect(pages.values.uniq.size).to eq(1), pages.reject { |_, page| page == pages.values.first }.keys.join(", ")
      expect(pages.values.first[0]).to eq(200)
      expect(pages.values.first[3]).to be_empty # no host_, seat_ or step_in_ cookie line (comparable reads only those)
    end

    it "draws the footer link once, after main, on every layout page each of the nine viewers is sent" do
      checked = 0
      viewers.each do |name, session|
        SecrecyRoutes.sweeps(context).each do |label, item|
          requester = item[:entry][:fresh] ? open_session : session
          requester.cookies["seat_#{id}"] = @wearing_france_cookie if name == "the host, with France's seat cookie" && !item[:entry][:fresh]
          requester.get item[:path]
          page = Nokogiri::HTML5(requester.response.body)
          next unless page.at_css("body.app")

          footer = page.css("footer.app-footer")
          expect(footer.size).to eq(1), "#{name} on #{label}"
          expect(footer.first.css("a").map { |a| [ a.text.strip, a["href"] ] }).to eq([ [ "About this instance", "/about" ] ]), "#{name} on #{label}"
          expect(page.at_css("main").next_element).to eq(footer.first), "#{name} on #{label}"
          checked += 1
        end
      end

      expect(checked).to be >= 9 * 12
    end

    it "lists on the home page exactly what each viewer's cookies verify for" do
      viewers
      listed = viewers.to_h do |name, session|
        session.cookies["seat_#{id}"] = @wearing_france_cookie if name == "the host, with France's seat cookie"
        session.get "/"
        [ name, Nokogiri::HTML5(session.response.body).css("a.game-card").map { |card| [ card["href"], card.text.squish ] } ]
      end

      expect(listed["another seat"].map(&:first)).to eq([ "/games/#{id}" ])
      expect(listed["another seat"].first.last).to include("France").and not_include("You host this game")
      expect(listed["the host, with a seat of its own"].map(&:first)).to eq([ "/games/#{id}" ])
      expect(listed["the host, with a seat of its own"].first.last).to include("Germany").and include("You host this game")
      expect(listed["the host, with no seat"].map(&:first)).to eq([ "/games/#{id}/host" ]) # the account's own game
      expect(listed["the host, with no seat"].first.last).to include("You host this game")
      expect(listed["a stranger"]).to be_empty
      expect(listed["the host, with France's seat cookie"].map(&:first)).to eq([ "/games/#{id}/host" ])
      expect(listed["the host, with France's seat cookie"].first.last).not_to include("France") # a foreign seat is no seat of this browser's
      expect(viewers["the host, with France's seat cookie"].cookies["seat_#{id}"]).to be_present # and the home page deleted nothing
      expect(listed["the host, stepped into France"].map(&:first)).to eq([ "/games/#{id}/host" ]) # as the host with no seat: no cookie of the game
      expect(listed["a non-host account"].map(&:first)).not_to include("/games/#{id}", "/games/#{id}/host")
      expect(listed["a valid legacy host cookie"].map(&:first)).not_to include("/games/#{id}", "/games/#{id}/host")
    end

    it "shows the game's name only to a browser that belongs to the game, and on an admin's lists of hosts and games" do
      set_orders(:none)
      name_in_exactly_the_allowed_pages(snapshot)
    end

    ENTRIES = {
      none: {},
      one: { "lon" => [ :move, :lon, :nth ] },
      all: { "lon" => [ :move, :lon, :nth ], "edi" => [ :hold, :edi ], "lvp" => [ :move, :lvp, :yor ] },
      other: { "lon" => [ :move, :lon, :eng ], "edi" => [ :move, :edi, :nwg ], "lvp" => [ :move, :lvp, :wal ] }
    }.freeze

    def order_for(spec)
      spec.first == :hold ? rules_order(:hold, :england, spec[1]) : move(:england, spec[1], spec[2])
    end

    # England's orders become exactly these (every other unit's order is cleared). Not submitted unless asked.
    SEAT_PAGE = "GET /games/:public_id"
    HOST_PAGE = "GET /games/:public_id/host"
    REVEAL_CONFIRMATION = "GET /games/:public_id/host/phases/:number/reveal"
    HOSTS = [ "the host, with a seat of its own", "the host, with no seat", "the host, with France's seat cookie", "the host, stepped into France" ].freeze

    def set_orders(name, submit: false)
      entries = %w[lon edi lvp].to_h { |province| [ province, ENTRIES[name][province] ? json_of(order_for(ENTRIES[name][province])) : "" ] }
      england_seat.save_orders!(phase, entries)
      england_seat.save_orders!(phase, {}, submit: true) if submit
    end

    # England's phase-2 orders: moves only (a hold is a word every implied hold in the results shares), each a legal order whose words
    # appear in no phase-1 order.
    ORDERS2 = { none: {}, one: { "lon" => %i[lon nth] },
                all: { "lon" => %i[lon nth], "edi" => %i[edi nwg], "yor" => %i[yor lvp] },
                other: { "lon" => %i[lon eng], "edi" => %i[edi nth], "yor" => %i[yor edi] } }.freeze
    WORDS2 = [ "Move to North Sea (NTH)", "Move to Norwegian Sea (NWG)", "Move to Liverpool (LVP)", "Move to English Channel (ENG)", "Move to Edinburgh (EDI)" ].freeze

    def set_orders2(name, submit: false)
      entries = %w[lon edi yor].to_h { |province| [ province, ORDERS2[name][province] ? json_of(move(:england, *ORDERS2[name][province])) : "" ] }
      england_seat.save_orders!(phase, entries)
      england_seat.save_orders!(phase, {}, submit: true) if submit
    end

    # Status, body (whitespace and request-specific tokens normalized), and the headers and cookies that every stranger response is compared on (docs/behavior/secrecy.md, "The stranger response").
    def normalized(response)
      status, body, headers, cookies = comparable(response, id)
      body = body.gsub(/(name="csrf-token" content=")[^"]*/, '\1TOKEN').gsub(/(name="authenticity_token" value=")[^"]*/, '\1TOKEN')
      cookies = cookies.map { |line| line.sub(/expires=[^;]*/, "expires=TIME") } # a permanent cookie's expiry moves with the clock
      [ status, body, headers, cookies ]
    end

    # { viewer => { route key => normalized response } } for every readable route.
    def snapshot(sessions = viewers)
      Rails.cache.clear
      sessions.to_h do |name, session|
        responses = SecrecyRoutes.sweeps(context).to_h do |label, item|
          requester = item[:entry][:fresh] ? open_session : session
          requester.cookies["seat_#{id}"] = @wearing_france_cookie if name == "the host, with France's seat cookie" && !item[:entry][:fresh]
          requester.get item[:path]
          [ label, normalized(requester.response) ]
        end
        [ name, responses ]
      end
    end

    # The game's name is in a response if and only if it is the home page for a viewer whose cookies verify, the host
    # page for a viewer who is the host account, that account's confirmation of deleting itself, or the admin's list of hosts or of games. An exact set: no other pair may
    # hold it and every allowed pair must. (The home page lists the account's own games, so the two hosts without a seat
    # cookie are on the home list too.)
    def name_home_viewers = [ "another seat", "the host, with a seat of its own", "the host, with no seat", "the host, with France's seat cookie", "the host, stepped into France" ]

    def name_host_viewers = [ "the host, with a seat of its own", "the host, with no seat", "the host, with France's seat cookie", "the host, stepped into France" ]

    def name_in_exactly_the_allowed_pages(shot)
      expect(game_name).not_to eq("Friday group") # the style guide's sample name, which every viewer sees on GET /styleguide
      holding = shot.flat_map { |viewer, routes| routes.select { |_label, response| response[1].include?(game_name) }.keys.map { |label| [ viewer, label ] } }
      allowed = name_home_viewers.map { |viewer| [ viewer, "GET /" ] } + name_host_viewers.map { |viewer| [ viewer, "GET /games/:public_id/host" ] }
      allowed += name_host_viewers.map { |viewer| [ viewer, "GET /account/delete" ] } # the host is asked what happens to each game
      allowed += [ [ "an admin", "GET /admin/hosts" ], [ "an admin", "GET /admin/games" ] ]

      expect(shot.fetch("a stranger")).to include("GET /styleguide")
      expect(holding).to match_array(allowed)
    end

    def differences(before, after, except: [])
      after.flat_map do |viewer, routes|
        routes.reject { |key, response| response == before[viewer][key] }.keys.reject { |key| except.include?([ viewer, key ]) }
          .map { |key| "#{viewer} on #{key}" }
      end
    end

    # The page outside the status list and the turn block made from it, the two places a submission may show.
    def outside_the_list(body) = Nokogiri::HTML5(body).tap { |doc| doc.css("#seat-status, #turn").remove }.to_html

    def listed_rows(doc) = doc.css("#seat-status li").map { |row| "#{row['data-power']}:#{row.at_css('.seat-status__state').text}" }.join("|")

    # The turn block's element with the rows it was made from blanked, after checking that they are the page's own list and nothing
    # more. Nil for a page with no block.
    def turn_block_of(body)
      doc = Nokogiri::HTML5(body)
      block = doc.at_css("#turn")
      return unless block

      expect(block["data-turn-block-rows-value"]).to eq(listed_rows(doc))
      block["data-turn-block-rows-value"] = ""
      block.to_html
    end

    # Where a list shows, the page differs inside #seat-status and nowhere else, and only in England's row; the turn block says
    # the same to every other viewer. Status, headers and cookies are compared exactly as for every other page. Both worlds of
    # the sweep use it.
    def only_status_row_differs(listed, unsubmitted, submitted)
      listed.each do |viewer, key|
        before = unsubmitted[viewer][key]
        after = submitted[viewer][key]

        expect(after.values_at(0, 2, 3)).to eq(before.values_at(0, 2, 3)), "#{viewer} on #{key}"
        expect(outside_the_list(after[1])).to eq(outside_the_list(before[1])), "#{viewer} on #{key}"
        expect(turn_block_of(after[1])).to eq(turn_block_of(before[1])), "#{viewer} on #{key}"
        only_englands_row_changes(viewer, key, before, after)
      end
    end

    def only_englands_row_changes(viewer, key, before, after)
      rows = ->(response) { Nokogiri::HTML5(response[1]).css("#seat-status li").to_h { |row| [ row["data-power"], row.text.squish ] } }
      changed = rows.call(after).reject { |power, text| rows.call(before)[power] == text }.keys

      expect(changed).to eq([ "england" ]), "#{viewer} on #{key}"
      expect(rows.call(after)["england"]).to eq("England Submitted")
    end

    # The viewer and page pairs that get a status list, read from the pages themselves; the others get the stranger page, a
    # redirect or a step-in page and stay in the strict comparison. Each example names pairs that must be among them, so a list
    # that stopped showing cannot shrink the set unnoticed.
    def listed_pages(shot)
      shot.flat_map do |viewer, routes|
        routes.select { |key, response| [ SEAT_PAGE, HOST_PAGE ].include?(key) && response[1].include?('id="seat-status"') }.keys.map { |key| [ viewer, key ] }
      end
    end

    it "answers every viewer but England the same whatever England has ordered" do
      set_orders(:none)
      baseline = snapshot
      expect(baseline.values.flat_map(&:keys).uniq.size).to eq(SecrecyRoutes.sweeps(context).size)
      # The sweep must be comparing real pages, not four copies of the stranger page: the viewers that have a right to a page got it.
      status = ->(viewer, key) { baseline.fetch(viewer).fetch(key).first }
      [ "GET /admin", "GET /admin/invitations", "GET /admin/invitations/:id/withdraw", "GET /admin/invitations/:id/delete",
        "GET /admin/hosts", "GET /admin/hosts/:id/remove", "GET /admin/games" ].each do |key|
        expect(status.call("an admin", key)).to eq(200), key
        expect(status.call("a non-host account", key)).to eq(404), key
      end
      orders = "GET /games/:public_id/phases/:number/orders"
      expect(status.call("another seat", orders)).to eq(200)
      expect(status.call("another seat", "GET /games/:public_id")).to eq(200)
      expect(status.call("the host, with a seat of its own", "GET /games/:public_id")).to eq(200)
      expect(status.call("a stranger", orders)).to eq(404)
      # An account that is not the host, admin or not, and a legacy host cookie are strangers on every page of the game.
      [ "a non-host account", "a valid legacy host cookie", "an admin" ].each do |viewer|
        [ orders, "GET /games/:public_id", "GET /games/:public_id/host", "GET /games/:public_id/host/phases/:number/reveal",
          "GET /games/:public_id/host/phases/:number/position" ].each { |key| expect(status.call(viewer, key)).to eq(404), "#{viewer} on #{key}" }
      end
      [ "the host, with a seat of its own", "the host, with no seat" ].each do |host|
        expect(status.call(host, "GET /games/:public_id/host")).to eq(200)
        expect(status.call(host, "GET /games/:public_id/host/phases/:number/reveal")).to eq(200)
      end

      # The two results routes before any reveal, where the swept number is the open phase's: the stranger page for every
      # viewer, and for the host wearing France's seat cookie the step-in redirect on the seat route.
      seat_results = "GET /games/:public_id/phases/:number/results"
      host_results = "GET /games/:public_id/host/phases/:number/results"
      baseline.each_key do |viewer|
        expect(status.call(viewer, host_results)).to eq(404), viewer
        expect(status.call(viewer, seat_results)).to eq(viewer == "the host, with France's seat cookie" ? 303 : 404), viewer
      end

      # The step-in controls: the host without a step-in is a stranger on England's stepped-in URLs, the host stepped into
      # France reaches France's and not England's, and the host with France's seat cookie is sent to its confirmation.
      stepped = "GET /games/:public_id/host/seats/:power/phases/:number/orders"
      [ "the host, with a seat of its own", "the host, with no seat", "another seat", "a stranger" ].each do |viewer|
        expect(status.call(viewer, "#{stepped} [england]")).to eq(404), viewer
        expect(status.call(viewer, "#{stepped} [france]")).to eq(404), viewer
      end
      expect(status.call("the host, stepped into France", "#{stepped} [france]")).to eq(200)
      expect(status.call("the host, stepped into France", "#{stepped} [england]")).to eq(404)
      expect(status.call("the host, with France's seat cookie", "GET /games/:public_id")).to eq(303)
      expect(status.call("the host, with France's seat cookie", orders)).to eq(303)

      %i[one all other none].each do |name|
        set_orders(name)
        changed = differences(baseline, snapshot)
        expect(changed).to be_empty, "the pages changed when England's orders became #{name}: #{changed.join('; ')}"
      end
    end

    it "sweeps real picker pages: France reaches its own deep step, England its own" do
      set_orders(:none)
      baseline = snapshot
      label = "GET /games/:public_id/phases/:number/orders/:province"

      expect(baseline.fetch("another seat").fetch("#{label} [par]").first).to eq(200)
      expect(baseline.fetch("another seat").fetch("#{label} [lon]").first).to eq(404) # London is England's, not France's
      england_phone.get "/games/#{id}/phases/1/orders/lon?draft%5Bkind%5D=support&draft%5Btarget%5D=edi"
      expect(england_phone.response).to have_http_status(:ok)
    end

    it "sweeps each picker's first screen, on the seat's own address and the stepped-in one" do
      set_orders(:none)
      baseline = snapshot
      seat = "GET /games/:public_id/phases/:number/orders/:province"
      host = "GET /games/:public_id/host/seats/:power/phases/:number/orders/:province"

      expect(baseline.fetch("another seat").fetch("#{seat} [par first]").first).to eq(200)
      expect(baseline.fetch("the host, stepped into France").fetch("#{host} [france par first]").first).to eq(200)
    end

    it "shows England no order of France's on any picker page, the support steps that list France's unit included" do
      # A French army stands in Wales, next to England's units, so England's support steps list it: a unit on the board is public.
      phase.update_columns(position: rules_position(units: [ [ :england, :fleet, :lon ], [ :england, :fleet, :edi ], [ :england, :army, :lvp ],
                                                              [ :france, :army, :wal ] ]))
      france_seat = game.seats.find_by(power: "france")
      france_seat.save_orders!(phase.reload, { "wal" => json_of(move(:france, :wal, :yor)) })
      pages = []
      %w[lon edi lvp].each do |province|
        [ "", "?draft%5Bkind%5D=support", "?draft%5Bkind%5D=support&draft%5Btarget%5D=wal" ].each do |query|
          england_phone.get "/games/#{id}/phases/1/orders/#{province}#{query}"
          pages << england_phone.response.body if england_phone.response.status == 200
        end
      end
      expect(pages.size).to be > 6
      # The positive control: France's unit is shown on England's support step, so a leak would have somewhere to appear.
      expect(pages.grep(/Army in/).grep(/France/)).not_to be_empty
      france_json = ERB::Util.html_escape(json_of(move(:france, :wal, :yor)))
      pages.each do |body|
        expect(body).not_to include(france_json)
        expect(body).not_to include("&quot;france&quot;") # France's order JSON names its power; England's legal orders never do
        expect(body).not_to include("1 of 3 ordered")
      end
    end

    it "answers the same whether England has submitted or not, except the host's list of who has not and England's row of the status list" do
      set_orders(:all)
      unsubmitted = snapshot
      set_orders(:all, submit: true)
      submitted = snapshot

      listed = listed_pages(unsubmitted)
      expect(listed).to include([ "another seat", SEAT_PAGE ], [ HOSTS[0], SEAT_PAGE ], [ HOSTS[0], HOST_PAGE ], [ HOSTS[1], HOST_PAGE ])
      expect(listed).not_to include([ "a stranger", SEAT_PAGE ], [ "a stranger", HOST_PAGE ], [ "another seat", HOST_PAGE ], [ HOSTS[1], SEAT_PAGE ])
      expect(differences(unsubmitted, submitted, except: HOSTS.map { |host| [ host, REVEAL_CONFIRMATION ] } + listed)).to be_empty

      only_status_row_differs(listed, unsubmitted, submitted)
      HOSTS.each do |host|
        expect(unsubmitted[host][REVEAL_CONFIRMATION][1]).to include("England")
        expect(submitted[host][REVEAL_CONFIRMATION][1]).not_to include("England")
      end
    end

    # With everyone else done, England's submission changes what the other seats are asked. It may change the block and England's
    # row, and nothing else on any page.
    it "differs, with every other seat submitted, only in the status list and the turn block" do
      set_orders(:all)
      game.seats.where.not(power: "england").each { |seat| seat.save_orders!(phase, {}, submit: true) }
      unsubmitted = snapshot
      set_orders(:all, submit: true)
      submitted = snapshot

      listed = listed_pages(unsubmitted)
      expect(listed).to include([ "another seat", SEAT_PAGE ], [ HOSTS[0], SEAT_PAGE ], [ HOSTS[0], HOST_PAGE ], [ HOSTS[1], HOST_PAGE ])
      expect(differences(unsubmitted, submitted, except: HOSTS.map { |host| [ host, REVEAL_CONFIRMATION ] } + listed)).to be_empty

      waiting = "Orders submitted Waiting for the others. You can change your orders until the host reveals. See who has submitted. Change orders"
      listed.each do |viewer, key|
        before = unsubmitted.fetch(viewer).fetch(key)
        after = submitted.fetch(viewer).fetch(key)

        expect(after.values_at(0, 2, 3)).to eq(before.values_at(0, 2, 3)), "#{viewer} on #{key}"
        expect(outside_the_list(after[1])).to eq(outside_the_list(before[1])), "#{viewer} on #{key}"
        only_englands_row_changes(viewer, key, before, after)
        [ before, after ].each { |response| turn_block_of(response[1]) } # each block's rows are its own page's list

        filling = "Not everyone has joined Everyone who has joined has submitted. If you reveal now, the first turn plays without the rest."
        expected = if key == HOST_PAGE
          [ "", "#{filling} Review and reveal" ]
        elsif HOSTS.include?(viewer)
          [ waiting, "#{filling} Change your own orders Go to host controls" ]
        else
          [ waiting, "Orders submitted Everyone who has joined has submitted. Waiting for the host to reveal. Change orders" ]
        end
        words = [ before, after ].map { |response| Nokogiri::HTML5(response[1]).at_css("#turn").text.squish }
        expect(words).to eq(expected), "#{viewer} on #{key}"
      end
    end

    it "puts a signed stream name only on the pages of the viewers who may see it, each name verified" do
      set_orders(:none)
      shot = snapshot
      names = lambda do |body|
        Nokogiri::HTML5(body).css("turbo-cable-stream-source").map { |source| Turbo.signed_stream_verifier.verified(source["signed-stream-name"]) }.sort
      end
      carrying = shot.flat_map do |viewer, routes|
        routes.filter_map { |key, (_status, body)| [ viewer, key, names.call(body) ] if body.include?("signed-stream-name") }
      end
      # Nor in a header or a cookie line, on any page.
      in_headers = shot.values.flat_map(&:values).select { |_status, _body, headers, cookies| (headers + cookies).join.match?(/seat_status|results:|host_flags/) }
      expect(in_headers).to be_empty

      both = [ "results:#{id}:1", "seat_status:#{id}" ]
      host_page = [ "host_flags:#{id}:0", *both ] # the host page also carries the host-flag name, with no flag open
      results_only = [ "results:#{id}:1" ]
      # The seat page holds both names, a seat's own order screen, picker and board map the results name only, the host page all three. The host (Germany) has
      # no unit in LON or PAR, so both of its pickers are its stranger page; France's PAR picker, at both of its addresses, is the one picker that carries a name.
      # A stepped-in screen carries none, and a stranger's page none.
      expect(carrying).to match_array([
        [ "another seat", "GET /games/:public_id", both ],
        [ "another seat", "GET /games/:public_id/board", results_only ],
        [ "another seat", "GET /games/:public_id/phases/:number/orders", results_only ],
        [ "another seat", "GET /games/:public_id/phases/:number/orders/:province [par]", results_only ],
        [ "another seat", "GET /games/:public_id/phases/:number/orders/:province [par first]", results_only ],
        [ "the host, with a seat of its own", "GET /games/:public_id", both ],
        [ "the host, with a seat of its own", "GET /games/:public_id/board", results_only ],
        [ "the host, with a seat of its own", "GET /games/:public_id/host", host_page ],
        [ "the host, with a seat of its own", "GET /games/:public_id/phases/:number/orders", results_only ],
        [ "the host, with no seat", "GET /games/:public_id/host", host_page ],
        [ "the host, with France's seat cookie", "GET /games/:public_id/host", host_page ],
        [ "the host, stepped into France", "GET /games/:public_id/host", host_page ]
      ])
      # Each name is carried by its own channel class.
      sources = shot.values.flat_map(&:values).flat_map { |_status, body| Nokogiri::HTML5(body).css("turbo-cable-stream-source").to_a }
      expect(sources.map { |source| [ Turbo.signed_stream_verifier.verified(source["signed-stream-name"]).split(":").first, source["channel"] ] }.uniq)
        .to contain_exactly([ "results", "ResultsChannel" ], [ "seat_status", "SeatStatusChannel" ], [ "host_flags", "HostFlagsChannel" ])
    end

    it "never carries England's orders, its labels or its count in a reply to anyone else, a refusal included" do
      set_orders(:all)
      saved = england_seat.orders_for(phase).values
      replies = []
      path = "/games/#{id}/phases/1/orders"
      england_json = saved.map { |order| ERB::Util.html_escape(json_of(order)) }

      viewers.each_value do |session|
        session.put path, params: { orders: { "lon" => json_of(rules_order(:hold, :england, :lon)) } } # England's province, someone else's phone
        replies << session.response.body
        session.put path, params: { submit: "1" }
        replies << session.response.body
      end
      replies += snapshot.values.flat_map { |routes| routes.values.map { |response| response[1] } }

      replies.each do |body|
        england_json.each { |text| expect(body).not_to include(text) }
        expect(body).not_to include("3 of 3 ordered")
        expect(body).not_to include("Move to North Sea (NTH)")
      end
      expect(SavedOrder.where(seat_id: england_seat.id).count).to eq(3) # nobody else's request touched England's orders
    end

    it "shows the host no order, no count and no ordered units, only who has not submitted" do
      set_orders(:all)
      host = created.session

      [ "/games/#{id}/host", "/games/#{id}/host/phases/1/reveal" ].each do |page_path|
        host.get page_path
        page = Nokogiri::HTML5(host.response.body)
        expect(page.css("select, option")).to be_empty, page_path
        expect(host.response.body).not_to match(/\bordered\b/), page_path
        expect(host.response.body).not_to include("3 of 3"), page_path
      end
      host.post "/games/#{id}/host/phases/1/reveal"
      host.follow_redirect!
      expect(Nokogiri::HTML5(host.response.body).css("select, option")).to be_empty
      expect(host.response.body).not_to match(/\bordered\b/)
    end

    it "shows a revealed phase's results only to the viewers with a right to them, and no order of the open phase" do
      set_orders(:all)
      created.session.post "/games/#{id}/host/phases/1/reveal"

      england_phone.get "/games/#{id}/phases/1/orders"
      expect(england_phone.response).to have_http_status(:see_other) # to the results page
      seats = [ "another seat", "the host, with a seat of its own" ]
      hosts = [ "the host, with a seat of its own", "the host, with no seat", "the host, with France's seat cookie", "the host, stepped into France" ]
      entitled = { "GET /games/:public_id" => seats, "GET /games/:public_id/phases/:number/results" => seats,
                   "GET /games/:public_id/host" => hosts, "GET /games/:public_id/host/phases/:number/results" => hosts }
      shot = snapshot
      shot.each do |viewer, routes|
        routes.each do |key, (_status, body)|
          next if key == "GET /styleguide" # static samples with made-up orders, no game data

          page = Nokogiri::HTML5(body)
          expect(page.css(".unit-row__order")).to be_empty, "#{viewer} on #{key}"
          expect(page.css(".result-row").any?).to eq(entitled.fetch(key, []).include?(viewer)), "#{viewer} on #{key}"
        end
      end
      # The positive control: an entitled viewer reads England's order, with its outcome.
      row = Nokogiri::HTML5(shot.fetch("another seat").fetch("GET /games/:public_id")[1]).css(".result-group[data-power=england] .result-row")
             .find { |r| r.text.include?("Move to North Sea (NTH)") }
      expect(row.at_css(".outcome-tag").text).to eq("Succeeded")
    end

    # The same viewers after the host has reopened phase 1. It is open again with its orders from before the
    # reveal, a reopening row is in the history, and the open phase's orders are as secret as ever.
    describe "after a reopening" do
      let!(:reopened_phase) do
        first = game.current_phase
        england_seat.save_orders!(first, { "lvp" => json_of(move(:england, :lvp, :yor)) }, submit: true)
        france_seat_and_token.first.save_orders!(first, { "mar" => json_of(move(:france, :mar, :pie)) }, submit: true)
        created.session.post "/games/#{id}/host/phases/1/reveal"
        created.session.post "/games/#{id}/host/phases/1/reopen"
        created.session.get "/games/#{id}/host" # shows and so consumes the flash, which no sweep request would repeat
        first.reload
      end

      it "answers every viewer but England the same whatever England orders in the reopened phase" do
        expect(reopened_phase).to be_open
        set_orders(:none)
        baseline = snapshot
        expect(baseline.values.flat_map(&:keys).uniq.size).to eq(SecrecyRoutes.sweeps(context).size)
        status = ->(viewer, key) { baseline.fetch(viewer).fetch(key).first }
        expect(status.call("another seat", "GET /games/:public_id/phases/:number/orders")).to eq(200) # the sweep meets real pages
        expect(status.call("a stranger", "GET /games/:public_id/phases/:number/orders")).to eq(404)

        %i[one all other none].each do |name|
          set_orders(name)
          changed = differences(baseline, snapshot)
          expect(changed).to be_empty, "the pages changed when England's orders became #{name}: #{changed.join('; ')}"
        end
      end

      it "shows no page of anyone but England an order of the reopened phase, England's own words included" do
        set_orders(:all)
        england = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: england_seat_and_token.last } }
        words = [ "Move to North Sea (NTH)", "Move to Yorkshire (YOR)" ]
        england.get "/games/#{id}/phases/1/orders"
        expect(Nokogiri::HTML5(england.response.body).text).to include(*words.first(1)) # the positive control: England reads its own

        snapshot.reject { |viewer, _| viewer == "a stranger" }.each do |viewer, routes|
          routes.each { |key, response| expect(response[1]).not_to include("Move to North Sea (NTH)"), "#{viewer} on #{key}" }
        end
      end
    end

    # The same viewers after one reveal. Phase 1 is revealed, phase 2 is open, and the open phase's orders are as secret as ever.
    describe "after one reveal" do
      let(:open_number) { 2 }
      # Phase 1: England lvp -> yor and France mar -> pie (both uncontested), then the host reveals. The swept picker
      # provinces lon and par stay occupied (England keeps fleets in lon and edi and an army in yor; Paris stays French), so no swept page
      # silently becomes a stranger page. `phase` is not touched here: it is memoised later, after the reveal, as phase 2.
      let!(:revealed_phase) do
        first = game.current_phase
        england_seat.save_orders!(first, { "lvp" => json_of(move(:england, :lvp, :yor)) }, submit: true)
        france_seat_and_token.first.save_orders!(first, { "mar" => json_of(move(:france, :mar, :pie)) }, submit: true)
        created.session.post "/games/#{id}/host/phases/1/reveal"
        created.session.get "/games/#{id}/host" # shows and so consumes the "was revealed" flash, which no sweep request would repeat
        first.reload
      end
      let(:context) do
        SecrecyRoutes::Context.new(id: id, code: game.join_code, host_account: created.account, france_token: france_seat_and_token.last, pending_invitation: invitations.first.id, finished_invitation: invitations.last.id, account: invited.id, open: 2, revealed: 1)
      end
      let(:hosts) { [ "the host, with a seat of its own", "the host, with no seat", "the host, with France's seat cookie", "the host, stepped into France" ] }

      def stream_names(body) = Nokogiri::HTML5(body).css("turbo-cable-stream-source").map { |source| Turbo.signed_stream_verifier.verified(source["signed-stream-name"]) }

      it "has a reveal row, with a reissue, a step-in and a position edit row, in the history page the sweep compares" do
        viewers # makes the step-in, as the reissue-history control example does
        created.session.get "/games/#{id}/history"
        history = Nokogiri::HTML5(created.session.response.body).at_css("[data-history]")
        text = history.css("li").map { |row| row.text.squish }.join(" ")

        expect(history.css("[data-timeline] > li > a[href='/games/#{id}/host/phases/1/results']").size).to eq(1)
        expect(text).to include("revealed").and include("reissued").and include("stepped in").and include("The host changed the board: BEL given to Germany")
      end

      it "shows the host's reopening confirmation the one count, and every other viewer the stranger page" do
        path = "/games/#{id}/host/phases/1/reopen"
        seen = %i[none all].to_h do |name|
          set_orders2(name)
          [ name, viewers.to_h do |viewer, session|
            session.cookies["seat_#{id}"] = @wearing_france_cookie if viewer == "the host, with France's seat cookie"
            session.get path
            [ viewer, normalized(session.response) ]
          end ]
        end
        count = ->(page) { page[1].gsub(/It holds [^.]*\.|Nothing has been saved in it, so nothing is lost\./, "COUNT") }

        hosts.each do |viewer|
          expect(seen[:none][viewer][0]).to eq(200), viewer
          expect(seen[:none][viewer][1]).to include("It holds 1 step-in."), viewer # the sweep's stepped-in viewer made one in phase 2
          expect(seen[:all][viewer][1]).to include("It holds 3 saved orders and 1 step-in."), viewer
          expect(count.call(seen[:all][viewer])).to eq(count.call(seen[:none][viewer])), viewer # the count is the only difference
        end
        [ "another seat", "a stranger" ].each do |viewer|
          expect(seen[:none][viewer][0]).to eq(404), viewer
          expect(seen[:all][viewer]).to eq(seen[:none][viewer]), viewer # a viewer without the right learns nothing
        end
      end

      it "shows the host's draw confirmation the one count, and every other viewer the stranger page" do
        path = "/games/#{id}/host/phases/1/draw"
        seen = %i[none all].to_h do |name|
          set_orders2(name)
          [ name, viewers.to_h do |viewer, session|
            session.cookies["seat_#{id}"] = @wearing_france_cookie if viewer == "the host, with France's seat cookie"
            session.get path
            [ viewer, normalized(session.response) ]
          end ]
        end
        count = ->(page) { page[1].gsub(/It holds [^.]*\.|Nothing has been saved in it, so nothing is lost\./, "COUNT") }

        hosts.each do |viewer|
          expect(seen[:none][viewer][0]).to eq(200), viewer
          expect(seen[:none][viewer][1]).to include("It holds 1 step-in."), viewer # the sweep's stepped-in viewer made one in phase 2
          expect(seen[:all][viewer][1]).to include("It holds 3 saved orders and 1 step-in."), viewer
          expect(count.call(seen[:all][viewer])).to eq(count.call(seen[:none][viewer])), viewer # the count is the only difference
        end
        [ "another seat", "a stranger" ].each do |viewer|
          expect(seen[:none][viewer][0]).to eq(404), viewer
          expect(seen[:all][viewer]).to eq(seen[:none][viewer]), viewer # a viewer without the right learns nothing
        end
      end

      it "answers every viewer but England the same whatever England orders in the open phase" do
        expect(phase.number).to eq(2)
        set_orders2(:none)
        baseline = snapshot
        expect(baseline.values.flat_map(&:keys).uniq.size).to eq(SecrecyRoutes.sweeps(context).size)
        expect(SecrecyRoutes.sweeps(context).keys.grep(/\(revealed\)/)).not_to be_empty # the revealed number is requested too

        %i[one all other none].each do |name|
          set_orders2(name)
          changed = differences(baseline, snapshot)
          expect(changed).to be_empty, "the pages changed when England's phase-2 orders became #{name}: #{changed.join('; ')}"
        end
      end

      it "shows the game's name in the same pages after a reveal, results pages included" do
        set_orders2(:none)
        shot = snapshot

        name_in_exactly_the_allowed_pages(shot)
        expect(shot.fetch("another seat").keys.grep(/results.*\(revealed\)/)).not_to be_empty # the real results pages are in the snapshot
      end

      it "differs, when England's submitted state flips, only in England's status row and the open number's reveal confirmation" do
        set_orders2(:all)
        unsubmitted = snapshot
        set_orders2(:all, submit: true)
        submitted = snapshot
        confirm = "GET /games/:public_id/host/phases/:number/reveal"
        listed = unsubmitted.flat_map do |viewer, routes|
          routes.select { |key, response| [ "GET /games/:public_id", "GET /games/:public_id/host" ].include?(key) && response[1].include?('id="seat-status"') }
                .keys.map { |key| [ viewer, key ] }
        end

        expect(listed).to include([ "another seat", "GET /games/:public_id" ], [ hosts[0], "GET /games/:public_id/host" ])
        expect(differences(unsubmitted, submitted, except: hosts.map { |host| [ host, confirm ] } + listed)).to be_empty
        only_status_row_differs(listed, unsubmitted, submitted)
      end

      it "gives each viewer the results pages' answers and the step-in redirect, with controls" do
        set_orders2(:none)
        shot = snapshot
        status = ->(viewer, label) { shot.fetch(viewer).fetch(label).first }
        seat_results = "GET /games/:public_id/phases/:number/results"
        host_results = "GET /games/:public_id/host/phases/:number/results"
        orders = "GET /games/:public_id/phases/:number/orders"
        picker = "GET /games/:public_id/phases/:number/orders/:province"
        stepped = "GET /games/:public_id/host/seats/:power/phases/:number/orders"

        expect(status.call("another seat", "#{seat_results} (revealed)")).to eq(200)
        expect(status.call(hosts[0], "#{seat_results} (revealed)")).to eq(200)
        expect(status.call(hosts[1], "#{seat_results} (revealed)")).to eq(404) # the host with no seat holds no seat cookie
        expect(status.call(hosts[2], "#{seat_results} (revealed)")).to eq(303) # sent to the step-in confirmation
        expect(status.call("a stranger", "#{seat_results} (revealed)")).to eq(404)
        # The open number has no results page for anyone: the stranger page, or for the host wearing France's seat cookie the step-in redirect.
        [ "another seat", hosts[0], hosts[1], hosts[3], "a stranger" ].each { |viewer| expect(status.call(viewer, seat_results)).to eq(404), viewer }
        expect(status.call(hosts[2], seat_results)).to eq(303)
        hosts.each { |host| expect(status.call(host, "#{host_results} (revealed)")).to eq(200), host }
        hosts.each { |host| expect(status.call(host, host_results)).to eq(404), host } # the open number, the host included
        [ "another seat", "a stranger" ].each do |viewer|
          expect(status.call(viewer, "#{host_results} (revealed)")).to eq(404), viewer
          expect(status.call(viewer, host_results)).to eq(404), viewer
        end

        expect(status.call("another seat", orders)).to eq(200) # the open phase is the live order screen
        expect(status.call("another seat", "#{orders} (revealed)")).to eq(303) # the revealed one is sent to its results
        expect(status.call("another seat", "#{picker} [par]")).to eq(200) # Paris is still French in phase 2
        expect(status.call("another seat", "#{picker} [par] (revealed)")).to eq(303)
        expect(status.call(hosts[3], "#{stepped} [france]")).to eq(200)
        expect(status.call(hosts[3], "#{stepped} [france] (revealed)")).to eq(409) # the one GET that keeps the 409
        expect(status.call(hosts[3], "#{stepped} [england]")).to eq(404)
        [ hosts[0], hosts[1], "another seat", "a stranger" ].each { |viewer| expect(status.call(viewer, "#{stepped} [france]")).to eq(404), viewer }
      end

      it "puts England's phase-1 order in the results and none of its phase-2 orders in any other viewer's rows or pages" do
        json = ORDERS2.values_at(:all, :other).flat_map(&:values).map { |at, to| ERB::Util.html_escape(json_of(move(:england, at, to))) }
        %i[all other].each do |name|
          set_orders2(name)
          shot = snapshot
          results = Nokogiri::HTML5(shot.fetch("another seat").fetch("GET /games/:public_id/phases/:number/results (revealed)")[1])
          expect(results.css(".result-row__order").map { |node| node.text.squish }).to include("Move to Yorkshire (YOR)") # the positive control
          shot.each do |viewer, routes|
            routes.each do |label, (_status, body)|
              next if label == "GET /styleguide"

              page = Nokogiri::HTML5(body)
              expect(page.css(".result-row__order, .unit-row__order").map { |node| node.text.squish } & WORDS2).to be_empty, "#{viewer} on #{label}"
              json.each { |text| expect(body).not_to include(text), "#{viewer} on #{label}" }
            end
          end
        end
      end

      it "shows a stranger no result and puts a signed name only on the five pages that subscribe" do
        set_orders2(:none)
        shot = snapshot
        stranger_pages = shot.fetch("a stranger").reject { |label, _| label == "GET /styleguide" }.values.map { |_status, body| body }
        carrying = shot.flat_map { |viewer, routes| routes.filter_map { |label, (_status, body)| [ viewer, label ] if stream_names(body).any? } }
        allowed = [ "GET /games/:public_id", "GET /games/:public_id/board", "GET /games/:public_id/host", "GET /games/:public_id/phases/:number/orders",
                    "GET /games/:public_id/phases/:number/orders/:province [par]", "GET /games/:public_id/phases/:number/orders/:province [par first]" ]

        expect(stranger_pages.grep(/result-row|outcome-tag/)).to be_empty
        expect(carrying.map(&:last).uniq - allowed).to be_empty
        expect(carrying.select { |viewer, _| viewer == "a stranger" }).to be_empty
        expect(shot.values.flat_map(&:values).flat_map { |_status, body| stream_names(body) }.uniq).to contain_exactly("seat_status:#{id}", "results:#{id}:2", "host_flags:#{id}:0") # phase 2 is open: no page carries a revealed phase's number
        sources = shot.values.flat_map(&:values).flat_map { |_status, body| Nokogiri::HTML5(body).css("turbo-cable-stream-source").to_a }
        expect(sources.map { |source| [ Turbo.signed_stream_verifier.verified(source["signed-stream-name"]).split(":").first, source["channel"] ] }.uniq)
          .to contain_exactly([ "results", "ResultsChannel" ], [ "seat_status", "SeatStatusChannel" ], [ "host_flags", "HostFlagsChannel" ])
      end
    end

    # The same viewers in a game with events, a reopening that was revealed again (so a replaced-results page exists) and a draw.
    # Phase 1 has a step-in, a reissue and a board change, both seats submit, the host reveals it, takes the reveal back with a step-in in the removed
    # phase 2, and reveals it again. Phase 2 is open, as it is in the world after a reveal, and England's orders in it are as secret as ever.
    shared_context "a game with events and a reopening revealed again" do
      let(:open_number) { 2 }
      let!(:events_world) do
        first = game.current_phase
        StepIn.record!(phase: first, seat: england_seat) # a step-in into England in phase 1; the sweep's own viewer steps into France in phase 2
        england_seat.save_orders!(first, { "lvp" => json_of(move(:england, :lvp, :yor)) }, submit: true)
        france_seat_and_token.first.save_orders!(first, { "mar" => json_of(move(:france, :mar, :pie)) }, submit: true)
        created.session.post "/games/#{id}/host/phases/1/reveal"
        StepIn.record!(phase: game.phases.find_by(number: 2), seat: france_seat_and_token.first) # held by the phase the reopening removes
        created.session.post "/games/#{id}/host/phases/1/reopen"
        created.session.post "/games/#{id}/host/phases/1/reveal"
        created.session.get "/games/#{id}/host" # shows and so consumes the flash, which no sweep request would repeat
        first.reload
      end
      let(:context) do
        SecrecyRoutes::Context.new(id: id, code: game.join_code, host_account: created.account, france_token: france_seat_and_token.last, pending_invitation: invitations.first.id, finished_invitation: invitations.last.id, account: invited.id, open: 2, revealed: 1)
      end
      let(:hosts) { [ "the host, with a seat of its own", "the host, with no seat", "the host, with France's seat cookie", "the host, stepped into France" ] }
      let(:seats) { [ "another seat", "the host, with a seat of its own" ] }
    end

    describe "events and replaced results" do
      include_context "a game with events and a reopening revealed again"

      it "answers every viewer but England the same whatever England orders in the open phase, the replaced results included" do
        expect(phase.number).to eq(2)
        expect(game.phases.find_by(number: 1).reopenings.count).to eq(1)
        set_orders2(:none)
        baseline = snapshot
        expect(baseline.values.flat_map(&:keys).uniq.size).to eq(SecrecyRoutes.sweeps(context).size)
        replaced = "GET /games/:public_id/phases/:number/replaced/:reopening (revealed)"
        history = "GET /games/:public_id/history"
        # The sweep meets real pages: the replaced results answer a 200 to every seat and to the host's views, and the history to all of them.
        [ "another seat", *hosts ].each { |viewer| expect(baseline.fetch(viewer).fetch(replaced).first).to eq(200), viewer }
        expect(baseline.fetch("a stranger").fetch(replaced).first).to eq(404)
        expect(baseline.fetch("another seat").fetch(history).first).to eq(200)
        expect(baseline.fetch("a stranger").fetch(history).first).to eq(404)

        %i[one all other none].each do |name|
          set_orders2(name)
          changed = differences(baseline, snapshot)
          expect(changed).to be_empty, "the pages changed when England's phase-2 orders became #{name}: #{changed.join('; ')}"
        end
      end

      it "shows no viewer but England an order of the open phase on any page, and reads the replaced results and the removed phase's lines to those entitled" do
        json = ORDERS2.values_at(:all, :other).flat_map(&:values).map { |at, to| ERB::Util.html_escape(json_of(move(:england, at, to))) }
        %i[all other].each do |name|
          set_orders2(name)
          shot = snapshot
          replaced = Nokogiri::HTML5(shot.fetch("another seat").fetch("GET /games/:public_id/phases/:number/replaced/:reopening (revealed)")[1])
          expect(replaced.css(".result-row__order").map { |node| node.text.squish }).to include("Move to Yorkshire (YOR)") # the positive control
          shot.each do |viewer, routes|
            routes.each do |label, (_status, body)|
              next if label == "GET /styleguide"

              text = Nokogiri::HTML5(body).text
              WORDS2.each { |words| expect(text).not_to include(words), "#{viewer} on #{label}" }
              json.each { |fragment| expect(body).not_to include(fragment), "#{viewer} on #{label}" }
            end
          end
        end
      end

      it "gives the host's history the removed phase's lines and a seat's history only the removed phase's title" do
        set_orders2(:all)
        shot = snapshot
        history = "GET /games/:public_id/history"
        lines = ->(viewer) { Nokogiri::HTML5(shot.fetch(viewer).fetch(history)[1]).css("[data-timeline] [data-event-log] li").map { |row| row.text.squish } }

        expect(lines.call("another seat").join(" ")).to include("was removed").and include("Results it replaced")
        expect(lines.call("another seat").join(" ").scan("stepped in").size).to eq(1) # phase 1's own step-in, a row of its own
        expect(lines.call("another seat").join(" ")).not_to include("stepped in for France") # the removed phase's is the host's alone
        expect(lines.call("the host, with no seat").join(" ")).to include("stepped in for England").and include("stepped in for France")
      end
    end

    # A draw stands while it is the newest thing in the game and has no open phase to vary: it is checked in a request example of its own. A draw that
    # was withdrawn leaves phase 1 open again as a reopened phase, which England's orders can vary, so it joins the sweep.
    describe "a standing draw" do
      include_context "a game with events and a reopening revealed again"

      it "answers every readable page below 500, shows no page England's removed phase-2 orders, and refuses the draw again with the banner and the stranger page" do
        viewers # the sweep's stepped-in viewer steps into France in phase 2 before it is removed
        set_orders2(:all, submit: true)
        created.session.post "/games/#{id}/host/phases/1/draw"
        expect(created.session.response).to be_redirect
        expect(game.reload).to be_over
        expect(game.draw).to be_present

        json = ORDERS2.values_at(:all, :other).flat_map(&:values).map { |at, to| ERB::Util.html_escape(json_of(move(:england, at, to))) }
        shot = snapshot
        shot.each do |viewer, routes|
          routes.each do |label, (status, body)|
            expect(status).to be < 500, "#{viewer} on #{label}"
            next if label == "GET /styleguide"

            text = Nokogiri::HTML5(body).text
            WORDS2.each { |words| expect(text).not_to include(words), "#{viewer} on #{label}" }
            json.each { |fragment| expect(body).not_to include(fragment), "#{viewer} on #{label}" }
          end
        end
        history = "GET /games/:public_id/history"
        expect(shot.fetch("another seat").fetch(history)[1]).to include("a draw that the table agreed") # the positive control: the page is a real one
        expect(shot.fetch("a stranger").fetch(history).first).to eq(404)

        host = created.session
        host.get "/games/#{id}/host/phases/1/draw"
        expect(host.response).to have_http_status(:see_other)
        host.follow_redirect!
        expect(host.response.body).to include("The game is already over.")
        host.post "/games/#{id}/host/phases/1/draw"
        expect(host.response).to have_http_status(:see_other)
        host.get "/games/#{id}/host/phases/2/draw" # the removed number
        expect(host.response).to have_http_status(:not_found)
        host.post "/games/#{id}/host/phases/2/draw"
        expect(host.response).to have_http_status(:not_found)
        expect(game.draw_history.count).to eq(1)
      end
    end

    describe "a withdrawn draw" do
      include_context "a game with events and a reopening revealed again"

      let(:open_number) { 1 } # the reopening that withdraws the draw leaves phase 1 open
      let(:context) { SecrecyRoutes::Context.new(id: id, code: game.join_code, host_account: created.account, france_token: france_seat_and_token.last, pending_invitation: invitations.first.id, finished_invitation: invitations.last.id, account: invited.id) }
      let!(:withdrawn_world) do
        england_seat.save_orders!(game.phases.find_by(number: 2), { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true) # held by the phase the draw removes
        created.session.post "/games/#{id}/host/phases/1/draw"
        created.session.post "/games/#{id}/host/phases/1/reopen"
        created.session.get "/games/#{id}/host"
      end

      it "answers every viewer but England the same whatever England orders in the reopened phase 1" do
        expect(game.reload).not_to be_over
        expect(game.draw).to be_nil
        expect(game.draw_history.count).to eq(1)
        expect(game.open_phase).to be_reopened
        set_orders(:none)
        baseline = snapshot
        expect(baseline.values.flat_map(&:keys).uniq.size).to eq(SecrecyRoutes.sweeps(context).size)
        expect(baseline.fetch("another seat").fetch("GET /games/:public_id/phases/:number/orders").first).to eq(200) # the sweep meets real pages
        expect(baseline.fetch("a stranger").fetch("GET /games/:public_id/phases/:number/orders").first).to eq(404)
        expect(baseline.fetch("another seat").fetch("GET /games/:public_id/history").first).to eq(200)

        %i[one all other none].each do |name|
          set_orders(name)
          changed = differences(baseline, snapshot)
          expect(changed).to be_empty, "the pages changed when England's phase-1 orders became #{name}: #{changed.join('; ')}"
        end
      end

      it "lists the withdrawn draw in the host's open-phase block alone, and nowhere on a seat's or a stranger's history" do
        set_orders(:all)
        shot = snapshot
        history = "GET /games/:public_id/history"

        hosts.each do |viewer|
          page = Nokogiri::HTML5(shot.fetch(viewer).fetch(history)[1])
          expect(page.css("[data-open-block] [data-event-log] li").map { |row| reading_text(row) }.join(" ")).to include("a draw that the table agreed"), viewer
          expect(page.css("[data-timeline]").text).not_to include("agreed a draw"), viewer
          expect(page.css("[data-standing-draw]")).to be_empty, viewer
        end
        [ "another seat", "a stranger" ].each do |viewer|
          expect(shot.fetch(viewer).fetch(history)[1]).not_to include("agreed a draw"), viewer
          expect(Nokogiri::HTML5(shot.fetch(viewer).fetch(history)[1]).css("[data-open-block]")).to be_empty, viewer
        end
        # No viewer but England reads the orders England saved in the removed phase or in the reopened one.
        shot.each do |viewer, routes|
          routes.each do |label, (_status, body)|
            next if label == "GET /styleguide"

            WORDS2.each { |words| expect(Nokogiri::HTML5(body).text).not_to include(words), "#{viewer} on #{label}" }
          end
        end
      end
    end

    # A retreat phase and an adjustment phase are as secret as a movement phase. The open phase of the sweep's game
    # is made a retreat position or an adjustment position; England and France have saved orders; the same sweep runs over each.
    shared_examples "an open phase as secret as a movement phase" do
      # Needs: position, variants ({ name => { province => England's order } }), france_orders ({ province => order }), england_words (what
      # England's rows read for variants[:all]), and result_words (what the results read for the same orders once revealed).
      before do
        phase.update_columns(position: position)
        game.seats.find_by(power: "france").save_orders!(phase, france_orders.transform_values { |order| json_of(order) }, submit: true)
      end

      def set_variant(name, submit: false)
        provinces = variants.values.flat_map(&:keys).uniq
        england_seat.save_orders!(phase, provinces.to_h { |province| [ province, variants[name][province] ? json_of(variants[name][province]) : "" ] })
        england_seat.save_orders!(phase, {}, submit: true) if submit
      end

      it "answers every viewer but England the same whatever England has ordered" do
        set_variant(:none)
        baseline = snapshot
        expect(baseline.values.flat_map(&:keys).uniq.size).to eq(SecrecyRoutes.sweeps(context).size)
        status = ->(viewer, key) { baseline.fetch(viewer).fetch(key).first }
        # Real pages are compared, not four copies of the stranger page.
        expect(status.call("another seat", "GET /games/:public_id/phases/:number/orders")).to eq(200)
        expect(status.call("another seat", "GET /games/:public_id")).to eq(200)
        expect(status.call("a stranger", "GET /games/:public_id/phases/:number/orders")).to eq(404)
        expect(status.call("the host, with no seat", "GET /games/:public_id/host")).to eq(200)
        expect(status.call("the host, stepped into France", "GET /games/:public_id/host/seats/:power/phases/:number/orders [france]")).to eq(200)
        expect(status.call("the host, stepped into France", "GET /games/:public_id/host/seats/:power/phases/:number/orders [england]")).to eq(404)

        %i[one all other none].each do |name|
          set_variant(name)
          changed = differences(baseline, snapshot)
          expect(changed).to be_empty, "the pages changed when England's orders became #{name}: #{changed.join('; ')}"
        end
      end

      it "shows England's orders to England alone, and to no other viewer in any page or word" do
        set_variant(:all)
        england_phone.get "/games/#{id}/phases/1/orders"
        expect(england_phone.response).to have_http_status(:ok)
        own = Nokogiri::HTML5(england_phone.response.body).css(".unit-row__order").map { |row| row.text.squish }
        expect(own & england_words).to match_array(england_words) # the positive control: England's own rows read its orders

        json = variants[:all].values.map { |order| ERB::Util.html_escape(json_of(order)) }
        snapshot.each do |viewer, routes|
          routes.each do |label, (_status, body)|
            next if label == "GET /styleguide"

            page = Nokogiri::HTML5(body)
            expect(page.css(".unit-row__order, .result-row").map { |node| node.text.squish } & england_words).to be_empty, "#{viewer} on #{label}"
            json.each { |text| expect(body).not_to include(text), "#{viewer} on #{label}" }
          end
        end
      end

      it "shows the host stepped into England England's orders, and the host's own pages none (the step-in rules hold for the new phases)" do
        set_variant(:all)
        stepped = open_session.tap do |session|
          sign_in_session(created.account, session: session)
          session.post "/games/#{id}/host/seats/england/phases/1/step-in"
        end
        stepped.get "/games/#{id}/host/seats/england/phases/1/orders"
        expect(Nokogiri::HTML5(stepped.response.body).css(".unit-row__order").map { |row| row.text.squish } & england_words).to match_array(england_words)

        [ "/games/#{id}/host", "/games/#{id}/host/phases/1/reveal" ].each do |path|
          stepped.get path
          page = Nokogiri::HTML5(stepped.response.body)
          expect(page.css(".unit-row__order, .result-row, select, option")).to be_empty, path
          expect(page.text.squish).not_to match(/\d of \d/), path
        end
      end

      it "shows a revealed phase's orders only to the viewers with a right to them, and no order of the open phase" do
        set_variant(:all)
        created.session.post "/games/#{id}/host/phases/1/reveal"
        expect(game.reload.open_phase&.number).to eq(2)

        seats = [ "another seat", "the host, with a seat of its own" ]
        hosts = [ "the host, with a seat of its own", "the host, with no seat", "the host, with France's seat cookie", "the host, stepped into France" ]
        entitled = { "GET /games/:public_id" => seats, "GET /games/:public_id/phases/:number/results" => seats,
                     "GET /games/:public_id/host" => hosts, "GET /games/:public_id/host/phases/:number/results" => hosts }
        shot = snapshot
        shot.each do |viewer, routes|
          routes.each do |key, (_status, body)|
            next if key == "GET /styleguide"

            page = Nokogiri::HTML5(body)
            expect(page.css(".unit-row__order")).to be_empty, "#{viewer} on #{key}"
            expect(page.css(".result-row").any?).to eq(entitled.fetch(key, []).include?(viewer)), "#{viewer} on #{key}"
          end
        end
        results = Nokogiri::HTML5(shot.fetch("another seat").fetch("GET /games/:public_id")[1]).css(".result-group[data-power=england] .result-row")
        expect(results.map { |row| row.at_css(".result-row__order").text.squish } & result_words).to match_array(result_words) # the positive control
        expect(results.map { |row| row.at_css(".outcome-tag").text }).to all(eq("Succeeded"))
      end
    end

    describe "a retreat phase" do
      # England's fleet in LON and army in LVP and France's army in PAR were dislodged; Germany stands where each was.
      let(:position) do
        rules_position(units: [ [ :germany, :fleet, :lon ], [ :germany, :army, :lvp ], [ :germany, :army, :par ], [ :germany, :army, :ber ] ],
                       phase: "retreat", dislodged: [ [ :england, :fleet, :lon, :nth ], [ :england, :army, :lvp, :wal ], [ :france, :army, :par, :bur ] ])
      end
      let(:retreat) { ->(at, to) { rules_order(:retreat, :england, at, destination: { "province" => to, "coast" => nil }) } }
      let(:variants) do
        { none: {}, one: { "lon" => retreat.call(:lon, "wal") },
          all: { "lon" => retreat.call(:lon, "wal"), "lvp" => retreat.call(:lvp, "edi") },
          other: { "lon" => retreat.call(:lon, "yor"), "lvp" => rules_order(:disband, :england, :lvp) } }
      end
      let(:france_orders) { { "par" => rules_order(:retreat, :france, :par, destination: { "province" => "pic", "coast" => nil }) } }
      let(:england_words) { [ "Retreat to Wales (WAL)", "Retreat to Edinburgh (EDI)" ] }
      let(:result_words) { england_words }

      include_examples "an open phase as secret as a movement phase"
    end

    describe "an adjustment phase" do
      # England owns four centers and has two units, so it is owed two builds; France has three units and two centers, so it owes one disband.
      let(:position) do
        rules_position(units: [ [ :england, :army, :yor ], [ :england, :fleet, :nth ], [ :france, :army, :par ], [ :france, :fleet, :bre ], [ :france, :army, :gas ],
                                [ :germany, :army, :ber ], [ :germany, :fleet, :kie ], [ :germany, :army, :mun ] ],
                       ownership: { lon: :england, edi: :england, lvp: :england, nwy: :england, par: :france, bre: :france,
                                    ber: :germany, kie: :germany, mun: :germany },
                       season: "fall", phase: "adjustment")
      end
      let(:build) { ->(at, type) { rules_order(:build, :england, at, unit_type: type, coast: nil) } }
      let(:variants) do
        { none: {}, one: { "lon" => build.call(:lon, "army") },
          all: { "lon" => build.call(:lon, "army"), "edi" => build.call(:edi, "fleet") },
          other: { "lon" => build.call(:lon, "fleet"), "lvp" => build.call(:lvp, "army") } }
      end
      let(:france_orders) { { "gas" => rules_order(:disband, :france, :gas) } }
      let(:england_words) { [ "Build an army", "Build a fleet" ] }
      let(:result_words) { [ "Build an army", "Build a fleet" ] }

      include_examples "an open phase as secret as a movement phase"
    end

    # A game that is over has no open phase, and the sweep still answers every page for every viewer without an error.
    describe "a game that is over" do
      include ResultsFixtures

      before do
        centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
        reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
      end

      it "answers every swept page for every viewer, shows no order control and no status list, names one stream where the end is told, and says who won" do
        expect(game.reload).to be_over
        shot = snapshot
        shot.each do |viewer, routes|
          routes.each do |label, (status, body)|
            expect(status).to be < 500, "#{viewer} on #{label}"
            next if label == "GET /styleguide"

            page = Nokogiri::HTML5(body)
            expect(page.css(".unit-row__order, .submit-bar, #seat-status, #turn")).to be_empty, "#{viewer} on #{label}"
          end
        end
        # Exactly the pages that say how the game ended, to the viewers who may read them, carry the results name of this ending and no other.
        seats = [ "another seat", "the host, with a seat of its own" ]
        hosts = [ "the host, with a seat of its own", "the host, with no seat", "the host, with France's seat cookie", "the host, stepped into France" ]
        entitled = { "GET /games/:public_id" => seats, "GET /games/:public_id/board" => seats, "GET /games/:public_id/phases/:number/results" => seats,
                     "GET /games/:public_id/host" => hosts, "GET /games/:public_id/host/phases/:number/results" => hosts,
                     "GET /games/:public_id/history" => seats | hosts }
        ending = "results:#{id}:over:#{game.phases.last.revealed_at.to_i}"
        carrying = shot.flat_map do |viewer, routes|
          routes.filter_map do |label, (_status, body)|
            next unless body.include?("signed-stream-name")

            [ viewer, label, Nokogiri::HTML5(body).css("turbo-cable-stream-source").map { |source| Turbo.signed_stream_verifier.verified(source["signed-stream-name"]) } ]
          end
        end
        expect(carrying).to match_array(entitled.flat_map { |label, readers| readers.map { |viewer| [ viewer, label, [ ending ] ] } })
        expect(shot.fetch("another seat").fetch("GET /games/:public_id")[1]).to include("Game over: Germany won with 18 supply centers")
        expect(shot.fetch("the host, with no seat").fetch("GET /games/:public_id/host")[1]).to include("Game over: Germany won with 18 supply centers")
      end
    end

    # A retired game shows nothing that was never public, to anyone, the seat that entered it included
    # (docs/behavior/secrecy.md, "A retired game"). Its own orders cannot be saved, so each state is written while the game is unretired and
    # retired again at one instant.
    describe "a retired game" do
      include ActiveSupport::Testing::TimeHelpers

      let(:instant) { Time.current.change(usec: 0) }
      let(:everyone) { viewers.merge("England" => england_phone) }
      let(:states) { [ [ :one, false ], [ :all, false ], [ :other, false ], [ :all, true ], [ :none, true ] ] }
      let(:history) { "GET /games/:public_id/history" }
      let(:orders_route) { "GET /games/:public_id/phases/:number/orders" }

      def retired_snapshot(name, submit: false)
        game.update_columns(retired_at: nil)
        set_orders(name, submit: submit)
        travel_to(instant) { game.retire! }
        snapshot(everyone)
      end

      def saved_texts = ENTRIES.values_at(:one, :all, :other).flat_map(&:values).uniq.map { |spec| ERB::Util.html_escape(json_of(order_for(spec))) }

      # The words of a page as they are read: an order's words are split over several elements.
      def reading(body) = Nokogiri::HTML5(body).text.squish

      # No response but the style guide's samples reads any of the words or holds any order's JSON.
      def expect_nowhere(shot, words)
        shot.each do |viewer, routes|
          routes.each do |label, (_status, body)|
            next if label == "GET /styleguide"

            saved_texts.each { |json| expect(body).not_to include(json), "#{viewer} on #{label}" }
            read = reading(body)
            words.each { |text| expect(read).not_to include(text), "#{viewer} on #{label}" }
          end
        end
      end

      def answers_the_same_in_every_state
        everyone # built while the game is in play: the step-in among them is refused once it is retired
        baseline = retired_snapshot(:none)
        expect(baseline.values.flat_map(&:keys).uniq.size).to eq(SecrecyRoutes.sweeps(context).size)
        states.each do |name, submit|
          changed = differences(baseline, retired_snapshot(name, submit: submit))
          expect(changed).to be_empty, "the pages of the retired game changed when England's orders became #{name}#{', submitted' if submit}: #{changed.join('; ')}"
        end
        baseline
      end

      it "answers every viewer, England included, the same whatever England had ordered" do
        baseline = answers_the_same_in_every_state
        status = ->(viewer, key) { baseline.fetch(viewer).fetch(key).first }

        # Real pages are compared: the seats and the host reach theirs, and the order screen goes to the seat page.
        expect([ status.call("England", "GET /games/:public_id"), status.call("another seat", history), status.call("the host, with no seat", "GET /games/:public_id/host") ]).to eq([ 200, 200, 200 ])
        expect([ status.call("England", orders_route), status.call("another seat", orders_route), status.call("a stranger", orders_route) ]).to eq([ 303, 303, 404 ])
        expect(status.call("the host, stepped into France", "GET /games/:public_id/host/seats/:power/phases/:number/orders [france]")).to eq(404)
        expect(status.call("England", "GET /games/:public_id/phases/:number/results")).to eq(404) # the phase is never revealed
        expect_nowhere(retired_snapshot(:all, submit: true), [ "Move to North Sea (NTH)", "Move to Yorkshire (YOR)" ])
      end

      describe "retired with the phase after a reveal open" do
        let(:open_number) { 2 }
        # Phase 1 is revealed (England lvp to yor, France mar to pie); what England saves in phase 2 is never revealed.
        let!(:revealed_phase) do
          first = game.current_phase
          england_seat.save_orders!(first, { "lvp" => json_of(move(:england, :lvp, :yor)) }, submit: true)
          france_seat_and_token.first.save_orders!(first, { "mar" => json_of(move(:france, :mar, :pie)) }, submit: true)
          created.session.post "/games/#{id}/host/phases/1/reveal"
          created.session.get "/games/#{id}/host" # consumes the "was revealed" flash, which no sweep request would repeat
          first.reload
        end
        let(:context) do
          SecrecyRoutes::Context.new(id: id, code: game.join_code, host_account: created.account, france_token: france_seat_and_token.last, open: 2, revealed: 1, pending_invitation: invitations.first.id, finished_invitation: invitations.last.id, account: invited.id)
        end

        def set_orders(name, submit: false) = set_orders2(name, submit: submit)

        def saved_texts
          ORDERS2.values.flat_map(&:values).uniq.map { |spec| ERB::Util.html_escape(json_of(move(:england, *spec))) }
        end

        it "answers every viewer, England included, the same whatever England had ordered in the open phase" do
          baseline = answers_the_same_in_every_state
          status = ->(viewer, key) { baseline.fetch(viewer).fetch(key).first }
          results = "GET /games/:public_id/phases/:number/results (revealed)"

          expect([ status.call("another seat", results), status.call("England", history), status.call("a stranger", results) ]).to eq([ 200, 200, 404 ])
          shot = retired_snapshot(:other, submit: true)
          expect_nowhere(shot, WORDS2)
          expect(reading(shot.fetch("another seat").fetch(results)[1])).to include("Move to Yorkshire (YOR)") # the revealed phase reads as before
        end
      end

      describe "retired while a reopened phase was open" do
        # Phase 1: England lvp to yor and France mar to pie, revealed, then reopened. What England saves after that was never revealed.
        let!(:reopened) do
          england_seat.save_orders!(phase, { "lvp" => json_of(move(:england, :lvp, :yor)) }, submit: true)
          france_seat_and_token.first.save_orders!(phase, { "mar" => json_of(move(:france, :mar, :pie)) }, submit: true)
          phase.reveal!
          game.reopen_latest!(1)
          phase.reload
        end

        it "answers every viewer, England included, the same whatever England had ordered since the reopening" do
          baseline = answers_the_same_in_every_state
          status = ->(viewer, key) { baseline.fetch(viewer).fetch(key).first }
          replaced = "GET /games/:public_id/phases/:number/replaced/:reopening"

          expect([ status.call("another seat", replaced), status.call("England", history), status.call("a stranger", replaced) ]).to eq([ 200, 200, 404 ])
          expect(Nokogiri::HTML5(baseline.fetch("another seat").fetch(history)[1]).at_css("[data-reopened-block]")).to be_present
          shot = retired_snapshot(:other, submit: true)
          expect_nowhere(shot, [ "Move to English Channel (ENG)", "Move to Norwegian Sea (NWG)", "Move to Wales (WAL)" ])
          expect(reading(shot.fetch("another seat").fetch(replaced)[1])).to include("Move to Yorkshire (YOR)") # public once, so still readable
        end
      end

      it "shows the game's name on the host page, the host's account page and an admin's lists only" do
        everyone
        shot = retired_snapshot(:none)
        holding = shot.flat_map { |viewer, routes| routes.select { |_label, response| response[1].include?(game_name) }.keys.map { |label| [ viewer, label ] } }

        admins = [ "an admin" ].product([ "GET /admin/hosts", "GET /admin/games" ])
        expect(holding).to match_array(name_host_viewers.product([ "GET /games/:public_id/host", "GET /account" ]) + admins)
      end
    end

    # The one sanctioned way for the host to see or change another seat's orders before the reveal.
    describe "the step-in" do
      let(:stepped_host) { sign_in_session(created.account).first }
      let(:england_screen) { "/games/#{id}/host/seats/england/phases/1/orders" }

      def rows_of(session) = Nokogiri::HTML5(session.response.body).css(".unit-row__order").map { |row| row.text.squish }

      it "shows the host stepped into England only England's orders, and nothing else on the host's pages moves" do
        set_orders(:all)
        stepped_host.post "/games/#{id}/host/seats/england/phases/1/step-in"
        stepped_host.get england_screen

        expect(stepped_host.response).to have_http_status(:ok)
        expect(rows_of(stepped_host)).to eq([ "Hold", "Move to North Sea (NTH)", "Move to Yorkshire (YOR)" ]) # EDI holds, LON and LVP move
        [ "/games/#{id}/host/seats/france/phases/1/orders", "/games/#{id}/host/seats/france/phases/1/orders/par" ].each do |path|
          stepped_host.get path
          expect(stepped_host.response).to have_http_status(:not_found), path
        end

        pages = [ "/games/#{id}/host", "/games/#{id}/host/phases/1/reveal" ]
        read = -> { pages.map { |path| stepped_host.get(path) && normalized(stepped_host.response) } }
        before = read.call
        set_orders(:other)
        expect(read.call).to eq(before)
      end

      it "writes the record before any request shows France's order" do
        france = game.seats.find_by(power: "france")
        france.save_orders!(phase, { "par" => json_of(rules_order(:hold, :france, :par)) })
        confirmation = "/games/#{id}/host/seats/france/phases/1/step-in"
        screen = "/games/#{id}/host/seats/france/phases/1/orders"
        log = []

        [ [ :get, confirmation ], [ :get, screen ], [ :post, confirmation ], [ :get, screen ] ].each do |verb, path|
          inserted = false
          counter = ->(*, payload) { inserted ||= payload[:sql].to_s.match?(/INSERT INTO "step_ins"/) }
          ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { stepped_host.public_send(verb, path) }
          log << { inserted: inserted, shows_order: rows_of(stepped_host).include?("Hold") }
        end

        expect(log.map { |entry| entry[:inserted] }).to eq([ false, false, true, false ])
        expect(log.map { |entry| entry[:shows_order] }).to eq([ false, false, false, true ]) # the first request that shows it comes after the INSERT
      end

      it "shows the host's pages no order, count or ordered unit of any seat while stepped in" do
        set_orders(:all, submit: true)
        stepped_host.post "/games/#{id}/host/seats/france/phases/1/step-in"

        [ "/games/#{id}/host", "/games/#{id}/host/phases/1/reveal", "/games/#{id}/host/seats/england/phases/1/step-in" ].each do |path|
          stepped_host.get path
          body = stepped_host.response.body
          expect(body).not_to match(/\bordered\b|\d of \d/), path
          expect(Nokogiri::HTML5(body).css(".unit-row__order, select, option")).to be_empty, path
          expect(body).not_to include(ERB::Util.html_escape(json_of(order_for(ENTRIES[:all]["lon"])))), path
        end
      end
    end
  end
end

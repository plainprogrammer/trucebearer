require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Over HTTP: the host's confirmation and the draw, who may reach them, the order in which a refusal answers, what every
# phone is told, how a drawn game reads on every page, and how reopening takes the draw back.
RSpec.describe "Declaring a draw", type: :request do
  include RulesHelpers
  include ResultsFixtures
  include ActiveSupport::Testing::TimeHelpers

  around do |example|
    original = ActionController::Base.allow_forgery_protection
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = original
  end

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let(:england) { game.seats.find_by(power: "england") }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let(:france_phone) { open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france_and_token.last } } }
  let(:phase1) { game.phases.find_by(number: 1) }
  let(:phase2) { game.phases.find_by(number: 2) }
  let(:draw_path) { "/games/#{id}/host/phases/1/draw" }
  let(:reopen_path) { "/games/#{id}/host/phases/1/reopen" }
  let(:sentence) { "Game over: the table agreed a draw." }
  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }

  def page(session = host) = Nokogiri::HTML5(session.response.body)

  def stranger_page?(response) = response.status == 404 && response.body.include?("We can't find that page.")

  def hold(power, at) = json_of(rules_order(:hold, power, at))

  def banners(session = host) = page(session).css(".banner").map { |banner| banner.text.squish }

  def raw(kind) = ActionCable.server.pubsub.broadcasts("#{kind}:#{id}")

  # Phase 1 revealed with England's and France's holds; Fall 1901 (phase 2) opens.
  def reveal_first!
    england.save_orders!(phase1, { "lon" => hold(:england, :lon) }, submit: true)
    france.save_orders!(phase1, { "par" => hold(:france, :par) }, submit: true)
    phase1.reveal!
  end

  # Phase 2 holds one saved order from each of two seats and one step-in.
  def fill_second!
    england.save_orders!(phase2, { "lon" => hold(:england, :lon) }, submit: true)
    france.save_orders!(phase2, { "par" => hold(:france, :par) })
    StepIn.record!(phase: phase2, seat: france)
  end

  def state = [ Draw.count, game.phases.count, SavedOrder.count, Submission.count, StepIn.count, Reopening.count ]

  describe "the draw" do
    before do
      reveal_first!
      fill_second!
    end

    it "ends the game, removes the open phase with what it held, stores one record and goes to the host page with the banner" do
      removed_position = phase2.position
      removed_id = phase2.id
      host.post draw_path

      expect(host.response).to have_http_status(:see_other)
      expect(host.response.location).to eq("http://www.example.com/games/#{id}/host")
      expect(game).to be_over
      expect(game.phases.pluck(:number)).to eq([ 1 ])
      expect([ SavedOrder, Submission, StepIn ].map { |model| model.where(phase_id: removed_id).count }).to eq([ 0, 0, 0 ])
      draw = Draw.sole
      expect(draw.phase).to eq(phase1)
      expect(draw.discarded["phase"]["number"]).to eq(2)
      expect(draw.discarded["step_ins"].size).to eq(1)
      expect(draw.position).to eq(removed_position)
      expect(draw.discarded.to_json).not_to match(/lon|par|hold/i)
      host.follow_redirect!
      expect(banners).to include("The game ended in a draw.")
      expect(page.css("[data-game-over]").map { |line| line.text.squish }).to eq([ sentence ]) # the game-over line, and the banner above is the news
      expect(page.text).not_to match(/saved order|It holds/)
    end
  end

  describe "the confirmation" do
    before do
      reveal_first!
      fill_second!
    end

    it "is the danger confirmation, says what ends, gives the count and writes nothing and sets no cookie" do
      before = state
      host.get draw_path

      expect(host.response).to have_http_status(:ok)
      expect(page.at_css("h1").text).to eq("Declare a draw")
      expect(page.at_css(".confirm .button--danger").text).to eq("Declare a draw")
      expect(page.css(".confirm a").map(&:text)).to include("Back")
      expect(page.css(".confirm a").find { |a| a.text == "Back" }["href"]).to eq("/games/#{id}/host")
      text = page.at_css(".confirm").text.squish
      expect(text).to include("ends the game").and include("results of every phase stay").and include("no phase can be ordered after it")
      expect(text).to include("Every phone is told")
      expect(text).to include("Fall 1901 · Movement will be removed. It holds 2 saved orders and 1 step-in.")
      expect(text).to include("you can take the draw back later by opening Spring 1901 · Movement again")
      expect(host.response.headers["Cache-Control"]).to include("no-store")
      expect(host.response.headers["Set-Cookie"].to_s).not_to match(/(?:host|seat|step_in)_/) # the form token's session cookie is the only one a page may set
      expect(state).to eq(before)
    end

    it "says nothing was saved when nothing was" do
      SavedOrder.where(phase_id: phase2.id).destroy_all
      StepIn.where(phase_id: phase2.id).delete_all
      host.get draw_path

      expect(page.text).to include("Nothing has been saved in it, so nothing is lost.")
    end

    it "shows no order, province, seat or submitted state: the count is a total" do
      host.get draw_path

      expect(page.at_css(".confirm").text).not_to match(/England|France|Submitted|\blon\b|\bpar\b|\bhold\b/i)
    end
  end

  describe "a draw that is refused" do
    def banner_after(verb, path)
      host.public_send(verb, path)
      expect(host.response).to have_http_status(:see_other), "#{verb} #{path}"
      expect(host.response.location).to eq("http://www.example.com/games/#{id}/host")
      host.follow_redirect!
      banners
    end

    it "says a phase must be revealed first when none has been, for the page and the POST, and writes nothing" do
      before = state
      [ :get, :post ].each { |verb| expect(banner_after(verb, draw_path)).to include("Reveal a phase before declaring a draw.") }
      expect(state).to eq(before)
    end

    it "says the game moved on for a number that is not the latest revealed phase" do
      reveal_first!
      phase2.reveal!
      before = state

      [ :get, :post ].each { |verb| expect(banner_after(verb, draw_path)).to include("The game has moved on. Check the host page and try again.") }
      expect(state).to eq(before)
    end

    it "names the open phase when it is itself a reopened phase, including phase 1 reopened, and it beats 'none revealed'" do
      reveal_first!
      host.post reopen_path # phase 1 is open again, nothing is revealed
      [ :get, :post ].each { |verb| expect(banner_after(verb, draw_path)).to include("Reveal Spring 1901 · Movement again before declaring a draw.") }

      phase1.reload.reveal!
      phase2.reload.reveal!
      host.post "/games/#{id}/host/phases/2/reopen"
      before = state
      [ :get, :post ].each { |verb| expect(banner_after(verb, "/games/#{id}/host/phases/2/draw")).to include("Reveal Fall 1901 · Movement again before declaring a draw.") }
      expect(state).to eq(before)
    end

    it "says the game is already over, ahead of every other reason, for the page and for a repeat" do
      reveal_first!
      host.post draw_path
      before = state

      [ :get, :post ].each { |verb| expect(banner_after(verb, draw_path)).to include("The game is already over.") }
      expect(state).to eq(before)
      expect(Draw.count).to eq(1)
    end

    it "gives the stranger response for a number that is not plain, unknown, or after the current phase, and writes nothing" do
      reveal_first!
      before = state

      %w[01 1.5 abc 0 3 9].each do |number|
        [ :get, :post ].each do |verb|
          host.public_send(verb, "/games/#{id}/host/phases/#{number}/draw")
          expect(stranger_page?(host.response)).to be(true), "#{verb} #{number}"
        end
      end
      expect(state).to eq(before)
    end

    it "writes one draw and answers the second of two POSTs that passed the check together with 'The game is already over.'" do
      reveal_first!
      fill_second!
      host.post draw_path
      calls = 0
      allow_any_instance_of(Game).to receive(:draw_refusal).and_wrap_original { |original, *args| (calls += 1) == 1 ? nil : original.call(*args) } # the stale check
      host.post draw_path

      expect(host.response).to have_http_status(:see_other)
      host.follow_redirect!
      expect(banners).to include("The game is already over.")
      expect(Draw.count).to eq(1)
    end
  end

  describe "the host page's entry" do
    def draw_links(session = host) = page(session).css("a").select { |a| a["href"].to_s.match?(%r{/draw\z}) }

    it "names the latest revealed phase when the game is not over, a phase is revealed and the open phase is not reopened" do
      reveal_first!
      host.get "/games/#{id}/host"

      expect(draw_links.map { |a| [ a["href"], a.text ] }).to eq([ [ draw_path, "Declare a draw after Spring 1901 · Movement" ] ])
      expect(page.at_css("section[aria-labelledby=host-heading]").css("a").map(&:text)).to include("Declare a draw after Spring 1901 · Movement")
    end

    it "is not offered with nothing revealed, with a reopened open phase, or in a game that is over" do
      host.get "/games/#{id}/host"
      expect(draw_links).to be_empty

      reveal_first!
      host.post reopen_path
      host.get "/games/#{id}/host"
      expect(draw_links).to be_empty

      phase1.reload.reveal!
      host.post "/games/#{id}/host/phases/1/draw"
      host.get "/games/#{id}/host"
      expect(draw_links).to be_empty
    end

    it "is on no seat page, order screen or picker" do
      reveal_first!
      [ [ host, "/games/#{id}" ], [ france_phone, "/games/#{id}" ], [ france_phone, "/games/#{id}/phases/2/orders" ], [ france_phone, "/games/#{id}/phases/2/orders/par" ] ].each do |session, path|
        session.get path
        expect(session.response).to have_http_status(:ok), path
        expect(session.response.body).not_to match(%r{/draw\b}), path
      end
    end
  end

  describe "who may reach it" do
    before { reveal_first! }

    it "gives a seat, a stranger, a junk cookie and another game's host the stranger response for both routes, and writes nothing" do
      before = state
      other = create_game
      sessions = [ france_phone, open_session, junk_session(id), other.session ]
      sessions.each_with_index do |session, index|
        [ :get, :post ].each do |verb|
          session.public_send(verb, draw_path)
          expect(stranger_page?(session.response)).to be(true), "#{verb} by viewer #{index}"
        end
      end
      expect(state).to eq(before)
    end

    it "refuses the POST without a form token, and changes nothing; with the page's token it is accepted" do
      ActionController::Base.allow_forgery_protection = true
      before = state
      refused = begin
        host.post draw_path
        host.response.status == 422
      rescue ActionController::InvalidAuthenticityToken
        true
      end
      expect(refused).to be(true)
      expect(state).to eq(before)

      host.get draw_path
      token = page.at_css(".confirm input[name=authenticity_token]")["value"]
      host.post draw_path, params: { authenticity_token: token }
      expect(host.response).to have_http_status(:see_other)
      expect(Draw.count).to eq(1)
    end
  end

  describe "everyone is told" do
    before do
      reveal_first!
      fill_second!
    end

    it "sends exactly one content-free refresh, byte for byte, and nothing for a refused draw" do
      before = [ raw("results").size, raw("seat_status").size ]
      host.post draw_path

      expect(raw("results").size).to eq(before.first + 1)
      expect(raw("seat_status").size).to eq(before.last)
      expect(raw("results").last).to eq(raw("results").first) # the reveal's message, the same bytes
      expect(raw("results").last).to eq(ActiveSupport::JSON.encode(game.refresh_message))
      expect(raw("results").last).not_to match(/Spring|Fall|\blon\b|\bpar\b|saved order/)
      after_draw = [ raw("results").size, raw("seat_status").size ]
      host.post draw_path # refused: the game is over
      expect([ raw("results").size, raw("seat_status").size ]).to eq(after_draw)
    end

    it "sends nothing when the write fails, and swallows nothing" do
      allow(Draw).to receive(:create!).and_raise(ActiveRecord::StatementInvalid, "boom")
      before = [ raw("results").size, state ]

      begin
        host.post draw_path
      rescue ActiveRecord::StatementInvalid
        nil
      end

      expect(host.response).not_to have_http_status(:see_other)
      expect([ raw("results").size, state ]).to eq(before)
      expect(game.reload).not_to be_over
    end

    it "keeps the draw and logs one warning naming only the class when the cable fails" do
      allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise(StandardError, "secret detail")
      warnings = []
      allow(Rails.logger).to receive(:warn) { |message| warnings << message }

      host.post draw_path

      expect(host.response).to have_http_status(:see_other)
      expect(Draw.count).to eq(1)
      expect(warnings).to eq([ "results broadcast failed: StandardError" ])
    end
  end

  describe "a drawn game on every page" do
    before do
      reveal_first!
      fill_second!
      host.post draw_path
    end

    def follow(session)
      paths = [ URI(session.request.url).path ]
      3.times do
        break unless session.response.redirect?

        session.follow_redirect!
        paths << URI(session.request.url).path
      end
      expect(session.response).not_to be_redirect, "still redirecting: #{paths.inspect}"
      paths
    end

    it "says the game ended in a draw once on the seat page, the host page and the last results pages, with no order, status or reveal control" do
      [ [ france_phone, "/games/#{id}" ], [ host, "/games/#{id}/host" ], [ france_phone, "/games/#{id}/phases/1/results" ], [ host, "/games/#{id}/host/phases/1/results" ] ].each do |session, path|
        session.get path
        expect(session.response).to have_http_status(:ok), path
        expect(page(session).css("[data-game-over]").map { |line| line.text.squish }).to eq([ sentence ]), path
        expect(page(session).text).not_to include("Game over: England won"), path
        expect(page(session).css(".submit-bar, #seat-status, #turn")).to be_empty, path
      end
    end

    it "offers the reopen entry as the host page's only control that writes game state" do
      host.get "/games/#{id}/host"
      hrefs = page.css("a").map { |a| a["href"].to_s }

      expect(hrefs.grep(%r{/reopen\z})).to eq([ reopen_path ])
      expect(hrefs.grep(%r{/reveal|/position|/step-in|/reissue|/draw})).to be_empty
      expect(page.css("form").map { |form| form["action"].to_s }.grep(%r{/reveal|/position|/step-in|/reissue|/draw})).to be_empty
    end

    it "says on the history page that the table agreed a draw by the draw's row only, once" do
      france_phone.get "/games/#{id}/history"

      expect(page(france_phone).css("[data-game-over]")).to be_empty
      expect(page(france_phone).text.scan("a draw that the table agreed").size).to eq(1)
    end

    it "sends a seat's order screen and picker, for the phase it had open and the one that was removed, to the page that says the game is over" do
      france_phone.get "/games/#{id}/phases/2/orders" # the removed phase
      expect(france_phone.response).to have_http_status(:see_other)
      expect(follow(france_phone)).to eq([ "/games/#{id}/phases/2/orders", "/games/#{id}" ])
      expect(page(france_phone).text).to include(sentence)

      %w[orders orders/par].each do |tail|
        france_phone.get "/games/#{id}/phases/1/#{tail}"
        expect(follow(france_phone)).to eq([ "/games/#{id}/phases/1/#{tail}", "/games/#{id}/phases/1/results" ]), tail
      end
    end

    it "refuses an orders PUT with the 409 page and saves nothing, and ends a write meeting the removed phase with nothing stored" do
      before = SavedOrder.count
      france_phone.put "/games/#{id}/phases/1/orders", params: { orders: { "par" => hold(:france, :par) } }
      expect(france_phone.response).to have_http_status(:conflict)
      france_phone.put "/games/#{id}/phases/2/orders", params: { orders: { "par" => hold(:france, :par) } }
      expect(france_phone.response.status).to be < 500
      expect(SavedOrder.count).to eq(before)
    end

    it "sends the reveal, step-in, reissue and position pages and their writes to the host page, changing nothing" do
      before = [ state, france.reload.token_digest ]
      {
        get: [ "/games/#{id}/host/phases/1/reveal", "/games/#{id}/host/seats/france/phases/1/step-in", "/games/#{id}/host/seats/france/reissue",
               "/games/#{id}/host/phases/1/position", "/games/#{id}/host/phases/1/position/date" ],
        post: [ "/games/#{id}/host/phases/1/reveal", "/games/#{id}/host/seats/france/phases/1/step-in", "/games/#{id}/host/seats/france/reissue" ],
        put: [ "/games/#{id}/host/phases/1/position/date" ]
      }.each do |verb, paths|
        paths.each do |path|
          host.public_send(verb, path, params: { date: { season: "spring", year: "1902" } })
          expect(follow(host)).to eq([ path, "/games/#{id}/host" ]), "#{verb} #{path}"
        end
      end
      expect([ state, france.reload.token_digest ]).to eq(before)
      expect(page.text.scan(sentence).size).to eq(1)
    end

    it "refuses the game-state methods of the model when there is no open phase" do
      expect { game.reissue_seat!(france) }.to raise_error(Game::Over)
      expect { game.edit_position!(1, { "action" => "date_set", "to_season" => "spring", "to_year" => 1902 }) }.to raise_error(Game::Over)
    end
  end

  describe "the history of a standing draw" do
    before do
      reveal_first!
      fill_second!
      host.post draw_path
    end

    it "puts the draw's row first, above the standings and the timeline, for the host with the removed lines and for a seat without" do
      host.get "/games/#{id}/history"
      expect(page.css("[data-standing-draw], .sc-table, [data-timeline]").map(&:name)).to eq(%w[section table ol])
      expect(page.at_css("[data-standing-draw]").text.squish).to include("The host declared a draw that the table agreed at").and include("Fall 1901 · Movement was removed")
      expect(page.css("[data-standing-draw] [data-removed] li").map { |line| reading_text(line) }).to match([ a_string_starting_with("The host stepped in for France at") ])

      france_phone.get "/games/#{id}/history"
      expect(page(france_phone).css("[data-standing-draw], .sc-table, [data-timeline]").map(&:name)).to eq(%w[section table ol])
      expect(page(france_phone).at_css("[data-standing-draw]").text.squish).to include("Fall 1901 · Movement was removed")
      expect(page(france_phone).css("[data-removed]")).to be_empty
    end
  end

  describe "the history of a draw whose removed phase held nothing to list" do
    it "draws no list for the host, which would show as a bare bar under the sentence" do
      reveal_first!
      host.post draw_path
      host.get "/games/#{id}/history"

      expect(page.at_css("[data-standing-draw]").text.squish).to include("Fall 1901 · Movement was removed")
      expect(page.css("[data-removed]")).to be_empty
    end
  end

  describe "the standings of a draw" do
    it "show the board as corrected in the removed phase" do
      reveal_first!
      game.edit_position!(2, { "action" => "owner_set", "center" => "bel", "to" => "germany" })
      host.post draw_path
      host.get "/games/#{id}/host"

      rows = page.css(".sc-table tbody tr").to_h { |row| cells = row.css("th, td").map { |cell| cell.text.squish }; [ cells.first, cells.drop(1) ] }
      expect(rows["Germany"]).to eq(%w[4 3])
      expect(rows["England"]).to eq(%w[3 3])
    end
  end

  describe "reopening a drawn game" do
    before do
      reveal_first!
      fill_second!
      host.post draw_path
    end

    it "says the draw is withdrawn, with no count sentence and no winner sentence" do
      host.get reopen_path

      expect(host.response).to have_http_status(:ok)
      text = page.at_css(".confirm").text.squish
      expect(text).to include("The table agreed a draw after this phase. Reopening it withdraws the draw: the game goes on from here until a reveal ends it again, or the host declares a draw again.")
      expect(text).not_to match(/It holds|will be removed|Nothing has been saved|ended the game|takes back the winner/)
    end

    it "withdraws the draw, opens the phase with its orders, does not bring back the removed phase, and shows the withdrawn draw where the history puts it" do
      host.post reopen_path
      expect(host.response).to have_http_status(:see_other)
      host.follow_redirect!

      expect(banners).to include("Spring 1901 · Movement is open again.")
      expect(game).not_to be_over
      expect(game.draw).to be_nil
      expect(Draw.count).to eq(1)
      expect(game.phases.pluck(:number)).to eq([ 1 ])
      expect(SavedOrder.pluck(:phase_id).uniq).to eq([ phase1.id ])
      expect(page.text).not_to include("Game over")

      host.get "/games/#{id}/history"
      expect(page.css("[data-standing-draw], .sc-table")).to be_empty
      expect(page.at_css("[data-open-block]").text.squish).to include("The host declared a draw that the table agreed at").and include("The host stepped in for France at")

      phase1.reload.reveal!
      expect(StepIn.count).to eq(0) # the removed phase's rows live only in the draw's record
      france_phone.get "/games/#{id}/history"
      row = page(france_phone).css("[data-event-log] > li").map { |li| reading_text(li) }.find { |text| text.start_with?("The host declared a draw that the table agreed") }
      expect(row).to include("It was withdrawn when the host reopened Spring 1901 · Movement.")
      expect(page(france_phone).css("[data-removed]")).to be_empty
    end

    it "reads as a solo victory, never a draw, when the phase is revealed again with a corrected order that names a winner" do
      host.post reopen_path
      phase1.reload.update_columns(position: rules_position(units: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :england ] }))
      phase1.reload.reveal!

      expect(game).to be_over
      expect(game.draw).to be_nil
      [ [ france_phone, "/games/#{id}" ], [ host, "/games/#{id}/host" ], [ france_phone, "/games/#{id}/phases/1/results" ], [ host, "/games/#{id}/history" ] ].each do |session, path|
        session.get path
        expect(page(session).text).not_to include("Game over: the table agreed a draw"), path
        expect(page(session).text).not_to include("The game ended in a draw"), path
      end
      [ [ france_phone, "/games/#{id}" ], [ host, "/games/#{id}/host" ], [ host, "/games/#{id}/history" ] ].each do |session, path|
        session.get path
        expect(page(session).text.squish).to include("Game over: England won with 18 supply centers."), path
        expect(page(session).css("[data-standing-draw]")).to be_empty, path
      end
    end
  end
end

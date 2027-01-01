require "rails_helper"
require_relative "../support/rules_helpers"

# A host request can be past its host check when the game stops being that account's: they deleted their account, or the
# operator reassigned the game. Each write asks again under its own lock
# (docs/behavior/phase-lifecycle.md, "Who may write for a host").
# The game is taken away on a second connection, after the page's checks and before the write.
RSpec.describe "A host write whose host has changed", type: :request do
  include RulesHelpers

  # With the fixture transaction on, both threads would share one connection, and the other thread's write would empty the cache.
  self.use_transactional_tests = false

  after { [ Draw, Reopening, BoardFlag, PositionEdit, StepIn, Reissue, Submission, SavedOrder, Phase, Seat, Game, Session, Account ].each(&:delete_all) }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:host) { created.session }
  let(:base) { "/games/#{game.public_id}/host" }
  let!(:france) { game.take_seat!("france").first }

  def reveal_first = game.current_phase.reveal!

  # Every host route that writes: its verb and route pattern, the model method it writes through, what must be true first,
  # and the request.
  WRITES = {
    "closing joining" => { route: [ "POST", "host/close" ], write: [ Game, :close_joining! ], send: -> { host.post "#{base}/close" } },
    "retiring" => { route: [ "POST", "host/retire" ], write: [ Game, :retire! ], send: -> { host.post "#{base}/retire" } },
    "a reissue" => { route: [ "POST", "host/seats/:power/reissue" ], write: [ Game, :reissue_seat! ], send: -> { host.post "#{base}/seats/france/reissue" } },
    "a step-in" => { route: [ "POST", "host/seats/:power/phases/:number/step-in" ], write: [ Game, :step_in! ],
                     send: -> { host.post "#{base}/seats/france/phases/1/step-in" } },
    "a stepped-in save" => { route: [ "PUT", "host/seats/:power/phases/:number/orders" ], write: [ Seat, :save_orders! ],
                             first: -> { host.post "#{base}/seats/france/phases/1/step-in" },
                             send: -> { host.put "#{base}/seats/france/phases/1/orders", params: { orders: { "par" => json_of(rules_order(:hold, :france, :par)) } } } },
    "a flag dismissal" => { route: [ "POST", "host/phases/:number/board-flags/:id/dismiss" ], write: [ Game, :dismiss_board_flag! ],
                            first: -> { @flag = game.flag_board!(france, 1, "the board is wrong") },
                            send: -> { host.post "#{base}/phases/1/board-flags/#{@flag.id}/dismiss" } },
    "a reveal" => { route: [ "POST", "host/phases/:number/reveal" ], write: [ Phase, :reveal! ], send: -> { host.post "#{base}/phases/1/reveal" } },
    "a reopening" => { route: [ "POST", "host/phases/:number/reopen" ], write: [ Game, :reopen_latest! ], first: -> { reveal_first },
                       send: -> { host.post "#{base}/phases/1/reopen" } },
    "a draw" => { route: [ "POST", "host/phases/:number/draw" ], write: [ Game, :declare_draw! ], first: -> { reveal_first },
                  send: -> { host.post "#{base}/phases/1/draw" } },
    "adding a unit" => { route: [ "POST", "host/phases/:number/position/units" ], write: [ Game, :edit_position! ],
                         send: -> { host.post "#{base}/phases/1/position/units", params: { unit: { power: "england", type: "army", province: "yor" } } } },
    "moving a unit" => { route: [ "PATCH", "host/phases/:number/position/units/:province" ], write: [ Game, :edit_position! ],
                         send: -> { host.patch "#{base}/phases/1/position/units/lvp", params: { unit: { province: "yor" } } } },
    "removing a unit" => { route: [ "DELETE", "host/phases/:number/position/units/:province" ], write: [ Game, :edit_position! ],
                           send: -> { host.delete "#{base}/phases/1/position/units/lvp" } },
    "a center's owner" => { route: [ "PUT", "host/phases/:number/position/owners" ], write: [ Game, :edit_position! ],
                            send: -> { host.put "#{base}/phases/1/position/owners", params: { owner: { center: "bel", power: "england" } } } },
    "the board's date" => { route: [ "PUT", "host/phases/:number/position/date" ], write: [ Game, :edit_position! ],
                            send: -> { host.put "#{base}/phases/1/position/date", params: { date: { season: "fall", year: "1901" } } } }
  }.freeze

  # Everything of the game a host write could change. The host column is left out: taking the game away is what moved it.
  def written
    [ Game.find(game.id).attributes.except("host_account_id", "host_by_handover"),
      [ Seat, Phase, SavedOrder, Submission, StepIn, Reissue, PositionEdit, BoardFlag, Draw, Reopening ].map { |model| model.order(:id).map(&:attributes) } ]
  end

  def on_another_connection(&block)
    Thread.new { ActiveRecord::Base.connection_pool.with_connection(&block) }.join
  end

  def reassign(also_retire: false)
    id = game.id
    newcomer = make_account(email: unique_email)
    on_another_connection do
      elsewhere = Game.find(id)
      elsewhere.retire! if also_retire
      Game.assign_host!(elsewhere, newcomer)
    end
  end

  # Runs `before` just ahead of the model write, and remembers what the game held then.
  def intercept(model, method, **options)
    allow_any_instance_of(model).to receive(method).and_wrap_original do |original, *args, **keywords|
      expect(Game.connection.query_cache_enabled).to be(true) # without the cache this example would prove nothing
      reassign(**options)
      @held = written
      original.call(*args, **keywords)
    end
  end

  def expect_stranger
    expect(host.response).to have_http_status(:not_found)
    expect(host.response.body).to include("We can't find that page.")
    expect(written).to eq(@held)
  end

  WRITES.each do |name, write|
    it "refuses #{name}, writes nothing and answers as to a stranger" do
      instance_exec(&write[:first]) if write[:first]
      intercept(*write[:write])

      instance_exec(&write[:send])

      expect(@held).not_to be_nil, "the write was never reached"
      expect_stranger
    end
  end

  it "holds every host write route in the table" do
    routes = Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s
      next unless path.start_with?("/games/:public_id/host/") && !route.verb.empty? && route.verb != "GET"
      next if route.verb == "DELETE" && path.end_with?("/step-in") # leaving a step-in deletes a cookie and writes nothing

      [ route.verb, path.delete_prefix("/games/:public_id/") ]
    end

    expect(routes).to match_array(WRITES.values.map { |write| write[:route] })
  end

  it "answers as to a stranger, not with game over, when the game was retired as it was taken away" do
    intercept(Phase, :reveal!, also_retire: true)

    host.post "#{base}/phases/1/reveal"

    expect_stranger
  end

  it "answers as to a stranger when a page's own check finds the game over after the host check" do
    allow_any_instance_of(RevealsController).to receive(:find_open_or_redirect).and_wrap_original do |original|
      reassign(also_retire: true)
      @held = written
      original.call
    end

    host.post "#{base}/phases/1/reveal"

    expect_stranger
  end
end

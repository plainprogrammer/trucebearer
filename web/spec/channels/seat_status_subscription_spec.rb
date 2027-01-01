require "rails_helper"
require_relative "../support/results_fixtures"

# The signed name is the capability. SeatStatusChannel verifies it (through Turbo's own parent), accepts only the
# game's status stream, and sends the current snapshot as the subscriber arrives.
RSpec.describe SeatStatusChannel, type: :channel do
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:other) { Game.start!(host: host_account, power: "france").game }

  def signed(*streamables) = Turbo::StreamsChannel.signed_stream_name(streamables)

  def rows(message) = Nokogiri::HTML5.fragment(message).css("li.seat-status__row").to_h { |li| [ li["data-power"], li.at_css(".seat-status__state").text ] }

  before { stub_connection }

  it "transmits one snapshot on subscribing, and England's row reads Submitted when England has submitted" do
    game.seats.find_by(power: "england").save_orders!(game.current_phase, {}, submit: true)
    subscribe(signed_stream_name: signed(:seat_status, game.public_id))

    expect(subscription).to be_confirmed
    expect(subscription).to have_stream_from("seat_status:#{game.public_id}")
    expect(transmissions.size).to eq(1)
    expect(rows(transmissions.first).size).to eq(7)
    expect(rows(transmissions.first)).to include("england" => "Submitted", "france" => "Not joined")
  end

  it "transmits one more when a client resubscribes, and England reads Not submitted and the six powers nobody holds read Not joined" do
    subscribe(signed_stream_name: signed(:seat_status, game.public_id))
    subscribe(signed_stream_name: signed(:seat_status, game.public_id))

    expect(transmissions.size).to eq(2)
    expect(rows(transmissions.last)).to eq(%w[austria england france germany italy russia turkey].to_h { |power| [ power, power == "england" ? "Not submitted" : "Not joined" ] })
  end

  it "confirms a subscription to a game that is over and transmits nothing, since no phase is open" do
    owned = RulesEngine.supply_centers.first(RulesEngine.victory_centers).to_h { |center| [ center.to_sym, :germany ] }
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: owned)
    subscribe(signed_stream_name: signed(:seat_status, game.public_id))

    expect(subscription).to be_confirmed
    expect(transmissions).to be_empty
  end

  it "confirms a subscription with the game's signed status name and streams from the status stream" do
    subscribe(signed_stream_name: signed(:seat_status, game.public_id))

    expect(subscription).to be_confirmed
    expect(subscription).to have_stream_from("seat_status:#{game.public_id}")
  end

  it "rejects an unsigned name, a name signed with another key, and no name" do
    subscribe(signed_stream_name: "seat_status:#{game.public_id}")
    expect(subscription).to be_rejected

    forged = ActiveSupport::MessageVerifier.new("another key", serializer: JSON).generate("seat_status:#{game.public_id}")
    subscribe(signed_stream_name: forged)
    expect(subscription).to be_rejected

    subscribe
    expect(subscription).to be_rejected
    expect(transmissions).to be_empty
  end

  {
    "the game's general stream" => ->(game) { [ game ] },
    "the results stream" => ->(game) { [ :results, game.public_id, 1 ] },
    "a game that does not exist" => ->(_game) { [ :seat_status, "AAAAAAAAAAAA" ] },
    "an id with a suffix" => ->(game) { [ :seat_status, "#{game.public_id}:x" ] },
    "a short id" => ->(game) { [ :seat_status, game.public_id[0, 11] ] },
    "a long id" => ->(game) { [ :seat_status, "#{game.public_id}x" ] }
  }.each do |label, streamables|
    it "rejects a verified name for #{label}, and transmits nothing" do
      subscribe(signed_stream_name: signed(*streamables.call(game)))

      expect(subscription).to be_rejected
      expect(transmissions).to be_empty
    end
  end

  it "rejects a verified name with a trailing newline, and values that are not strings" do
    [ "seat_status:#{game.public_id}\n", [ "seat_status:#{game.public_id}" ], { "a" => 1 }, 42 ].each do |value|
      subscribe(signed_stream_name: Turbo.signed_stream_verifier.generate(value))

      expect(subscription).to be_rejected, value.inspect
    end
    expect(transmissions).to be_empty
  end

  it "hears nothing of another game's status, or of a broadcast to the game itself" do
    subscribe(signed_stream_name: signed(:seat_status, game.public_id))
    other.broadcast_seat_status
    Turbo::StreamsChannel.broadcast_update_to(game, target: "x", content: "y")

    expect(ActionCable.server.pubsub.broadcasts("seat_status:#{game.public_id}")).to be_empty
    expect(subscription.streams).to eq([ "seat_status:#{game.public_id}" ])
  end

  it "confirms a subscription to a retired game and transmits nothing, and a late broadcast sends nothing" do
    stale = Game.find(game.id)
    game.retire!

    subscribe(signed_stream_name: signed(:seat_status, game.public_id))
    stale.broadcast_seat_status

    expect(subscription).to be_confirmed
    expect(transmissions).to be_empty
    expect(ActionCable.server.pubsub.broadcasts("seat_status:#{game.public_id}")).to be_empty
    expect(ActionCable.server.pubsub.broadcasts("host_flags:#{game.public_id}")).to be_empty
  end
end

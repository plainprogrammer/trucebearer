require "rails_helper"

# The results name carries the phase the page was drawn for. ResultsChannel streams the game's results
# stream, and sends the reveal's own refresh to a subscriber whose phase has been revealed since.
RSpec.describe ResultsChannel, type: :channel do
  let(:game) { Game.start!(host: host_account, power: "england").game }

  def signed(*streamables) = Turbo::StreamsChannel.signed_stream_name(streamables)

  before { stub_connection }

  it "streams from the game's results stream and transmits nothing for an open phase" do
    subscribe(signed_stream_name: signed(:results, game.public_id, 1))

    expect(subscription).to be_confirmed
    expect(subscription).to have_stream_from("results:#{game.public_id}")
    expect(transmissions).to be_empty
  end

  it "transmits the reveal's own refresh to a page drawn for a phase that has been revealed since, and nothing for the open phase" do
    game.current_phase.reveal!
    broadcast = JSON.parse(ActionCable.server.pubsub.broadcasts("results:#{game.public_id}").last)
    subscribe(signed_stream_name: signed(:results, game.public_id, 1))

    expect(transmissions.map(&:to_str)).to eq([ broadcast ])
    expect(broadcast).to eq(%(<turbo-stream action="refresh"></turbo-stream>))
    expect(subscription).to have_stream_from("results:#{game.public_id}")

    subscribe(signed_stream_name: signed(:results, game.public_id, 2)) # the open phase: nothing more
    expect(transmissions.size).to eq(1)
  end

  it "is the same message a reveal broadcasts: one element with the one attribute action" do
    expect(game.refresh_message).to eq(%(<turbo-stream action="refresh"></turbo-stream>))
    expect(Nokogiri::HTML5.fragment(game.refresh_message).children.first.attributes.keys).to eq([ "action" ])
  end

  {
    "the status name" => ->(g) { [ :seat_status, g.public_id ] },
    "the game's general stream" => ->(g) { [ g ] },
    "no phase number" => ->(g) { [ :results, g.public_id ] },
    "a leading zero" => ->(g) { [ :results, g.public_id, "01" ] },
    "zero" => ->(g) { [ :results, g.public_id, 0 ] },
    "a suffix on the number" => ->(g) { [ :results, g.public_id, "1x" ] },
    "two numbers" => ->(g) { [ :results, g.public_id, 1, 2 ] },
    "a game that does not exist" => ->(_g) { [ :results, "AAAAAAAAAAAA", 1 ] },
    "an id with a suffix" => ->(g) { [ :results, "#{g.public_id}x", 1 ] }
  }.each do |label, streamables|
    it "rejects a verified name with #{label}, and transmits nothing" do
      game.current_phase.reveal! # so that a loose reading of the name would find a revealed phase to refresh
      subscribe(signed_stream_name: signed(*streamables.call(game)))

      expect(subscription).to be_rejected
      expect(transmissions).to be_empty
    end
  end

  # A number above the game's latest phase is a page drawn for a phase a reopening removed. It is behind, so it streams and is sent
  # the one refresh (these two examples were rejections before the reopening existed).
  it "streams and refreshes a page drawn for a phase above the game's latest, as one a reopening removed" do
    game.current_phase.reveal!
    [ 9, "99999999999999999999" ].each do |number|
      subscribe(signed_stream_name: signed(:results, game.public_id, number))

      expect(subscription).to be_confirmed
      expect(subscription).to have_stream_from("results:#{game.public_id}")
      expect(transmissions.last.to_str).to eq(%(<turbo-stream action="refresh"></turbo-stream>))
    end
  end

  # A page of a finished game names the ending it was drawn with: the reveal time, in seconds since 1970, of the phase that ended the game.
  describe "a page drawn for a game that was over" do
    include ActiveSupport::Testing::TimeHelpers

    let(:refresh) { %(<turbo-stream action="refresh"></turbo-stream>) }

    before { draw_after_phase_one }

    def draw_after_phase_one
      game.current_phase.reveal!
      game.declare_draw!(1)
    end

    def stamp = game.phases.find_by(number: 1).revealed_at.to_i.to_s

    def subscribe_as(ending) = subscribe(signed_stream_name: signed(:results, game.public_id, "over", ending))

    it "streams from the game's results stream and is sent nothing while that ending stands" do
      subscribe_as(stamp)

      expect(subscription).to be_confirmed
      expect(subscription).to have_stream_from("results:#{game.public_id}")
      expect(transmissions).to be_empty
    end

    # Both sides cut the reveal time to the second, so a stored fraction of a second does not make a current page look behind.
    it "is sent nothing when the stored reveal time has a fraction of a second" do
      phase = game.phases.find_by(number: 1)
      phase.update_columns(revealed_at: Time.utc(2026, 7, 1, 12, 30, 59.999999r))

      subscribe_as(Time.utc(2026, 7, 1, 12, 30, 59).to_i)

      expect(subscription).to be_confirmed
      expect(transmissions).to be_empty
    end

    it "is sent the one refresh after a reopening, and after the game has ended again" do
      drawn_with = stamp
      travel 1.minute
      game.reopen_latest!(1)

      subscribe_as(drawn_with)
      expect(transmissions.map(&:to_str)).to eq([ refresh ])

      game.current_phase.reveal!
      game.declare_draw!(1)
      subscribe_as(drawn_with)
      expect(transmissions.map(&:to_str)).to eq([ refresh, refresh ])
    end

    it "is sent the refresh for a game that is open, whatever the name says" do
      open_game = Game.start!(host: host_account, power: "france").game
      subscribe(signed_stream_name: signed(:results, open_game.public_id, "over", 1))

      expect(subscription).to be_confirmed
      expect(transmissions.map(&:to_str)).to eq([ refresh ])
    end

    {
      "no ending" => [ "over" ],
      "a zero ending" => [ "over", 0 ],
      "a leading zero" => [ "over", "01" ],
      "a suffix on the ending" => [ "over", "1x" ],
      "two endings" => [ "over", 1, 2 ],
      "a phase number too" => [ 1, "over", 1 ]
    }.each do |label, parts|
      it "rejects a verified name with #{label}, and transmits nothing" do
        subscribe(signed_stream_name: signed(:results, game.public_id, *parts))

        expect(subscription).to be_rejected
        expect(transmissions).to be_empty
      end
    end
  end

  it "rejects an unsigned name, another key's name, no name, a trailing newline and values that are not strings" do
    forged = ActiveSupport::MessageVerifier.new("another key", serializer: JSON).generate("results:#{game.public_id}:1")
    [ "results:#{game.public_id}:1", forged, nil ].each do |name|
      name ? subscribe(signed_stream_name: name) : subscribe
      expect(subscription).to be_rejected
    end

    [ "results:#{game.public_id}:1\n", [ "results:#{game.public_id}:1" ], { "a" => 1 }, 42 ].each do |value|
      subscribe(signed_stream_name: Turbo.signed_stream_verifier.generate(value))
      expect(subscription).to be_rejected, value.inspect
    end
    expect(transmissions).to be_empty
  end

  it "sends a retired game's refresh once to a page of any well-formed name, which the page it draws then drops" do
    game.current_phase.reveal!
    game.retire!

    [ [ 1 ], [ 2 ], [ 9 ], [ "over", "123" ] ].each do |parts|
      subscribe(signed_stream_name: signed(:results, game.public_id, *parts))

      expect(subscription).to be_confirmed
      expect(transmissions.map(&:to_str).last).to eq(game.refresh_message)
    end
    expect(transmissions.size).to eq(4)
  end
end

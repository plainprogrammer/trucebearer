require "rails_helper"
require_relative "../support/results_fixtures"

# Only the game's host account can subscribe to the host-flag stream, and a verified name alone is not enough: the connection's account has to
# be the host's. The name carries the ids of the flags the page was drawn with, so a page that is behind is sent the one refresh.
RSpec.describe HostFlagsChannel, type: :channel do
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "germany").game }
  let(:other_account) { make_account(email: "other@example.org") }
  let(:refresh) { %(<turbo-stream action="refresh"></turbo-stream>) }

  def signed(*streamables) = Turbo::StreamsChannel.signed_stream_name(streamables)

  def name_for(game, marker = "0") = signed(:host_flags, game.public_id, marker)

  def subscribed_as(account_id, name)
    stub_connection(account_id: account_id)
    subscribe(signed_stream_name: name)
  end

  it "confirms the host with the game's name and the current marker, streams from the game's host-flags stream and sends nothing" do
    subscribed_as(host_account.id, name_for(game))

    expect(subscription).to be_confirmed
    expect(subscription).to have_stream_from("host_flags:#{game.public_id}")
    expect(transmissions).to be_empty
  end

  it "rejects a connection with no account that holds the host page's real name (a seat, a guest, a stranger)" do
    game.take_seat!("france")
    subscribed_as(nil, name_for(game))

    expect(subscription).to be_rejected
    expect(transmissions).to be_empty
  end

  it "rejects a signed-in account that is not the host, and the host of another game" do
    other_game = Game.start!(host: other_account, power: "france").game

    subscribed_as(other_account.id, name_for(game))
    expect(subscription).to be_rejected

    subscribed_as(other_account.id, name_for(game, "3")) # a copied name with some other marker is no better
    expect(subscription).to be_rejected

    subscribed_as(host_account.id, name_for(other_game)) # the name for a game this account does not host
    expect(subscription).to be_rejected
    expect(transmissions).to be_empty
  end

  it "rejects every subscription to a game that has no host account, a signed-in one included" do
    legacy = legacy_game.game
    [ nil, host_account.id, other_account.id ].each do |account_id|
      subscribed_as(account_id, name_for(legacy))
      expect(subscription).to be_rejected, account_id.inspect
    end
  end

  {
    "the status name" => ->(g) { [ :seat_status, g.public_id ] },
    "the results name" => ->(g) { [ :results, g.public_id, 1 ] },
    "the game's general stream" => ->(g) { [ g ] },
    "no marker" => ->(g) { [ :host_flags, g.public_id ] },
    "a marker with a leading zero" => ->(g) { [ :host_flags, g.public_id, "01" ] },
    "a marker of zero and an id" => ->(g) { [ :host_flags, g.public_id, "0-1" ] },
    "a marker with a trailing hyphen" => ->(g) { [ :host_flags, g.public_id, "1-" ] },
    "a marker with a leading hyphen" => ->(g) { [ :host_flags, g.public_id, "-1" ] },
    "a marker with a doubled hyphen" => ->(g) { [ :host_flags, g.public_id, "1--2" ] },
    "a marker that is not digits" => ->(g) { [ :host_flags, g.public_id, "1x" ] },
    "a marker with a trailing newline" => ->(g) { [ :host_flags, g.public_id, "1\n" ] },
    "two markers" => ->(g) { [ :host_flags, g.public_id, "1", "2" ] },
    "a game that does not exist" => ->(_g) { [ :host_flags, "AAAAAAAAAAAA", "0" ] },
    "an id with a suffix" => ->(g) { [ :host_flags, "#{g.public_id}x", "0" ] }
  }.each do |label, streamables|
    it "rejects the host for a verified name with #{label}, and transmits nothing" do
      subscribed_as(host_account.id, signed(*streamables.call(game)))

      expect(subscription).to be_rejected
      expect(transmissions).to be_empty
    end
  end

  it "rejects an unsigned name, another key's name, no name, and values that are not strings, even for the host" do
    forged = ActiveSupport::MessageVerifier.new("another key", serializer: JSON).generate("host_flags:#{game.public_id}:0")
    [ "host_flags:#{game.public_id}:0", forged ].each do |name|
      subscribed_as(host_account.id, name)
      expect(subscription).to be_rejected
    end

    stub_connection(account_id: host_account.id)
    subscribe
    expect(subscription).to be_rejected

    [ "host_flags:#{game.public_id}:0\n", [ "host_flags:#{game.public_id}:0" ], { "a" => 1 }, 42 ].each do |value|
      subscribed_as(host_account.id, Turbo.signed_stream_verifier.generate(value))
      expect(subscription).to be_rejected, value.inspect
    end
    expect(transmissions).to be_empty
  end

  describe "catching up" do
    let!(:france) { game.take_seat!("france").first }

    before { stub_connection(account_id: host_account.id) } # one connection throughout, so transmissions add up

    def resubscribe(marker) = subscribe(signed_stream_name: name_for(game, marker))

    it "sends the one refresh to a page drawn before a flag was raised, and none to a page that is current" do
      flag = game.flag_board!(france, 1, nil)

      resubscribe("0")
      expect(subscription).to be_confirmed
      expect(subscription).to have_stream_from("host_flags:#{game.public_id}")
      expect(transmissions.map(&:to_str)).to eq([ refresh ])

      resubscribe(flag.id.to_s)
      expect(transmissions.size).to eq(1)
    end

    it "sends the refresh to a page whose flag has been dismissed or ended since, and to one that listed a flag that is not open now" do
      flag = game.flag_board!(france, 1, nil)
      game.dismiss_board_flag!(1, flag.id)

      resubscribe(flag.id.to_s)
      expect(transmissions.map(&:to_str)).to eq([ refresh ])

      resubscribe("0") # the page that was drawn after the dismissal
      expect(transmissions.size).to eq(1)
    end

    it "treats the marker 0 as current when no flag is open" do
      resubscribe("0")

      expect(transmissions).to be_empty
    end

    it "sends the refresh for a game that has since ended, where no marker is current" do
      centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
      reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })

      resubscribe("0")

      expect(subscription).to be_confirmed
      expect(transmissions.map(&:to_str)).to eq([ refresh ])
    end

    it "transmits the same bytes the broadcast carries, whatever the note, the power or the number of flags" do
      game.flag_board!(france, 1, "zz-note-zz")
      game.take_seat!("england").first.then { |seat| game.flag_board!(seat, 1, nil) }
      broadcast = JSON.parse(ActionCable.server.pubsub.broadcasts("host_flags:#{game.public_id}").last)

      resubscribe("0")

      expect(transmissions.map(&:to_str)).to eq([ broadcast ])
      expect(broadcast).to eq(refresh)
      expect(Nokogiri::HTML5.fragment(broadcast).children.first.attributes.keys).to eq([ "action" ])
    end
  end

  it "sends the host of a retired game the one refresh for any marker a page was drawn with" do
    name = name_for(game)
    game.retire!

    subscribed_as(host_account.id, name)

    expect(subscription).to be_confirmed
    expect(transmissions.map(&:to_str)).to eq([ game.refresh_message ])
  end
end

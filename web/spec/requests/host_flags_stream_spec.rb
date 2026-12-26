require "rails_helper"
require_relative "../support/results_fixtures"

# Which pages carry the signed host-flag name, and that nothing else does. The name is drawn on the host page of an open game and nowhere else,
# and its marker lists the open flags the page itself drew.
RSpec.describe "The host-flag stream on pages", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let!(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:france) { game.take_seat!("france") }
  let!(:germany) { game.take_seat!("germany") }

  def page(session) = Nokogiri::HTML5(session.response.body)

  def sources(session) = page(session).css("turbo-cable-stream-source")

  def flag_names(session)
    sources(session).select { |source| source["channel"] == "HostFlagsChannel" }.map { |source| Turbo.signed_stream_verifier.verified(source["signed-stream-name"]) }
  end

  def banner_ids(session) = page(session).css(".drift-flag form[action$='/dismiss']").map { |form| form["action"][%r{/board-flags/(\d+)/dismiss}, 1].to_i }

  it "gives the host page one host-flag source whose name is the game's id and 0 when no flag is open" do
    host.get "/games/#{id}/host"

    expect(flag_names(host)).to eq([ "host_flags:#{id}:0" ])
    expect(sources(host).map { |source| source["channel"] }).to match_array(%w[SeatStatusChannel ResultsChannel HostFlagsChannel])
  end

  it "names the ids of the banners the page drew, ascending, whatever order the banners are in" do
    late = game.flag_board!(germany.first, 1, nil) # Germany sorts after France in the banners' power order
    early = game.flag_board!(france.first, 1, "x")
    host.get "/games/#{id}/host"

    expect(banner_ids(host)).to eq([ early.id, late.id ]) # power order: France, then Germany
    expect(banner_ids(host).sort).to eq([ late.id, early.id ].sort)
    expect(flag_names(host)).to eq([ "host_flags:#{id}:#{[ early.id, late.id ].sort.join('-')}" ])
  end

  it "names only the flags still open: an ended flag and a flag of a revealed phase are not in the marker" do
    gone = game.flag_board!(france.first, 1, nil)
    game.dismiss_board_flag!(1, gone.id)
    kept = game.flag_board!(germany.first, 1, nil)
    host.get "/games/#{id}/host"
    expect(flag_names(host)).to eq([ "host_flags:#{id}:#{kept.id}" ])

    game.current_phase.reveal!
    host.get "/games/#{id}/host"
    expect(flag_names(host)).to eq([ "host_flags:#{id}:0" ])
  end

  it "gives no other page the name: the seat pages, the order screen, the reveal screen, a stepped-in page and the results pages" do
    flag = game.flag_board!(france.first, 1, "x")
    [ "/games/#{id}", "/games/#{id}/phases/1/orders", "/games/#{id}/phases/1/orders/lon", "/games/#{id}/host/phases/1/reveal" ].each do |path|
      host.get path
      expect(flag_names(host)).to be_empty, path
    end

    other_seat = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france.last } }
    other_seat.get "/games/#{id}"
    expect(flag_names(other_seat)).to be_empty

    stepped = sign_in_session(created.account).first
    stepped.post "/games/#{id}/host/seats/france/phases/1/step-in"
    stepped.get "/games/#{id}/host/seats/france/phases/1/orders"
    expect(flag_names(stepped)).to be_empty
    expect(flag.reload).to be_present
  end

  it "gives a stranger, a seat that asks for the host page, and the stranger response for another game no name at all" do
    strangers = [ open_session, open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france.last } }, create_game.session ]
    strangers.each do |session|
      session.get "/games/#{id}/host"
      expect(session.response).to have_http_status(:not_found)
      expect(session.response.body).not_to include("signed-stream-name")
      expect(session.response.headers.to_h.values.join(" ")).not_to include("host_flags")
    end
  end

  it "gives the host page of an over game no host-flag stream, only the results stream" do
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
    host.get "/games/#{id}/host"

    expect(host.response).to have_http_status(:ok)
    expect(sources(host).map { |source| source["channel"] }).to eq([ "ResultsChannel" ])
  end

  it "is the same name for the same flags, so a page for another viewer's orders is no different" do
    host.get "/games/#{id}/host"
    before = flag_names(host)
    france.first.save_orders!(game.current_phase, {}, submit: true)
    host.get "/games/#{id}/host"

    expect(flag_names(host)).to eq(before)
  end
end

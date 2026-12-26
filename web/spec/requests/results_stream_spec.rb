require "rails_helper"
require_relative "../support/results_fixtures"

# Which pages carry the signed results name, and that nothing else does.
RSpec.describe "The results stream on pages", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let!(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:france) { game.take_seat!("france") }

  def page(session) = Nokogiri::HTML5(session.response.body)

  def names(session) = page(session).css("turbo-cable-stream-source").map { |source| Turbo.signed_stream_verifier.verified(source["signed-stream-name"]) }.sort

  def meta(session, name) = page(session).at_css("meta[name='#{name}']")&.[]("content")

  it "gives the seat page and the host page the status and results names (the host page also the host-flag name), and the morphed refresh" do
    { "/games/#{id}" => [ "results:#{id}:1", "seat_status:#{id}" ], "/games/#{id}/host" => [ "host_flags:#{id}:0", "results:#{id}:1", "seat_status:#{id}" ] }.each do |path, expected|
      host.get path
      expect(names(host)).to eq(expected), path
      expect(meta(host, "turbo-refresh-method")).to eq("morph"), path
      expect(meta(host, "turbo-refresh-scroll")).to eq("preserve"), path
    end
  end

  it "gives the seat's own order screen and picker the results name only" do
    [ "/games/#{id}/phases/1/orders", "/games/#{id}/phases/1/orders/lon" ].each do |path|
      host.get path
      expect(names(host)).to eq([ "results:#{id}:1" ]), path
      expect(meta(host, "turbo-refresh-method")).to eq("morph"), path
    end
  end

  it "names the channel that carries each source: the status channel and the results channel, on the pages that have them, and the host-flag channel on the host page only" do
    { "/games/#{id}" => {}, "/games/#{id}/host" => { "HostFlagsChannel" => "host_flags:#{id}:0" } }.each do |path, extra|
      host.get path
      expect(page(host).css("turbo-cable-stream-source").to_h { |source| [ source["channel"], Turbo.signed_stream_verifier.verified(source["signed-stream-name"]) ] })
        .to eq({ "SeatStatusChannel" => "seat_status:#{id}", "ResultsChannel" => "results:#{id}:1" }.merge(extra)), path
    end
    [ "/games/#{id}/phases/1/orders", "/games/#{id}/phases/1/orders/lon" ].each do |path|
      host.get path
      expect(page(host).css("turbo-cable-stream-source").map { |source| source["channel"] }).to eq([ "ResultsChannel" ]), path
    end
  end

  it "gives no page of another game this game's name, and no stranger any name" do
    other = create_game(power: "france")
    other.session.get "/games/#{other.game.public_id}"
    expect(names(other.session)).to eq([ "results:#{other.game.public_id}:1", "seat_status:#{other.game.public_id}" ])

    stranger = open_session
    [ "/games/#{id}", "/games/#{id}/host", "/games/#{id}/phases/1/orders", "/games/#{id}/phases/1/orders/lon" ].each do |path|
      stranger.get path
      expect(stranger.response.body).not_to include("turbo-cable-stream-source"), path
      expect(stranger.response.body).not_to include("signed-stream-name"), path
    end
  end

  describe "a game that is over" do
    let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }
    let(:over_pages) do
      [ "/games/#{id}", "/games/#{id}/host", "/games/#{id}/history", "/games/#{id}/phases/2/results", "/games/#{id}/host/phases/2/results" ]
    end

    def win! = reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })

    # The reveal time of the phase that ended the game, in whole seconds.
    def ended_name = "results:#{id}:over:#{game.phases.last.revealed_at.to_i}"

    before do
      revealed_phase_with(game, outcomes: []) # phase 1 is revealed and phase 2 open
      win! # phase 2 ends the game
    end

    it "gives the pages that say the game is over the results name for that ending, and no other stream" do
      over_pages.each do |path|
        host.get path
        expect(names(host)).to eq([ ended_name ]), path
        expect(page(host).at_css("turbo-cable-stream-source")["channel"]).to eq("ResultsChannel"), path
        expect(meta(host, "turbo-refresh-method")).to eq("morph"), path
        expect(meta(host, "turbo-refresh-scroll")).to eq("preserve"), path
      end
    end

    # The name tells a seat or the host nothing the history page does not already print (docs/behavior/live-updates.md, "The reveal refresh").
    it "carries the very second the history page writes for that phase" do
      host.get "/games/#{id}/history"
      written = page(host).at_css("[data-timeline] > li .list__row time")["datetime"]

      expect(names(host)).to eq([ "results:#{id}:over:#{Time.iso8601(written).to_i}" ])
    end

    it "gives the same pages the name of an ending by a draw" do
      game.reopen_latest!(2)
      travel 1.minute
      reveal_position!(game, units: [], orders: [])
      game.declare_draw!(2)
      expect(game).to be_over

      [ "/games/#{id}", "/games/#{id}/host", "/games/#{id}/history", "/games/#{id}/phases/2/results", "/games/#{id}/host/phases/2/results" ].each do |path|
        host.get path
        expect(names(host)).to eq([ ended_name ]), path
      end
    end

    it "names a new ending after the game is reopened and ended again, and gives no stream to the records a reopening leaves alone" do
      first_ending = ended_name
      travel 1.minute
      game.reopen_latest!(2)
      win!

      expect(ended_name).not_to eq(first_ending)
      host.get "/games/#{id}"
      expect(names(host)).to eq([ ended_name ])
      [ "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results", "/games/#{id}/phases/2/replaced/1", "/" ].each do |path|
        host.get path
        expect(host.response).to have_http_status(:ok), path
        expect(names(host)).to be_empty, path
      end
    end

    it "gives a stranger no stream on any of them" do
      stranger = open_session
      over_pages.each do |path|
        stranger.get path
        expect(stranger.response).to have_http_status(:not_found), path
        expect(stranger.response.body).not_to include("signed-stream-name"), path
      end
    end
  end

  # A page is drawn from several reads and a write can land between them. What it draws and what it names come from one read of the
  # phase, so the channel never takes a page drawn one way for a current page of the other (docs/behavior/live-updates.md, "The reveal refresh").
  describe "a write that lands between a page's reads" do
    let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }

    def win! = reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })

    # Makes the write just before the request reads the phase it draws, which is after anything it asked about the game first.
    def land_before_the_phase_is_read(&write)
      landed = false
      allow_any_instance_of(Game).to receive(:current_phase).and_wrap_original do |read|
        unless landed
          landed = true
          write.call
        end
        read.call
      end
    end

    def expect_one_story(path)
      host.get path
      expect(host.response).to have_http_status(:ok)
      drawn_over = page(host).at_css("[data-game-over]").present?
      named_over = names(host).any? { |name| name.start_with?("results:#{id}:over:") }
      expect(named_over).to eq(drawn_over), "#{path}: drawn over is #{drawn_over}, named over is #{named_over}"
    end

    %w[/games/%s /games/%s/host /games/%s/history].each do |template|
      it "tells one story on #{template % ':id'} when the game ends" do
        land_before_the_phase_is_read { win! }
        expect_one_story(template % id)
      end

      it "tells one story on #{template % ':id'} when the ending is taken back" do
        win!
        land_before_the_phase_is_read { game.reopen_latest!(1) }
        expect_one_story(template % id)
      end
    end
  end

  it "gives no stream to a stepped-in screen, a confirmation page or a results page" do
    stepped = sign_in_session(created.account).first
    stepped.post "/games/#{id}/host/seats/france/phases/1/step-in"
    stepped.get "/games/#{id}/host/seats/france/phases/1/orders"
    expect(stepped.response).to have_http_status(:ok)
    expect(names(stepped)).to be_empty

    stepped.get "/games/#{id}/host/seats/england/phases/1/step-in"
    host.get "/games/#{id}/host/phases/1/reveal"
    [ stepped, host ].each { |session| expect(names(session)).to be_empty }

    revealed_phase_with(game, outcomes: [])
    [ "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results" ].each do |path|
      host.get path
      expect(names(host)).to be_empty, path
    end
  end
end

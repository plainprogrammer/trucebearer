require "rails_helper"
require_relative "../support/results_fixtures"

# The status list on the seat page and the host's controls, correct on a plain page load.
RSpec.describe "The status list on the pages", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let!(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") }
  let(:phase) { game.current_phase }

  def page_of(session, path)
    session.get path
    Nokogiri::HTML5(session.response.body)
  end

  def state_of(page, power) = page.at_css("#seat-status [data-power='#{power}'] .seat-status__state").text

  it "shows the seven rows on the seat page under an h2" do
    page = page_of(created.session, "/games/#{id}")

    expect(page.css("#seat-status > li").map { |row| row["data-power"] }).to eq(%w[austria england france germany italy russia turkey])
    expect(page.css("h2").map(&:text)).to include("Who has submitted")
    expect(page.css("main p").map { |node| node.text.squish }).not_to include("Submitted", "Not submitted") # the old single line is gone
  end

  it "shows the seven rows on the host page, in the host section above the Reveal button, under an h3" do
    page = page_of(created.session, "/games/#{id}/host")
    section = page.at_css(".host-section")
    heading = section.css("h3").find { |node| node.text == "Who has submitted" }
    reveal = section.css("a.button").find { |link| link.text == "Reveal orders" }

    expect(heading).not_to be_nil
    expect(section.css("#seat-status > li").size).to eq(7)
    expect(heading <=> reveal).to eq(-1) # document order: the heading, and the list after it, come before the button
    expect(section.at_css("#seat-status") <=> reveal).to eq(-1)
    expect(section.css("ul.list").map { |list| list["id"] }).not_to include("seat-status") # the status list shares .list's rules, not its class
    expect(section.at_css("#seat-status")["class"]).to eq("seat-status")
  end

  it "is correct on a plain page load, with no live connection" do
    england.first.save_orders!(phase, {}, submit: true)

    [ "/games/#{id}", "/games/#{id}/host" ].each do |path|
      page = page_of(created.session, path)
      expect(state_of(page, "england")).to eq("Submitted")
      expect(state_of(page, "france")).to eq("Absent") # nobody holds France
    end
  end

  it "is the same element on both pages, and its inside is what a stream message sends" do
    england.first.save_orders!(phase, {}, submit: true)
    seat_list = page_of(created.session, "/games/#{id}").at_css("#seat-status").to_html
    host_list = page_of(created.session, "/games/#{id}/host").at_css("#seat-status").to_html
    squeeze = ->(html) { html.gsub(/\s+/, " ").strip }

    expect(seat_list).to eq(host_list)
    payload = JSON.parse(ActionCable.server.pubsub.broadcasts("seat_status:#{id}").last)
    template = Nokogiri::HTML5.fragment(payload).at_css("template").inner_html
    expect(squeeze.call(template)).to eq(squeeze.call(Nokogiri::HTML5.fragment(seat_list).at_css("ul").inner_html))
  end

  it "has one status source whose signed name verifies to this game's status stream, and never another game's (and one results source as well)" do
    names = [ "/games/#{id}", "/games/#{id}/host" ].map do |path|
      sources = page_of(created.session, path).css("turbo-cable-stream-source")
      verified = sources.map { |source| Turbo.signed_stream_verifier.verified(source["signed-stream-name"]) }
      expect(sources.size).to eq(path.end_with?("/host") ? 3 : 2) # the host page also has the host-flag source
      expect(verified.grep(/\Aseat_status:/).size).to eq(1)
      expect(sources.find { |source| Turbo.signed_stream_verifier.verified(source["signed-stream-name"]).start_with?("seat_status:") }["channel"]).to eq("SeatStatusChannel")
      verified.grep(/\Aseat_status:/).first
    end
    other = create_game(power: "france")
    other_names = page_of(other.session, "/games/#{other.game.public_id}").css("turbo-cable-stream-source")
                    .map { |source| Turbo.signed_stream_verifier.verified(source["signed-stream-name"]) }

    expect(names).to eq([ "seat_status:#{id}" ] * 2)
    expect(other_names).to include("seat_status:#{other.game.public_id}")
    expect(other_names).not_to include("seat_status:#{id}")
  end

  it "gives no stream element to a stranger, a junk cookie, another game's cookie or a seat cookie on the host page" do
    [ "", "/host" ].each do |suffix|
      stranger_responses(created, suffix: suffix).each_value do |(existing, _missing)|
        expect(existing[1]).not_to include("turbo-cable-stream-source")
        expect(existing[1]).not_to include("signed-stream-name")
      end
    end
  end

  it "answers a submit the same when the cable call fails, and still stores it" do
    path = "/games/#{id}/phases/1/orders"
    created.session.put path, params: { submit: "1" }
    expected = [ created.session.response.status, created.session.response.location, created.session.flash.to_h ]

    allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise(IOError, "down")
    phone = open_session
    phone.get "/games/#{id}/seat-link", params: { token: england.last }
    phone.put path, params: { submit: "1" }

    expect([ phone.response.status, phone.response.location, phone.flash.to_h ]).to eq(expected)
    expect(england.first.submitted?(phase)).to be(true)
  end

  it "does not let Turbo keep a snapshot of either page" do
    [ "/games/#{id}", "/games/#{id}/host" ].each do |path|
      metas = page_of(created.session, path).css("meta[name='turbo-cache-control']")

      expect(metas.map { |meta| meta["content"] }).to eq([ "no-cache" ])
    end
  end

  # A reopening takes back that the game is over, so a snapshot taken meanwhile must not come back (docs/behavior/live-updates.md, "Live status").
  it "does not let Turbo keep a snapshot of either page of an over game" do
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
    expect(game.reload.over?).to be(true)

    [ "/games/#{id}", "/games/#{id}/host" ].each do |path|
      page = page_of(created.session, path)

      expect(created.session.response).to have_http_status(:ok), path
      expect(page.css("[data-game-over]")).not_to be_empty, path
      expect(page.css("meta[name='turbo-cache-control']").map { |meta| meta["content"] }).to eq([ "no-cache" ]), path
      expect(page.css("#seat-status, turbo-cable-stream-source[channel='SeatStatusChannel']")).to be_empty, path
    end
  end
end

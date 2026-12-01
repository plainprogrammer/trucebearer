require "rails_helper"
require_relative "../support/results_fixtures"

# Spec 047 Story 7 and AC-1.7: reopening the phase that ended the game, and reopening retreat and adjustment phases with the real engine.
RSpec.describe "Reopening a phase that ended the game", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:england_and_token) { game.take_seat!("england") }
  let(:england_phone) { open_session.tap { |phone| phone.get "/games/#{id}/seat-link", params: { token: england_and_token.last } } }
  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }
  let(:reopen_path) { "/games/#{id}/host/phases/1/reopen" }

  def win! = reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |c| [ c, :germany ] })

  def page(session = host) = Nokogiri::HTML5(session.response.body)

  def banners(session = host) = page(session).css(".banner").map { |banner| banner.text.squish }

  before { win! }

  it "offers on the host page of an over game the reopen entry as its only control that writes game state (AC-7.1)" do
    host.get "/games/#{id}/host"

    expect(page.text).to include("Game over: Germany won with 18 supply centers")
    hrefs = page.css("a").map { |a| a["href"].to_s }
    expect(hrefs.grep(%r{/reopen\z})).to eq([ reopen_path ])
    expect(hrefs.grep(%r{/reveal|/position|/step-in|/reissue})).to be_empty
    expect(page.css("a").map(&:text)).to include("Reopen Spring 1901 · Retreat").or include("Reopen Fall 1901 · Retreat")
  end

  it "says on the confirmation that the phase ended the game, with no count sentence (AC-7.2)" do
    host.get reopen_path

    expect(host.response).to have_http_status(:ok)
    expect(page.text).to include("This phase ended the game. Reopening it takes back the winner")
    expect(page.text).not_to match(/It holds|will be removed|Nothing has been saved/)
  end

  it "reopens it, removes nothing and ends the game's over state; every page then shows the reopened phase (AC-7.2, AC-7.3)" do
    england_phone # England's seat is claimed before the reopening
    host.post reopen_path
    expect(host.response).to have_http_status(:see_other)
    host.follow_redirect!

    expect(game).not_to be_over
    expect(game.open_phase.number).to eq(1)
    expect(Reopening.sole.discarded["phase"]).to be_nil
    expect(banners).to include("Fall 1901 · Retreat is open again.")
    expect(page.text).not_to include("Game over")
    [ "/games/#{id}", "/games/#{id}/host" ].each do |path|
      host.get path
      expect(page.text).not_to include("Game over"), path
      expect(page.at_css(".phase-header__title").text).to eq("Fall 1901 · Retreat"), path
    end
    england_phone.get "/games/#{id}"
    expect(banners(england_phone).grep(/The host reopened Fall 1901 · Retreat/).size).to eq(1)
    expect(page(england_phone).text).not_to include("Game over")
    host.get "/games/#{id}/host/phases/1/reveal"
    expect(host.response).to have_http_status(:ok) # the reveal works again
  end

  it "ends the game again when the corrected results still name a winner, marked as changed, and goes on when they do not (AC-7.4)" do
    host.post reopen_path
    game.phases.find_by(number: 1).reveal!
    expect(game.reload).to be_over
    host.get "/games/#{id}/host"
    expect(page.text).to include("Game over: Germany won with 18 supply centers")
    expect(page.css(".changed-marker").map { |marker| marker.text.squish }).to include(a_string_matching(/Nothing changed|result changed|results changed/))

    host.post reopen_path
    game.phases.find_by(number: 1).update_columns(position: rules_position(units: [], season: "fall", phase: "retreat", ownership: centers.first(17).to_h { |c| [ c, :germany ] }))
    game.phases.find_by(number: 1).reveal!

    expect(game.reload).not_to be_over
    expect(game.open_phase.number).to eq(2)
  end

  it "leaves every other route as spec 046 AC-7.5 has it, and answers the reopen routes without a loop (AC-7.5)" do
    [ "/games/#{id}/host/phases/1/reveal", "/games/#{id}/host/phases/1/position" ].each do |path|
      host.get path
      expect(host.response).to have_http_status(:see_other), path
      expect(URI(host.response.location).path).to eq("/games/#{id}/host"), path
    end
    host.get reopen_path
    expect(host.response).to have_http_status(:ok)
  end

  it "shows a phone that was on the over page the new page at its next load, with no loop (AC-7.6)" do
    host.post reopen_path
    england_phone.get "/games/#{id}"

    expect(england_phone.response).to have_http_status(:ok)
    expect(page(england_phone).css("[data-game-over]")).to be_empty
  end

  it "lists the game on the home page with the reopened phase's header (AC-7.3)" do
    host.post reopen_path
    host.get "/"

    expect(page.text).to include("Fall 1901 · Retreat")
  end
end

# AC-1.7: the real engine, for a retreat and an adjustment phase.
RSpec.describe "Reopening a retreat and an adjustment phase", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:host) { created.session }
  let(:germany) { game.seats.find_by(power: "germany") }

  # Reveals the phase with `first`, takes the reveal back, saves `second` over it and reveals again. Returns both results' outcomes.
  def corrected_results(position:, first:, second:)
    phase = game.open_phase
    phase.update_columns(position: position)
    phase.reload
    germany.save_orders!(phase, texts(first), submit: true)
    phase.reveal!
    original = phase.reload.adjudication.to_h["outcomes"]
    host.post "/games/#{game.public_id}/host/phases/#{phase.number}/reopen"
    germany.save_orders!(phase.reload, texts(second), submit: true)
    phase.reload.reveal!
    [ original, phase.reload.adjudication.to_h["outcomes"] ]
  end

  def texts(entries) = entries.transform_values { |order| order && JSON.generate(order.to_h) }

  def order(type, power, at, **rest) = RulesEngine.load_order({ "format" => 1, "type" => type.to_s, "power" => power.to_s, "at" => at.to_s }.merge(rest.transform_keys(&:to_s)))

  def province(name) = { "province" => name, "coast" => nil }

  it "corrects a retreat: the unit goes to the other province and the phase after is the one the gem names" do
    position = RulesEngine.load_position(
      "format" => 1, "map" => "classic", "season" => "spring", "year" => 1901, "phase" => "retreat",
      "units" => [ { "power" => "austria", "type" => "army", "location" => province("vie") },
                   { "power" => "germany", "type" => "army", "location" => province("mun") } ],
      "ownership" => {}, "standoffs" => [],
      "dislodged_units" => [ { "unit" => { "power" => "germany", "type" => "army", "location" => province("bur") }, "attacker_from" => "par", "by_convoy" => false } ]
    )
    original, corrected = corrected_results(position: position, first: { "bur" => order(:retreat, :germany, :bur, destination: province("gas")) },
                                            second: { "bur" => order(:retreat, :germany, :bur, destination: province("pic")) })

    expect(original.first.dig("order", "destination", "province")).to eq("gas")
    expect(corrected.first.dig("order", "destination", "province")).to eq("pic")
    expect(game.reload.open_phase.title).to eq("Fall 1901 · Movement")
  end

  it "corrects an adjustment phase: the build moves to another home center and the game goes on to the next spring" do
    position = RulesEngine.load_position(
      "format" => 1, "map" => "classic", "season" => "fall", "year" => 1901, "phase" => "adjustment",
      "units" => [ { "power" => "germany", "type" => "army", "location" => province("pru") } ],
      "ownership" => { "kie" => "germany", "mun" => "germany", "ber" => "germany" }, "standoffs" => [], "dislodged_units" => []
    )
    original, corrected = corrected_results(position: position, first: { "kie" => order(:build, :germany, :kie, unit_type: "army", coast: nil) },
                                            second: { "kie" => nil, "mun" => order(:build, :germany, :mun, unit_type: "army", coast: nil) })

    expect(original.map { |outcome| outcome.dig("order", "at") }).to include("kie")
    expect(corrected.map { |outcome| outcome.dig("order", "at") }).to include("mun").and satisfy { |ats| !ats.include?("kie") }
    expect(game.reload.open_phase.title).to eq("Spring 1902 · Movement")
  end
end

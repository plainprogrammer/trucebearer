require "rails_helper"
require_relative "../support/rules_helpers"

# The reveal screen says which waited-for powers are absent or not submitted, that a power that sends nothing is in
# civil disorder, and then the line for the phase type. France is held and has not submitted; Turkey is held by nobody.
RSpec.describe "The reveal screen when a power is absent", type: :request do
  include RulesHelpers
  include OrderLabelHelper

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let(:phase) { game.current_phase }
  let(:number) { 1 }
  let(:sentence) { "A power that sends nothing is in civil disorder: the rules' defaults apply to it." }

  before { created }

  def page = Nokogiri::HTML5(host.response.body)

  def reveal_page
    host.get "/games/#{id}/host/phases/#{number}/reveal"
    page
  end

  def rows(reveal) = reveal.css(".list__row").to_h { |row| [ row.at_css(".power-badge").text.strip.downcase, row.text.squish ] }

  def retreat_position
    rules_position(units: [ [ :germany, :army, :bur ], [ :germany, :army, :bul ], [ :germany, :army, :lvp ] ], phase: "retreat",
                   dislodged: [ [ :france, :army, :par, :bur ], [ :turkey, :army, :con, :bul ] ])
  end

  def adjustment_position
    rules_position(units: [], ownership: { par: :france, mar: :france, bre: :france, con: :turkey, smy: :turkey, ank: :turkey },
                   phase: "adjustment", season: "fall")
  end

  # In the first turn a power nobody holds has not joined yet; in any later one it is absent. The retreat and adjustment positions
  # are put on the second phase, where a game can have them.
  [
    [ "the first turn", :movement, 1, "Not joined", -> { RulesEngine.starting_position } ],
    [ "a later movement phase", :movement, 2, "Absent", -> { RulesEngine.starting_position } ],
    [ "a retreat phase", :retreat, 2, "Absent", -> { retreat_position } ],
    [ "an adjustment phase", :adjustment, 2, "Absent", -> { adjustment_position } ]
  ].each do |title, kind, turn, word, position|
    context "in #{title}" do
      let(:number) { turn }

      before do
        game.open_phase.reveal! if turn > 1
        game.open_phase.update!(position: instance_exec(&position))
        game.take_seat!("france")
      end

      it "lists the unheld power as #{word} and the held one as Not submitted, then the sentence and the line for the phase type" do
        reveal = reveal_page

        expect(host.response).to have_http_status(:ok)
        rows = rows(reveal)
        expect(rows.fetch("turkey")).to eq("Turkey #{word}: nobody holds it")
        expect(rows.fetch("france")).to eq("France Not submitted")
        text = reveal.text.squish
        closing = unordered_closing(kind)
        expect(text).to include(sentence)
        expect(text).to include(closing)
        expect(text.index(sentence)).to be < text.index(closing)
        expect(reveal.css(".confirm p").map { |p| p.text.squish }.last(2)).to eq([ sentence, closing ])
      end

      it "adds the stepped-in suffix to an unheld row only when a step-in into it is recorded for this phase" do
        expect(rows(reveal_page).fetch("turkey")).not_to include("the host stepped in")

        host.post "/games/#{id}/host/seats/turkey/phases/#{number}/step-in", params: { unheld: "1" }
        reveal = reveal_page

        rows = rows(reveal)
        expect(rows.fetch("turkey")).to eq("Turkey #{word}: nobody holds it (the host stepped in)")
        expect(rows.fetch("france")).to eq("France Not submitted")
      end
    end
  end

  it "does not add the stepped-in suffix to a held row, even after a step-in" do
    game.take_seat!("france")
    host.post "/games/#{id}/host/seats/france/phases/1/step-in"
    expect(host.response).to have_http_status(:see_other)

    expect(rows(reveal_page).fetch("france")).to eq("France Not submitted")
  end

  it "says the two earlier sentences and adds no new one when every power has submitted" do
    RulesEngine.powers.each do |power|
      seat = game.seats.find_by(power: power.id.to_s) || game.take_seat!(power.id.to_s).first
      Submission.create!(phase: phase, seat: seat)
    end
    reveal = reveal_page

    expect(reveal.text).to include("Every power has submitted.")
    expect(reveal.text).not_to include("civil disorder")
    expect(reveal.css(".list__row")).to be_empty
  end

  it "says the same and adds no new sentence when no power has anything to order" do
    phase.update!(position: rules_position(units: [ [ :germany, :army, :yor ] ], phase: "retreat", dislodged: []))
    reveal = reveal_page

    expect(reveal.text).to include("No power has anything to order in this phase.")
    expect(reveal.text).not_to include("civil disorder")
  end

  it "gives a stranger and another game's host the same answer as before" do
    other = create_game(power: "france")
    [ seat_only_session(created), open_session, other.session ].each do |session|
      session.get "/games/#{id}/host/phases/1/reveal"

      expect(session.response).to have_http_status(:not_found)
      expect(session.response.body).to include("We can't find that page.")
      expect(session.response.body).not_to include("civil disorder")
    end
  end

  it "gives an over game its usual answer" do
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    phase.update!(position: rules_position(units: [], phase: "retreat", season: "fall", ownership: centers.to_h { |c| [ c, :england ] }))
    phase.update_columns(adjudication: RulesEngine.adjudicate(phase.position, []), revealed_at: Time.current)
    game.reload
    host.get "/games/#{id}/host/phases/1/reveal"

    expect(host.response.body).not_to include("civil disorder")
  end
end

require "rails_helper"
require_relative "../support/rules_helpers"

# Whether an army's first screen offers "by convoy" is decided from the position and the army's power alone, so nothing another
# power does with its orders changes the page (docs/behavior/secrecy.md, "Order secrecy").
RSpec.describe "The 'by convoy' row and another power's orders", type: :request do
  include RulesHelpers

  let(:created) { create_game(power: "germany") } # a host cannot step into the seat they play
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:phase) { game.current_phase }
  let!(:england) { game.take_seat!("england") }
  let!(:france) { game.take_seat!("france").first }
  let(:player) { open_session.tap { |session| session.get "/games/#{id}/seat-link?token=#{england.last}" } }
  let(:host) { created.session.tap { |session| session.post "/games/#{id}/host/seats/england/phases/1/step-in" } }

  before do
    phase.update_columns(position: rules_position(units: [ [ :england, :army, :lon ], [ :france, :fleet, :nth ], [ :france, :army, :par ] ]))
  end

  # The page with its form tokens set aside, as the secrecy sweep compares bodies.
  def body_of(session, path)
    session.get path
    expect(session.response).to have_http_status(:ok), path
    session.response.body.gsub(/(name="(?:csrf-token|authenticity_token)" (?:content|value)=")[^"]*/, '\1TOKEN')
  end

  def pages
    [ body_of(player, "/games/#{id}/phases/1/orders/lon"), body_of(host, "/games/#{id}/host/seats/england/phases/1/orders/lon") ]
  end

  it "draws the same first screen whatever another power orders, for the seat and for a stepped-in host" do
    baseline = pages
    expect(baseline).to all(include("by convoy", "another power&#39;s fleet"))

    orders = {
      "a move" => { "nth" => json_of(rules_order(:move, :france, :nth, destination: { "province" => "eng", "coast" => nil })) },
      "a convoy of England's army" => { "nth" => json_of(rules_order(:convoy, :france, :nth, from: "lon", to: "nwy")) },
      "the convoy the row is for" => { "nth" => json_of(rules_order(:convoy, :france, :nth, from: "lon", to: "yor")) },
      "no order" => { "nth" => "" }
    }
    orders.each do |name, entries|
      france.save_orders!(phase, entries)
      expect(pages).to eq(baseline), "the page changed when France saved #{name}"
    end

    france.save_orders!(phase, {}, submit: true)
    expect(france.submitted?(phase)).to be(true)
    expect(pages).to eq(baseline), "the page changed when France submitted"
  end
end

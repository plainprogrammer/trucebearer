require "rails_helper"
require_relative "../support/rules_helpers"

# The order screen, over HTTP. England starts with a fleet in EDI, a fleet in LON and an army in LVP.
RSpec.describe "The order screen", type: :request do
  include RulesHelpers

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:england) { game.seats.find_by(power: "england") }
  let(:phase) { game.current_phase }
  let(:phone) { created.session }
  let(:path) { "/games/#{id}/phases/1/orders" }

  def page = Nokogiri::HTML5(phone.response.body)

  # The unit icon's tag holds the power's initial as text, so rows are read from their body.
  def rows = page.css(".unit-row__body").map { |row| row.text.squish }

  it "lists England's three units with 'holds', and the submit bar says '0 of 3 ordered'" do
    phone.get path

    expect(phone.response).to have_http_status(:ok)
    expect(rows).to eq([ "Fleet in Edinburgh (EDI) holds", "Fleet in London (LON) holds", "Army in Liverpool (LVP) holds" ])
    expect(page.at_css(".app-actions .submit-bar").text.squish).to include("0 of 3 ordered")
    expect(page.at_css(".save-status__rest").text).to eq("Saved, not submitted yet")
  end

  it "reads a stored order in words, counts a hold, and links each row to its step 1" do
    england.save_orders!(phase, { "lon" => json_of(move(:england, :lon, :nth)), "lvp" => json_of(rules_order(:hold, :england, :lvp)) })
    phone.get path

    expect(rows).to eq([ "Fleet in Edinburgh (EDI) holds", "Fleet in London (LON) Move to North Sea (NTH)", "Army in Liverpool (LVP) Hold" ])
    expect(page.at_css(".app-actions .submit-bar").text.squish).to include("2 of 3 ordered")
    expect(page.css("a.unit-row").map { |a| a["href"] }).to eq(%w[edi lon lvp].map { |p| "#{path}/#{p}" })
    expect(page.css("select, option")).to be_empty # The plain form is gone
    expect(page.text).not_to include("units ordered")
  end

  # The bar's one line about the seat's state; the shortfall, when there is one, is muted beside it.
  def state_line = page.css(".submit-bar p:not(.text-muted)").map { |line| line.at_css(".save-status__rest")&.text || line.text }

  it "shows one state line in each of the four states, and the Submit button only while not submitted" do
    phone.get path
    expect(state_line).to eq([ "Saved, not submitted yet" ])

    phone.put path, params: { orders: { "lon" => json_of(move(:england, :lon, :nth)) }, submit: "1" }
    phone.get path
    expect(state_line).to eq([ "Submitted · 1 of 3 ordered. If you change an order, submit again." ])
    expect(page.at_css(".submit-bar button")).to be_nil
    expect(page.at_css(".submit-bar a").text).to eq("Back to your seat")

    phone.put path, params: { orders: { "lon" => json_of(move(:england, :lon, :bel)) } } # refused: nothing stored, still submitted
    expect(phone.response).to have_http_status(:unprocessable_content)
    expect(state_line).to eq([ "Not saved. Submitted · 1 of 3 ordered." ])

    phone.put path, params: { orders: { "edi" => json_of(rules_order(:hold, :england, :edi)) } } # a change un-submits
    phone.follow_redirect!
    expect(state_line).to eq([ "Saved, not submitted yet" ])
    expect(page.at_css(".submit-bar button").text.squish).to eq("Submit orders 2 of 3 ordered")
    expect(page.css(".banner")).to be_empty # no "Orders saved." banner
  end

  it "reads Not saved on the answer to a refused save, and stays on the screen" do
    phone.put path, params: { orders: { "lon" => json_of(move(:england, :lon, :bel)) } }

    expect(phone.response).to have_http_status(:unprocessable_content)
    expect(state_line).to eq([ "Not saved, not submitted" ])
    expect(page.css(".banner--danger").size).to eq(1)
    expect(page.css(".unit-row").size).to eq(3)
  end

  it "draws a refused Submit on the order screen, with the refusal" do
    phone.put path, params: { orders: { "lon" => json_of(move(:england, :lon, :bel)) }, submit: "1" }

    expect(phone.response).to have_http_status(:unprocessable_content)
    expect(page.css(".banner--danger").size).to eq(1)
    expect(state_line).to eq([ "Not saved, not submitted" ])
  end

  it "keeps a stepped-in Submit on that seat's order screen with the banner, since the host has no seat page for it" do
    game.take_seat!("france")
    stepped = "/games/#{id}/host/seats/france/phases/1/orders"
    phone.post "/games/#{id}/host/seats/france/phases/1/step-in"

    phone.put stepped, params: { submit: "1" }

    expect(phone.response).to have_http_status(:see_other)
    expect(phone.response.location).to eq("http://www.example.com#{stepped}")
    phone.follow_redirect!
    expect(page.css(".banner--info").map(&:text)).to eq([ "Submitted." ])
    expect(state_line).to eq([ "Submitted · 0 of 3 ordered. If you change an order, submit again." ])
  end

  it "reads plainly for a fleet's move and an army's walkable move, and marks a convoy-only one" do
    game.current_phase.update_columns(position: rules_position(units: [ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ]))
    england.save_orders!(phase.reload, { "lon" => json_of(move(:england, :lon, :nwy)), "nth" => json_of(move(:england, :nth, :nwy)) })
    phone.get path

    expect(rows).to eq([ "Army in London (LON) Move to Norway (NWY), needs a convoy", "Fleet in North Sea (NTH) Move to Norway (NWY)" ])
  end

  describe "an army's move that needs a convoy" do
    let(:sea_move) { json_of(move(:england, :lon, :nwy)) }
    let(:convoy) { ->(power) { json_of(rules_order(:convoy, power, :nth, from: "lon", to: "nwy")) } }

    def army_row
      phone.get path
      rows.first
    end

    def put_fleet(power) = game.current_phase.update_columns(position: rules_position(units: [ [ :england, :army, :lon ], [ power, :fleet, :nth ] ]))

    it "reads convoy ordered once the seat's own fleet is ordered, and needs a convoy when that order is replaced or cleared" do
      put_fleet(:england)
      england.save_orders!(phase.reload, { "lon" => sea_move })
      expect(army_row).to eq("Army in London (LON) Move to Norway (NWY), needs a convoy")

      england.save_orders!(phase, { "nth" => convoy.call(:england) })
      expect(army_row).to eq("Army in London (LON) Move to Norway (NWY), convoy ordered")

      england.save_orders!(phase, { "nth" => json_of(rules_order(:hold, :england, :nth)) })
      expect(army_row).to eq("Army in London (LON) Move to Norway (NWY), needs a convoy")

      england.save_orders!(phase, { "nth" => convoy.call(:england) })
      england.save_orders!(phase, { "nth" => "" })
      expect(army_row).to eq("Army in London (LON) Move to Norway (NWY), needs a convoy")
    end

    it "is not changed at all by another power's convoy before the reveal" do
      put_fleet(:france)
      england.save_orders!(phase.reload, { "lon" => sea_move })
      phone.get path
      before = comparable(phone.response, id)

      game.take_seat!("france").first.save_orders!(phase, { "nth" => convoy.call(:france) }, submit: true)
      phone.get path

      expect(comparable(phone.response, id)).to eq(before)
      expect(rows).to eq([ "Army in London (LON) Move to Norway (NWY), needs a convoy" ])
    end
  end

  it "answers a stranger, the host account without a seat cookie, and another game's seat with the stranger response" do
    host_only = sign_in_session(created.account).first
    sessions = { "no cookie" => open_session, "the host account without a seat cookie" => host_only, "another game's seat" => create_game.session }
    sessions.each do |name, session|
      session.get path
      expect(session.response).to have_http_status(:not_found), name
    end
  end

  it "walks one order from the list with only the page's own links and forms, no script needed" do
    phone.get path
    phone.get page.at_css("a.unit-row[href$='/lon']")["href"]
    phone.get page.css(".picker a.list__row").find { |a| a.text.squish == "Move" }["href"]
    form = page.css(".picker form").find { |f| f.text.include?("North Sea") }
    fields = form.css("input").to_h { |input| [ input["name"], input["value"] ] }
    phone.post form["action"], params: fields # the form's own fields, _method and token included, as a browser would send them
    expect(phone.response).to have_http_status(:see_other)
    phone.follow_redirect!
    expect(rows[1]).to eq("Fleet in London (LON) Move to North Sea (NTH)")
  end

  it "carries the phase header with the power badge and the no-store headers" do
    phone.get path
    expect(page.at_css(".phase-header .power-badge--england")).to be_present
    expect(phone.response.headers["Cache-Control"]).to include("no-store")
    expect(page.at_css("meta[name='turbo-cache-control'][content='no-cache']")).to be_present
  end
end

require "rails_helper"
require_relative "../support/rules_helpers"

# Over HTTP: the orders page and the endpoint behind it. England starts with a fleet in LON,
# a fleet in EDI and an army in LVP.
RSpec.describe "Saving orders", type: :request do
  include RulesHelpers

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:path) { "/games/#{id}/phases/1/orders" }
  let(:england) { game.seats.find_by(power: "england") }
  let(:phase) { game.current_phase }
  let(:phone) { created.session }

  def page = Nokogiri::HTML5(phone.response.body)

  def reveal_directly
    phase.update_columns(adjudication: RulesEngine.adjudicate(RulesEngine.starting_position, []), revealed_at: Time.current)
    game.phases.create!(number: 2, position: RulesEngine.starting_position)
  end

  # The equivalents of the plain form's examples, which the picker screens replaced:
  describe "the order screen" do
    def rows = page.css(".unit-row__body").map { |row| row.text.squish }

    it "has a row for each of the seat's units, none of another power's, and no select" do
      phone.get path

      expect(phone.response).to have_http_status(:ok)
      expect(page.css("a.unit-row").map { |a| a["href"] }).to eq(%w[edi lon lvp].map { |province| "#{path}/#{province}" })
      expect(rows).to eq([ "Fleet in Edinburgh (EDI) holds", "Fleet in London (LON) holds", "Army in Liverpool (LVP) holds" ])
      expect(page.css("select, option")).to be_empty
    end

    it "shows the stored order in words on its row, and 'holds' on a unit that has none" do
      england.save_orders!(phase, { "lon" => json_of(move(:england, :lon, :nth)) })

      phone.get path

      expect(rows).to eq([ "Fleet in Edinburgh (EDI) holds", "Fleet in London (LON) Move to North Sea (NTH)", "Army in Liverpool (LVP) holds" ])
    end

    it "shows the seat's own state and count in the submit bar, and the phase header with its badge" do
      england.save_orders!(phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)

      phone.get path

      expect(page.at_css(".phase-header__title").text).to eq("Spring 1901 · Movement")
      expect(page.at_css(".phase-header .power-badge--england")).to be_present
      expect(page.at_css(".save-status__rest").text).to eq("Submitted · 1 of 3 ordered. If you change an order, submit again.")
    end

    it "has one Submit button in the action area, in a form that PUTs to the endpoint with submit=1" do
      phone.get path

      form = page.at_css(".app-actions .submit-bar form")
      expect(form["action"]).to eq(path)
      expect(form.at_css("input[name=_method]")["value"]).to eq("put")
      expect(form.at_css("button[name=submit][value='1']").text.squish).to eq("Submit orders 0 of 3 ordered")
      expect(page.css(".app-actions button").size).to eq(1)
    end
  end

  describe "saving" do
    it "stores an order for each unit and goes back to the page, saved, with no banner" do
      orders = { "lon" => json_of(move(:england, :lon, :nth)), "edi" => json_of(rules_order(:hold, :england, :edi)),
                 "lvp" => json_of(move(:england, :lvp, :yor)) }

      phone.put path, params: { orders: orders }

      expect(phone.response).to have_http_status(:see_other)
      expect(phone.response.location).to eq("http://www.example.com#{path}")
      expect(SavedOrder.where(seat_id: england.id, phase_id: phase.id).count).to eq(3)
      phone.follow_redirect!
      expect(page.css(".banner")).to be_empty
      expect(page.at_css(".save-status__rest").text).to eq("Saved, not submitted yet")
      expect(page.at_css(".submit-bar").text.squish).to include("3 of 3 ordered")
    end

    it "submits when asked, and lands on the seat page, which says so without a banner" do
      phone.put path, params: { orders: { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: "1" }

      expect(phone.response).to have_http_status(:see_other)
      expect(phone.response.location).to eq("http://www.example.com/games/#{id}")
      phone.follow_redirect!
      expect(england.submitted?(phase)).to be(true)
      expect(page.css(".banner")).to be_empty
      expect(page.at_css("#turn h2").text).to eq("The table is waiting for you") # England hosts, and nobody else has joined
    end

    it "submits alone, with no orders at all" do
      phone.put path, params: { submit: "1" }

      expect(phone.response).to have_http_status(:see_other)
      expect(england.submitted?(phase)).to be(true)
      expect(SavedOrder.count).to eq(0)
    end

    it "does not lock after a submit: the next edit is accepted and puts the seat back to not submitted" do
      phone.put path, params: { submit: "1" }
      phone.put path, params: { orders: { "lon" => json_of(rules_order(:hold, :england, :lon)) } }

      expect(phone.response).to have_http_status(:see_other)
      expect(england.submitted?(phase)).to be(false)
    end

    it "puts nothing in the flash, after a Submit or a save" do
      order = json_of(move(:england, :lon, :nth))
      phone.put path, params: { orders: { "lon" => order }, submit: "1" }

      expect(phone.flash.to_h).to be_empty
      phone.follow_redirect!
      phone.put path, params: { orders: { "lon" => json_of(rules_order(:hold, :england, :lon)) } } # a plain save sets no flash
      expect(phone.flash.to_h).to be_empty
    end
  end

  describe "what is refused" do
    it "gives 422 and the sentence in an error banner, storing nothing, for an illegal order" do
      phone.put path, params: { orders: { "lon" => json_of(move(:england, :lon, :bel)), "lvp" => json_of(move(:england, :lvp, :yor)) } }

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: The fleet in LON can't reach there." ])
      expect(SavedOrder.count).to eq(0)
      expect(page.css(".unit-row").size).to eq(3)
      expect(page.at_css(".save-status__rest").text).to eq("Not saved, not submitted")
    end

    it "gives 422 for another power's unit and for another power's name" do
      phone.put path, params: { orders: { "par" => json_of(rules_order(:hold, :france, :par)) } }
      expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: You have no unit in PAR." ])

      phone.put path, params: { orders: { "lon" => json_of(rules_order(:hold, :france, :lon)) } }
      expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: That order isn't for your power." ])
      expect(SavedOrder.count).to eq(0)
    end

    it "gives 422 when orders is not a hash of text, or a value is not text" do
      [ { orders: "lon" }, { orders: [ "a" ] }, { orders: { "lon" => { "at" => "lon" } } } ].each do |params|
        phone.put path, params: params
        expect(phone.response).to have_http_status(:unprocessable_content), params.inspect
        expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: That order couldn't be read." ])
      end
      expect(SavedOrder.count).to eq(0)
    end

    it "keeps what was stored when a later save is refused" do
      england.save_orders!(phase, { "lon" => json_of(move(:england, :lon, :nth)) })

      phone.put path, params: { orders: { "lon" => json_of(move(:england, :lon, :bel)) } }

      expect(england.orders_for(phase)["lon"]).to eq(move(:england, :lon, :nth))
    end
  end

  # The endpoint carries a retreat. England's army in LON was dislodged by an attack from YOR; WAL is its one way out.
  describe "in a retreat phase" do
    let(:dislodged) { [ [ :england, :army, :lon, :yor ], [ :austria, :army, :vie, :boh ] ] }
    let(:retreat_to_wal) { rules_order(:retreat, :england, :lon, destination: { "province" => "wal", "coast" => nil }) }

    before do
      phase.update_columns(position: rules_position(units: [ [ :germany, :army, :lon ], [ :germany, :army, :bud ] ], phase: "retreat", dislodged: dislodged))
    end

    it "saves a retreat under the dislodged unit's province and goes back to the order screen" do
      phone.put path, params: { orders: { "lon" => json_of(retreat_to_wal) } }

      expect(phone.response.location).to eq("http://www.example.com#{path}")
      expect(england.orders_for(phase.reload)).to eq({ "lon" => retreat_to_wal })
    end

    it "gives 422 and the sentence for a retreat to the attacker's province, storing nothing" do
      order = rules_order(:retreat, :england, :lon, destination: { "province" => "yor", "coast" => nil })
      phone.put path, params: { orders: { "lon" => json_of(order) } }

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: The dislodged army in LON can't retreat to the province its attacker came from." ])
      expect(SavedOrder.count).to eq(0)
    end

    it "gives 422 for another power's dislodged unit and for a province nothing was dislodged from" do
      phone.put path, params: { orders: { "vie" => json_of(rules_order(:disband, :england, :vie)) } }
      expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: No unit of yours is waiting to retreat from VIE." ])

      phone.put path, params: { orders: { "bud" => json_of(rules_order(:hold, :england, :bud)) } }
      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: No unit of yours is waiting to retreat from BUD." ])
      expect(SavedOrder.count).to eq(0)
    end

    it "gives 422 for a Submit from a seat with nothing to order, and records no submission" do
      phase.update_columns(position: rules_position(units: [ [ :germany, :army, :bud ] ], phase: "retreat", dislodged: [ [ :austria, :army, :vie, :boh ] ]))
      phone.put path, params: { submit: "1" }

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: You have nothing to order in this phase." ])
      expect(Submission.count).to eq(0)
      expect(phase.reload.seat_statuses.find { |status| status.power == "england" }).to have_attributes(idle: true, submitted: false)
    end

    it "submits a seat that has a retreat to give" do
      phone.put path, params: { orders: { "lon" => json_of(retreat_to_wal) }, submit: "1" }

      expect(phone.response.location).to eq("http://www.example.com/games/#{id}")
      expect(england.submitted?(phase)).to be(true)
    end
  end

  # Builds and disbands. England owns LON, EDI, LVP and NWY and has three units away from home, so it is owed one build and may
  # build in any of its three home centers.
  describe "in an adjustment phase" do
    let(:away) { [ [ :england, :army, :yor ], [ :england, :army, :wal ], [ :england, :fleet, :nth ] ] }
    let(:owned) { { lon: :england, edi: :england, lvp: :england, nwy: :england } }
    let(:build_lon) { rules_order(:build, :england, :lon, unit_type: "army", coast: nil) }

    before { phase.update_columns(position: rules_position(units: away, ownership: owned, phase: "adjustment", season: "fall")) }

    it "saves a build under its home center, which needs no unit, and goes back to the order screen" do
      phone.put path, params: { orders: { "lon" => json_of(build_lon) } }

      expect(phone.response.location).to eq("http://www.example.com#{path}")
      expect(england.orders_for(phase.reload)).to eq({ "lon" => build_lon })
    end

    it "gives 422 and the too-many sentence for a second build, and the request stores nothing" do
      phone.put path, params: { orders: { "lon" => json_of(build_lon), "edi" => json_of(rules_order(:build, :england, :edi, unit_type: "army", coast: nil)) } }

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: You have only 1 build due." ])
      expect(SavedOrder.count).to eq(0)
    end

    it "gives 422 and the gem's sentence for a build that is not on a home center" do
      phone.put path, params: { orders: { "nwy" => json_of(rules_order(:build, :england, :nwy, unit_type: "army", coast: nil)) } }

      expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: A build must be in one of the power's own home centers." ])
    end

    it "gives 422 and the too-many sentence for a third disband when two are due" do
      phase.update_columns(position: rules_position(units: away, ownership: { lon: :england }, phase: "adjustment", season: "fall"))
      disbands = %w[yor wal nth].to_h { |province| [ province, json_of(rules_order(:disband, :england, province)) ] }
      phone.put path, params: { orders: disbands }

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: You have only 2 disbands due." ])
      expect(SavedOrder.count).to eq(0)
    end

    it "saves a disband for a unit of the seat's, and a blank clears it" do
      phase.update_columns(position: rules_position(units: away, ownership: { lon: :england }, phase: "adjustment", season: "fall"))
      phone.put path, params: { orders: { "yor" => json_of(rules_order(:disband, :england, :yor)) } }
      expect(england.orders_for(phase.reload).keys).to eq([ "yor" ])

      phone.put path, params: { orders: { "yor" => "" } }
      expect(england.orders_for(phase.reload)).to be_empty
    end
  end

  describe "who may use it" do
    let(:order) { json_of(rules_order(:hold, :england, :lon)) }

    def stranger_page?(response) = response.status == 404 && response.body.include?("We can't find that page.")

    it "gives the stranger response, and stores nothing, with no cookie, signed in as the host with no seat, and with another game's seat" do
      host_only = sign_in_session(created.account).first
      other = create_game(power: "france")

      [ open_session, host_only, other.session ].each do |session|
        session.get path
        expect(stranger_page?(session.response)).to be(true)
        session.put path, params: { orders: { "lon" => order }, submit: "1" }
        expect(stranger_page?(session.response)).to be(true)
      end
      expect(SavedOrder.count).to eq(0)
      expect(Submission.count).to eq(0)
    end

    it "sends a seat's own GET of a number above the latest phase to its seat page, and saves nothing for it" do
      phone.get "/games/#{id}/phases/2/orders"
      expect(phone.response).to have_http_status(:see_other)
      expect(phone.response.location).to eq("http://www.example.com/games/#{id}")
      phone.put "/games/#{id}/phases/2/orders", params: { orders: { "lon" => order } }
      expect(stranger_page?(phone.response)).to be(true)
      expect(SavedOrder.count).to eq(0)
    end

    it "gives the stranger response for a number that is not one of the game's phases" do
      %w[01 0 1abc 1.5 -1].each do |number|
        phone.get "/games/#{id}/phases/#{number}/orders"
        expect(stranger_page?(phone.response)).to be(true), number
        phone.put "/games/#{id}/phases/#{number}/orders", params: { orders: { "lon" => order } }
        expect(stranger_page?(phone.response)).to be(true), number
      end
      expect(SavedOrder.count).to eq(0)
    end
  end

  describe "caching" do
    it "tells the browser not to keep the page or the redirect, and Turbo not to snapshot the page" do
      phone.get path
      expect(phone.response.headers["Cache-Control"]).to include("no-store")
      expect(page.at_css("meta[name=turbo-cache-control][content=no-cache]")).to be_present

      phone.put path, params: { submit: "1" }
      expect(phone.response.headers["Cache-Control"]).to include("no-store")
    end
  end

  describe "after the host has revealed the phase (the page and the refusal)" do
    before { reveal_directly }

    it "refuses a save with 409 and a sentence, and links to the current phase" do
      phone.put path, params: { orders: { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: "1" }

      expect(phone.response).to have_http_status(:conflict)
      expect(page.css(".banner--danger").map(&:text)).to eq([ "Error: The host has already revealed this phase. Your orders were not saved." ])
      expect(page.at_css("a.button[href='/games/#{id}/phases/2/orders']")).to be_present
      expect(SavedOrder.count).to eq(0)
      expect(Submission.count).to eq(0)
    end

    it "sends a read to that phase's results, not the form" do
      phone.get path

      expect(phone.response).to have_http_status(:see_other)
      expect(phone.response.headers["Location"]).to end_with("/games/#{id}/phases/1/results")
      expect(phone.response.headers["Cache-Control"]).to include("no-store")
      expect(phone.response.body).not_to include("<form")
    end
  end
end

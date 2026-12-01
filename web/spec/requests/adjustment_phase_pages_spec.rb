require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 046 Story 3, Story 4, Story 5 for an adjustment phase: the order screen, the seat page, the reveal page and the host's step-in.
# England owns LON, EDI, LVP and NWY and has an army in YOR and a fleet in NTH, so it is owed 2 builds and may build in LON, EDI or LVP.
RSpec.describe "The pages of an adjustment phase", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:england) { game.seats.find_by(power: "england") }
  let(:phase) { game.current_phase }
  let(:phone) { created.session }
  let(:path) { "/games/#{id}/phases/1/orders" }
  let(:owned) { { lon: :england, edi: :england, lvp: :england, nwy: :england } }
  let(:units) { [ [ :england, :army, :yor ], [ :england, :fleet, :nth ] ] }
  let(:army_in_lon) { rules_order(:build, :england, :lon, unit_type: "army", coast: nil) }

  def page(session = phone) = Nokogiri::HTML5(session.response.body)

  def count_line = page.at_css(".adjust-count")&.text&.squish

  before { phase.update_columns(position: rules_position(units: units, ownership: owned, phase: "adjustment", season: "fall")) }

  describe "the order screen of a seat owed two builds (AC-3.1, AC-3.3, AC-3.4)" do
    it "shows the count and the three free home centers as rows that open the picker" do
      phone.get path

      expect(phone.response).to have_http_status(:ok)
      expect(count_line).to eq("Build 2 0 chosen")
      expect(page.css("a.unit-row").map { |a| a["href"] }).to eq([ "#{path}/edi", "#{path}/lon", "#{path}/lvp" ])
      expect(page.text).to include("Tap a home center to choose a build.")
    end

    it "lists each home center with the province and no build yet" do
      phone.get path
      expect(page.css(".unit-row__unit").map { |el| el.text.squish }).to eq([ "Build in Edinburgh (EDI)", "Build in London (LON)", "Build in Liverpool (LVP)" ])
      expect(page.css(".unit-row__order--none").map { |el| el.text.squish }).to eq([ "no build", "no build", "no build" ])
    end

    it "reads a saved build in words, with the count at 1 chosen and the order saved for that province (AC-3.3)" do
      england.save_orders!(phase, { "lon" => json_of(rules_order(:build, :england, :lon, unit_type: "fleet", coast: nil)) })
      phone.get path

      lon = page.css("a.unit-row").find { |a| a["href"].end_with?("/lon") }
      expect(lon.at_css(".unit-row__order").text.squish).to eq("Build a fleet")
      expect(lon.at_css(".unit-row__order--none")).to be_nil
      expect(lon.at_css("svg.unit-icon")["class"]).to include("unit-icon--england")
      expect(count_line).to eq("Build 2 1 chosen")
    end

    context "when the power has a split-coast home center" do
      let(:created) { create_game(power: "russia") }
      let(:russia) { game.seats.find_by(power: "russia") }
      let(:owned) { { mos: :russia, sev: :russia, stp: :russia, war: :russia } }
      let(:units) { [ [ :russia, :army, :pru ], [ :russia, :army, :gal ] ] }

      it "puts a coast in words for a fleet" do
        russia.save_orders!(phase, { "stp" => json_of(rules_order(:build, :russia, :stp, unit_type: "fleet", coast: "sc")) })
        phone.get path

        row = page.css("a.unit-row").find { |a| a["href"].end_with?("/stp") }
        expect(row.at_css(".unit-row__order").text.squish).to eq("Build a fleet, south coast")
      end
    end

    it "says before the tap that a build left out is not made, and the Submit goes through (AC-3.4)" do
      england.save_orders!(phase, { "lon" => json_of(army_in_lon) })
      phone.get path

      bar = page.at_css(".app-actions .submit-bar")
      expect(bar.text.squish).to include("You will build 1 of 2. A build you don't order is not made.")
      expect(bar.text.squish).to include("1 of 2 ordered")

      phone.put path, params: { submit: "1" }
      phone.follow_redirect!
      expect(page.at_css(".submit-bar__state").text).to eq("Submitted · 1 of 2 ordered")
      expect(england.submitted?(phase.reload)).to be(true)
    end

    context "when fewer home centers are free than builds are due" do
      let(:owned) { { lon: :england, edi: :england, lvp: :england, nwy: :england, swe: :england } }
      let(:units) { [ [ :england, :army, :lon ], [ :england, :army, :edi ], [ :england, :fleet, :nth ] ] }

      it "says nothing of a shortfall once the one free home center is chosen" do
        england.save_orders!(phase, { "lvp" => json_of(rules_order(:build, :england, :lvp, unit_type: "army", coast: nil)) })
        phone.get path

        expect(count_line).to eq("Build 2 1 chosen")
        expect(page.at_css(".app-actions .submit-bar").text).not_to include("You will build")
        expect(page.text).not_to include("A build you don't order is not made.")
      end

      it "compares with the one build that can be made when it is not chosen" do
        phone.get path

        expect(page.at_css(".app-actions .submit-bar").text.squish).to include("You will build 0 of 1. A build you don't order is not made.")
      end
    end

    it "does not warn when every build is chosen" do
      england.save_orders!(phase, { "lon" => json_of(army_in_lon),
                                    "edi" => json_of(rules_order(:build, :england, :edi, unit_type: "army", coast: nil)) })
      phone.get path

      expect(count_line).to eq("Build 2 2 chosen")
      expect(page.at_css(".app-actions .submit-bar").text).not_to include("You will build")
    end

    it "shows the same rows in the 422 page of a refused save" do
      phone.put path, params: { orders: { "lon" => json_of(army_in_lon), "edi" => json_of(rules_order(:build, :england, :edi, unit_type: "army", coast: nil)),
                                          "lvp" => json_of(rules_order(:build, :england, :lvp, unit_type: "army", coast: nil)) } }

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(page.text).to include("You have only 2 builds due.")
      expect(count_line).to eq("Build 2 0 chosen")
    end
  end

  describe "the order screen of a seat owed two disbands (AC-3.6)" do
    let(:owned) { { lon: :england, edi: :england } }
    let(:units) { [ [ :england, :army, :yor ], [ :england, :army, :wal ], [ :england, :fleet, :nth ], [ :england, :army, :cly ] ] }
    let(:disband) { ->(at) { json_of(rules_order(:disband, :england, at)) } }

    it "shows the count, every unit as a row, and the sentence about the default above the list" do
      phone.get path

      expect(phone.response).to have_http_status(:ok)
      expect(count_line).to eq("Disband 2 0 chosen")
      expect(page.css("a.unit-row").map { |a| a["href"] }).to eq(%w[cly nth wal yor].map { |p| "#{path}/#{p}" })
      expect(page.css(".unit-row__order").map { |el| el.text.squish }.uniq).to eq([ "keeps" ])
      sentence = "Disbands you don't choose are made for you: the unit farthest from your supply centers goes first, then fleets before armies (DATC 6.J)."
      expect(page.text.squish).to include(sentence)
      list = page.at_css("ul.list")
      expect(page.at_css("p:has(+ ul.list)").text).to include("Disbands you don't choose")
      expect(list).to be_present
    end

    it "counts a saved disband and says in words what was chosen" do
      england.save_orders!(phase, { "yor" => disband.call("yor") })
      phone.get path

      expect(count_line).to eq("Disband 2 1 chosen")
      yor = page.css("a.unit-row").find { |a| a["href"].end_with?("/yor") }
      expect(yor.at_css(".unit-row__order").text.squish).to eq("Disband")
      expect(page.at_css(".app-actions .submit-bar").text.squish).to include("You will disband 1 of 2. The rest are made for you.")
    end

    it "returns the count to 0 chosen when No disband clears it" do
      england.save_orders!(phase, { "yor" => disband.call("yor") })
      england.save_orders!(phase, { "yor" => "" })
      phone.get path

      expect(count_line).to eq("Disband 2 0 chosen")
    end
  end

  describe "a seat with nothing to order (AC-4.2, AC-4.3)" do
    context "when it has no builds and no disbands due" do
      let(:owned) { { lon: :england } }
      let(:units) { [ [ :england, :army, :lon ] ] }

      it "says so on the order screen, with no Submit, no count and no link to a picker" do
        phone.get path

        expect(phone.response).to have_http_status(:ok)
        expect(page.text).to include("You have no builds or disbands due.")
        expect(page.css(".submit-bar, button[name=submit], a.unit-row, .adjust-count")).to be_empty
        expect(page.at_css(".app-actions a").text).to eq("Back to your seat")
      end

      it "says so on the seat page, with no Enter orders link and no count of orders" do
        phone.get "/games/#{id}"

        expect(page.text).to include("You have no builds or disbands due.")
        expect(page.css("#enter-orders")).to be_empty
        expect(page.text).not_to match(/chosen|ordered\./)
      end
    end

    context "when it is owed a build and has no free home center" do
      let(:units) { [ [ :england, :army, :lon ], [ :england, :army, :edi ], [ :england, :army, :lvp ] ] }

      it "says so on both pages" do
        sentence = "You are owed 1 build, but you have no free home center to build in."
        phone.get path
        expect(page.text).to include(sentence)
        expect(page.css(".submit-bar, a.unit-row, .adjust-count")).to be_empty

        phone.get "/games/#{id}"
        expect(page.text).to include(sentence)
        expect(page.css("#enter-orders")).to be_empty
      end
    end
  end

  describe "the seat page of a seat with builds to give (AC-3.1)" do
    it "counts the builds chosen and links to the order screen" do
      england.save_orders!(phase, { "lon" => json_of(army_in_lon) })
      phone.get "/games/#{id}"

      expect(page.text).to include("1 of 2 builds chosen.")
      expect(page.text).not_to include("units ordered")
      expect(page.at_css("#enter-orders")["href"]).to eq(path)
    end

    context "when disbands are due" do
      let(:owned) { { lon: :england } }

      it "counts the disbands chosen" do
        england.save_orders!(phase, { "yor" => json_of(rules_order(:disband, :england, :yor)) })
        phone.get "/games/#{id}"

        expect(page.text).to include("1 of 1 disbands chosen.")
      end
    end
  end

  describe "the status list (AC-4.4)" do
    def states
      page.css("#seat-status .seat-status__row").to_h { |row| [ row["data-power"], row.at_css(".seat-status__state").text.squish ] }
    end

    [ "/games/%<id>s", "/games/%<id>s/host" ].each do |template|
      it "reads Nothing to do for a seat with nothing to order and Not submitted for the seat with something, on #{template.sub('%<id>s', ':id')}" do
        phone.get format(template, id: id)

        expect(phone.response).to have_http_status(:ok)
        expect(states.fetch("england")).to eq("Not submitted")
        expect(states.except("england").values.uniq).to eq([ "Nothing to do" ])
      end
    end
  end

  describe "the host's reveal page (AC-5.1, AC-4.6)" do
    def reveal_page
      phone.get "/games/#{id}/host/phases/1/reveal"
      page
    end

    it "names only the powers with something to order, and ends with the line for an adjustment phase" do
      reveal = reveal_page

      expect(reveal.css(".list__row").map { |row| row.text.squish }).to eq([ "England Not submitted" ])
      expect(reveal.text).to include("Builds they haven't ordered are not made, and disbands they haven't ordered are made for them.")
      expect(reveal.text).not_to include("Their unordered units will hold.")
    end

    it "does not name a seat that has submitted" do
      england.save_orders!(phase, { "lon" => json_of(army_in_lon) }, submit: true)
      reveal = reveal_page

      expect(reveal.css(".list__row")).to be_empty
      expect(reveal.text).to include("Every power has submitted.")
    end

    context "when no seat has anything to order" do
      let(:owned) { {} }
      let(:units) { [] }

      it "says so and still offers the reveal, which moves the game on" do
        reveal = reveal_page

        expect(reveal.text).to include("No power has anything to order in this phase.")
        expect(reveal.at_css("form[action='/games/#{id}/host/phases/1/reveal'] button")).to be_present
        phone.post "/games/#{id}/host/phases/1/reveal"
        expect(phone.response).to have_http_status(:see_other)
        expect(game.phases.count).to eq(2)
      end
    end
  end

  describe "the host stepping into a seat (AC-5.2)" do
    let(:created) { create_game(power: "germany") } # the host holds Germany
    let(:england_token) { game.take_seat!("england") }
    let(:screen) { "/games/#{id}/host/seats/england/phases/1/orders" }

    before do
      england_token
      phone.post "/games/#{id}/host/seats/england/phases/1/step-in"
    end

    it "shows the seat's build screen with the picker links of the stepped-in URLs" do
      phone.get screen

      expect(phone.response).to have_http_status(:ok)
      expect(count_line).to eq("Build 2 0 chosen")
      expect(page.css("a.unit-row").map { |a| a["href"] }).to eq([ "#{screen}/edi", "#{screen}/lon", "#{screen}/lvp" ])
      expect(page.at_css(".banner--warning").text).to include("Acting as England")
    end

    it "walks the picker and saves the build for the seat" do
      phone.get "#{screen}/lon"
      expect(phone.response).to have_http_status(:ok)
      form = page.at_css(".picker .list form")
      phone.put form["action"], params: { orders: { "lon" => form.at_css("input[name='orders[lon]']")["value"] } }

      expect(phone.response).to have_http_status(:see_other)
      expect(england_token.first.orders_for(phase.reload).keys).to eq([ "lon" ])
      phone.get screen
      expect(count_line).to eq("Build 2 1 chosen")
    end

    it "shows the nothing-to-order page of a seat that has nothing" do
      phase.update_columns(position: rules_position(units: [ [ :england, :army, :lon ] ], ownership: { lon: :england }, phase: "adjustment", season: "fall"))
      phone.get screen
      expect(page.text).to include("You have no builds or disbands due.")
      expect(page.css(".submit-bar")).to be_empty
    end
  end
end

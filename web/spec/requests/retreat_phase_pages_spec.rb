require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 046 Story 2, Story 4, Story 5 for a retreat phase: the order screen, the seat page, the reveal page and the host's step-in.
# England's army in LON was dislodged from YOR (WAL is its one way out) and its army in EDI was dislodged from CLY and has no way out.
RSpec.describe "The pages of a retreat phase", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:england) { game.seats.find_by(power: "england") }
  let(:phase) { game.current_phase }
  let(:phone) { created.session }
  let(:path) { "/games/#{id}/phases/1/orders" }
  let(:retreat_to_wal) { rules_order(:retreat, :england, :lon, destination: { "province" => "wal", "coast" => nil }) }

  def page(session = phone) = Nokogiri::HTML5(session.response.body)

  def rows = page.css(".unit-row__body").map { |row| row.text.squish }

  def retreat_position(dislodged)
    rules_position(units: [ [ :germany, :army, :yor ], [ :germany, :army, :cly ], [ :germany, :army, :lvp ], [ :germany, :army, :bud ] ],
                   phase: "retreat", dislodged: dislodged)
  end

  let(:both) { [ [ :england, :army, :lon, :yor ], [ :england, :army, :edi, :cly ] ] }

  before { phase.update_columns(position: retreat_position(dislodged)) }

  let(:dislodged) { both }

  describe "the order screen (AC-2.1, AC-2.4)" do
    it "makes the unit with an option a row that opens its picker, and says the other will be disbanded" do
      phone.get path

      expect(phone.response).to have_http_status(:ok)
      expect(rows).to eq([ "Army in London (LON) disbands" ])
      expect(page.css("a.unit-row").map { |a| a["href"] }).to eq([ "#{path}/lon" ])
      expect(page.text).to include("Your army in EDI has nowhere to retreat, so it will be disbanded.")
      expect(page.css("a[href*='/edi']")).to be_empty
      expect(page.text).to include("A unit with no order is disbanded.")
      expect(page.text).not_to include("A unit with no order holds.")
    end

    it "reads a saved retreat and a saved disband in words" do
      england.save_orders!(phase, { "lon" => json_of(retreat_to_wal) })
      phone.get path
      expect(rows).to eq([ "Army in London (LON) Retreat to Wales (WAL)" ])

      england.save_orders!(phase, { "lon" => json_of(rules_order(:disband, :england, :lon)) })
      phone.get path
      expect(rows).to eq([ "Army in London (LON) Disband" ])
    end

    it "counts what is ordered out of the units that can be ordered, and an explicit disband of the hemmed-in unit does not count" do
      england.save_orders!(phase, { "edi" => json_of(rules_order(:disband, :england, :edi)) })
      phone.get path
      expect(page.at_css(".app-actions .submit-bar").text.squish).to include("0 of 1 ordered")

      england.save_orders!(phase, { "lon" => json_of(retreat_to_wal) })
      phone.get path
      expect(page.at_css(".app-actions .submit-bar").text.squish).to include("1 of 1 ordered")
    end

    it "submits, and lists the unit as submitted" do
      phone.put path, params: { orders: { "lon" => json_of(retreat_to_wal) }, submit: "1" }
      phone.follow_redirect!
      expect(page.at_css(".submit-bar__state").text).to eq("Submitted · 1 of 1 ordered")
    end

    it "shows the order screen's 422 with the same rows" do
      phone.put path, params: { orders: { "lon" => json_of(rules_order(:retreat, :england, :lon, destination: { "province" => "yor", "coast" => nil })) } }
      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(rows).to eq([ "Army in London (LON) disbands" ])
    end
  end

  describe "a seat with nothing to order (AC-4.1)" do
    let(:dislodged) { [ [ :austria, :army, :vie, :boh ] ] }

    it "says so on the order screen, with no Submit and no link to a picker" do
      phone.get path

      expect(phone.response).to have_http_status(:ok)
      expect(page.text).to include("None of your units was dislodged.")
      expect(page.css(".submit-bar, button[name=submit], a.unit-row")).to be_empty
      expect(page.css("a").map { |a| a["href"] }.grep(%r{/orders/})).to be_empty
      expect(page.at_css(".app-actions a").text).to eq("Back to your seat")
    end

    it "says so on the seat page, with no Enter orders link and no count" do
      phone.get "/games/#{id}"

      expect(page.text).to include("None of your units was dislodged.")
      expect(page.css("#enter-orders")).to be_empty
      expect(page.text).not_to match(/units ordered/)
    end

    it "says why for a unit with nowhere to go when it is the seat's only one" do
      phase.update_columns(position: retreat_position([ [ :england, :army, :edi, :cly ] ]))
      phone.get "/games/#{id}"
      expect(page.text).to include("Your army in EDI has nowhere to retreat, so it will be disbanded.")
      expect(page.css("#enter-orders")).to be_empty
    end
  end

  describe "the seat page of a seat with a retreat to give" do
    it "counts the units that can be ordered and links to the order screen" do
      england.save_orders!(phase, { "lon" => json_of(retreat_to_wal) })
      phone.get "/games/#{id}"

      expect(page.text).to include("1 of 1 units ordered.")
      expect(page.at_css("#enter-orders")["href"]).to eq(path)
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

    it "names only the powers with something to order, and ends with the line for a retreat phase" do
      reveal = reveal_page

      expect(reveal.css(".list__row").map { |row| row.text.squish }).to eq([ "England Not submitted" ])
      expect(reveal.text).to include("Their dislodged units will be disbanded.")
      expect(reveal.text).not_to include("Their unordered units will hold.")
    end

    it "does not name a seat that has submitted" do
      england.save_orders!(phase, { "lon" => json_of(retreat_to_wal) }, submit: true)
      reveal = reveal_page

      expect(reveal.css(".list__row")).to be_empty
      expect(reveal.text).to include("Every power has submitted.")
    end

    context "when no seat has anything to order" do
      let(:dislodged) { [] }

      it "says so and still offers the reveal, which moves the game on" do
        reveal = reveal_page

        expect(reveal.text).to include("No power has anything to order in this phase.")
        expect(reveal.text).not_to include("Every power has submitted.")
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

    it "shows the seat's retreat screen with the picker links of the stepped-in URLs" do
      phone.get screen

      expect(phone.response).to have_http_status(:ok)
      expect(rows).to eq([ "Army in London (LON) disbands" ])
      expect(page.css("a.unit-row").map { |a| a["href"] }).to eq([ "#{screen}/lon" ])
      expect(page.text).to include("Your army in EDI has nowhere to retreat")
      expect(page.at_css(".banner--warning").text).to include("Acting as England")
    end

    it "walks the picker and saves the retreat for the seat" do
      phone.get "#{screen}/lon?draft%5Bkind%5D=retreat"
      expect(phone.response).to have_http_status(:ok)
      form = page.at_css(".picker .list form")
      phone.put form["action"], params: { orders: { "lon" => form.at_css("input[name='orders[lon]']")["value"] } }

      expect(phone.response).to have_http_status(:see_other)
      expect(england_token.first.orders_for(phase.reload).keys).to eq([ "lon" ])
    end

    it "shows the nothing-to-order page of a seat that has nothing" do
      phone.post "/games/#{id}/host/seats/england/phases/1/step-in" # the same entry again is harmless
      phase.update_columns(position: retreat_position([ [ :austria, :army, :vie, :boh ] ]))
      phone.get screen
      expect(page.text).to include("None of your units was dislodged.")
      expect(page.css(".submit-bar")).to be_empty
    end
  end
end

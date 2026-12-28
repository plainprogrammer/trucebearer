require "rails_helper"
require_relative "../support/results_fixtures"

# The one line a spring phase carries when the gem skipped the adjustment phase before it.
RSpec.describe "The skipped adjustment line", type: :request do
  include ResultsFixtures

  let(:created) { create_game(power: "france") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:phone) { created.session }
  let(:line) { "No adjustment phase this year: nobody has builds or disbands due." }

  def page = Nokogiri::HTML5(phone.response.body)

  def line_count = page.css("[data-skipped-adjustment]").size

  # A fall that ends with every power as strong as its centers, so no adjustment phase is needed, then the spring that opens.
  def reveal_a_balanced_fall!
    reveal_position!(game, units: [ %i[france army par] ], orders: [], season: "fall", phase: "retreat", ownership: { par: :france })
  end

  # A fall adjustment phase, then the spring that opens after it.
  def reveal_an_adjustment_phase!
    reveal_position!(game, units: [ %i[france army par] ], orders: [], season: "fall", phase: "adjustment", ownership: { par: :france })
  end

  it "leaves the line off the order screen, where it is not about the orders being given" do
    reveal_a_balanced_fall!
    phone.get "/games/#{id}/phases/2/orders"

    expect(phone.response).to have_http_status(:ok)
    expect(line_count).to eq(0)
  end

  [ [ "the seat page", "/games/%{id}" ], [ "the host page", "/games/%{id}/host" ] ].each do |name, template|
    describe name do
      let(:path) { format(template, id: id) }

      it "shows the line on the spring phase opened after a skipped adjustment phase" do
        reveal_a_balanced_fall!
        phone.get path

        expect(phone.response).to have_http_status(:ok)
        expect(line_count).to eq(1)
        expect(page.at_css("[data-skipped-adjustment]").text).to include(line)
        expect(page.at_css("[data-skipped-adjustment]")[:class]).to include("banner--info")
      end

      it "still shows it after the host edits the date of the open phase" do
        reveal_a_balanced_fall!
        game.edit_position!(2, { "action" => "date_set", "from_season" => "spring", "from_year" => 1902, "to_season" => "spring", "to_year" => 1903 })
        phone.get path

        expect(line_count).to eq(1)
      end

      it "shows none on the spring phase opened after an adjustment phase" do
        reveal_an_adjustment_phase!
        phone.get path

        expect(line_count).to eq(0)
      end

      it "shows none in the first phase of a game" do
        phone.get format(template, id: id)

        expect(line_count).to eq(0)
      end
    end
  end

  it "does not draw it on the order screen the host sees while stepped in to another seat" do
    reveal_a_balanced_fall!
    game.take_seat!("england")
    phone.post "/games/#{id}/host/seats/england/phases/2/step-in"
    phone.get "/games/#{id}/host/seats/england/phases/2/orders"

    expect(phone.response).to have_http_status(:ok)
    expect(page.at_css("h1").text).to eq("England's orders")
    expect(line_count).to eq(0)
  end
end

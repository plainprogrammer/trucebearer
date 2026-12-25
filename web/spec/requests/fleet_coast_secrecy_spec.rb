require "rails_helper"
require_relative "../support/rules_helpers"

# A support names a coast from the board, so the player who gives it reads the coast and the fleet's owner learns nothing from
# it: no page of theirs changes (docs/behavior/secrecy.md, "Order secrecy").
RSpec.describe "A coast and another power's order", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "russia") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:russia) { created.session }
  let!(:england) { game.take_seat!("england") }

  before { game.current_phase.update_columns(position: rules_position(units: [ [ :russia, :fleet, :stp, :sc ], [ :england, :fleet, :bot ] ])) }

  def pages
    [ "/games/#{id}", "/games/#{id}/phases/1/orders", "/games/#{id}/phases/1/orders/stp", "/games/#{id}/phases/1/orders/stp?draft%5Bkind%5D=support" ].map do |path|
      russia.get path
      russia.response.body.gsub(/(name="csrf-token" content=")[^"]*/, '\1TOKEN').gsub(/(name="authenticity_token" value=")[^"]*/, '\1TOKEN')
    end
  end

  it "shows the supporter the coast and changes no page of the fleet's owner" do
    before = pages

    support = rules_order(:support_hold, :england, :bot, target: "stp")
    england.first.save_orders!(game.current_phase.reload, { "bot" => json_of(support) })

    supporter = open_session
    supporter.get "/games/#{id}/seat-link?token=#{england.last}"
    supporter.get "/games/#{id}/phases/1/orders"
    lines = Nokogiri::HTML5(supporter.response.body).css(".unit-row__order").map { |line| line.text.squish }

    expect(lines).to eq([ "Support hold in St Petersburg (STP), south coast" ])
    expect(pages).to eq(before)
  end
end

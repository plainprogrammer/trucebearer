require "rails_helper"
require_relative "../support/results_fixtures"

# Pull request media for the board map link on the seat page of an over game: a won game, the way to the map and back, and a
# retired game. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media).
RSpec.describe "Pull request media: the map link of an over game", type: :system, media: true do
  include ResultsFixtures

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let(:units) do
    [ %i[germany army mun], %i[germany army par], %i[germany fleet nth], %i[france army spa], %i[england fleet lon], %i[italy army ven],
      %i[russia army mos], %i[turkey army con] ]
  end

  # The seat is taken first: a retired game takes no new one.
  def sit_down_after
    token = game.take_seat!("france").last
    yield
    visit "/games/#{id}/seat-link?token=#{token}"
    expect(page).to have_link("See the board map")
  end

  # The centers the other powers' units stand on stay theirs through the fall, so Germany takes its winning number from the rest.
  def win!
    theirs = units.reject { |power, _, _| power == :germany }.to_h { |power, _, province| [ province, power ] }
    centers = (RulesEngine.supply_centers.map(&:to_sym) - theirs.keys).first(RulesEngine.victory_centers)
    reveal_position!(game, units: units, orders: [], season: "fall", phase: "retreat",
                           ownership: centers.to_h { |center| [ center, :germany ] }.merge(theirs))
  end

  it "captures a won game's seat page and the way to the map and back" do
    with_viewport(390, 844) do
      sit_down_after { win! }
      media.screenshot("won-seat-page")
      evaluate_script("document.querySelector('a.board-map-link').scrollIntoView({ block: 'center' })")
      media.screenshot("won-seat-page-link")
      media.frame("map-and-back")
      media.frame("map-and-back")

      click_link "See the board map"
      expect(page).to have_css("h1", text: "Board map")
      expect(evaluate_script("document.querySelector('img.board-map').complete")).to be(true)
      media.screenshot("map-page")
      media.frame("map-and-back")
      media.frame("map-and-back")

      click_link "Back to your seat"
      expect(page).to have_css("h1", text: "You hold France")
      media.frame("map-and-back")
      media.frame("map-and-back")
    end

    media.finish("map-and-back")
  end

  it "captures a retired game's seat page" do
    with_viewport(390, 844) do
      sit_down_after { game.retire! }
      media.screenshot("retired-seat-page")
    end
  end
end

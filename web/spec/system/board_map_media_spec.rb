require "rails_helper"
require_relative "../support/rules_helpers"

# Pull request media for the board map: the order screen's link, the map, a retreat board and the words.
# Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media).
RSpec.describe "Pull request media: the board map", type: :system, media: true do
  include RulesHelpers

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }

  def sit_down(token)
    visit "/games/#{id}/seat-link?token=#{token}"
    expect(page).to have_css("h1", text: "You hold France")
  end

  def map_loaded
    expect(page).to have_css("img.board-map")
    expect(evaluate_script("document.querySelector('img.board-map').complete")).to be(true)
  end

  it "captures the link, the map, going there and back, and the words" do
    token = game.take_seat!("france").last

    with_viewport(390, 844) do
      sit_down(token)
      visit "/games/#{id}/phases/1/orders"
      expect(page).to have_link("See the board map")
      media.screenshot("order-screen")
      media.frame("map-and-back")

      click_link "See the board map"
      map_loaded
      media.screenshot("map-page")
      media.frame("map-and-back")
      media.frame("map-and-back")

      find("details.board-words summary").click
      expect(page).to have_css("details.board-words[open]")
      evaluate_script("document.querySelector('details.board-words').scrollIntoView()")
      media.screenshot("board-in-words")

      click_link "Back to your orders"
      expect(page).to have_css("h1", text: "Your orders")
      media.frame("map-and-back")
    end

    media.finish("map-and-back")
  end

  # The image's own window onto the board, so a part of it fills the picture as it does for a player who has pinched in.
  def show_part(x, y, wide, high)
    evaluate_script("document.documentElement.setAttribute('viewBox', '#{x} #{y} #{wide} #{high}')")
  end

  it "captures retreats in a crowded part of the board, as close as a player pinches" do
    token = game.take_seat!("france").last
    units = [ %w[germany army lvp], %w[england army yor], %w[england army edi], %w[england army bel], %w[france army pic],
              %w[germany army hol], %w[italy army ven], %w[italy army tus] ]
    game.open_phase.update_columns(position: rules_position(
      season: "fall", year: 1903, phase: "retreat", units: units,
      ownership: { "lvp" => "england", "edi" => "england", "lon" => "england", "bel" => "england", "hol" => "germany", "ven" => "italy" },
      dislodged: [ %w[england army lvp yor], %w[france army bel pic], %w[austria fleet ven adr] ]
    ))

    with_viewport(390, 480) do
      sit_down(token)
      visit "/games/#{id}/board"
      visit find("img.board-map")["src"]
      expect(page).to have_css("#lvp", visible: :all)
      show_part(83, 215, 333, 410)
      media.screenshot("map-retreat-liverpool-close")
      show_part(330, 400, 333, 410)
      media.screenshot("map-retreat-belgium-venice-close")
    end
  end

  it "captures a retreat board, close enough to read the dislodged unit" do
    token = game.take_seat!("france").last
    start = game.open_phase.position.to_h
    game.open_phase.update_columns(position: RulesEngine.load_position(start.merge(
      "phase" => "retreat",
      "dislodged_units" => [ { "unit" => unit_hash(:italy, :army, :par), "attacker_from" => "bur", "by_convoy" => false } ]
    )))

    with_viewport(390, 844) do
      sit_down(token)
      visit "/games/#{id}/board"
      map_loaded
      media.screenshot("map-retreat")
    end

    with_viewport(1200, 1150) do
      visit "/games/#{id}/board"
      address = find("img.board-map")["src"]
      visit address
      expect(page).to have_css("#par", visible: :all)
      media.screenshot("map-image")
    end
  end
end

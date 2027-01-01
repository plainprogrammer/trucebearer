require "rails_helper"
require_relative "../support/cable_streams"

# Pull request media: what the turn block says in the first turn before every power has joined, and the words changing as the
# last one joins and submits (web/README.md, "Pull request media").
RSpec.describe "Pull request media: before the table has joined", type: :system, media: true do
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england_seat_and_token) { game.take_seat!("england") }
  let(:england) { england_seat_and_token.first }
  let(:germany) { game.seats.find_by(power: "germany") }

  def submit(seat) = seat.save_orders!(game.current_phase, {}, submit: true)

  def block_says(heading) = expect(page).to(have_css("#turn h2", text: heading, exact_text: true, wait: 5))

  def seat_page(token)
    visit "/games/#{id}/seat-link?token=#{token}"
    visit "/games/#{id}"
  end

  it "captures the player and the host before everyone has joined" do
    submit(germany)

    with_viewport(390, 844) do
      seat_page(england_seat_and_token.last)
      block_says("Your turn to order")
      media.screenshot("player-last-to-submit")

      submit(england)
      visit "/games/#{id}"
      block_says("Orders submitted")
      media.screenshot("player-submitted")

      Capybara.reset_sessions!
      sign_in_as_host(started)
      seat_page(started.seat_token)
      block_says("Not everyone has joined")
      media.screenshot("host-seat")

      visit "/games/#{id}/host"
      block_says("Not everyone has joined")
      media.screenshot("host-page")
    end
  end

  it "captures the host page as the last power joins and submits" do
    submit(germany)
    submit(england)
    %w[austria france italy russia].each { |power| submit(game.take_seat!(power).first) }

    with_viewport(390, 844) do
      sign_in_as_host(started)
      visit "/games/#{id}/host"
      connected(3)
      block_says("Not everyone has joined")
      media.frame("last-join")

      turkey = game.take_seat!("turkey").first
      expect(page).to have_no_css("#turn h2", wait: 5)
      media.frame("last-join")

      submit(turkey)
      block_says("The table is waiting for you")
      sleep 0.3 # the redraw reuses the button, so its color is still changing for a moment
      media.frame("last-join")
      media.finish("last-join")
    end
  end
end

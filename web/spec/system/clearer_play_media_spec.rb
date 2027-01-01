require "rails_helper"
require_relative "../support/cable_streams"

# Pull request media: what a seat is asked to do on each screen of a turn, and the host learning that the table is waiting
# (web/README.md, "Pull request media").
RSpec.describe "Pull request media: clearer play", type: :system, media: true do
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }

  def submit(seat) = seat.save_orders!(game.current_phase, {}, submit: true)

  def block_says(heading) = expect(page).to(have_css("#turn h2", text: heading, exact_text: true, wait: 5))

  it "captures a player ordering, submitting and coming back from the results" do
    england, token = game.take_seat!("england")

    with_viewport(390, 844) do
      visit "/games/#{id}/seat-link?token=#{token}"
      visit "/games/#{id}"
      block_says("Your turn to order")
      media.screenshot("seat-your-turn")
      media.frame("order-and-submit")

      click_link "Enter orders"
      expect(page).to have_css(".save-status__rest", text: "Saved, not submitted yet")
      media.screenshot("order-screen")
      media.frame("order-and-submit")

      click_button "Submit orders"
      block_says("Orders submitted")
      expect(england.submitted?(game.current_phase)).to be(true)
      media.screenshot("seat-submitted")
      media.frame("order-and-submit")
      media.finish("order-and-submit")

      game.open_phase.reveal!
      visit "/games/#{id}/phases/1/results"
      expect(page).to have_css(".turn-block a", text: "Go to your seat")
      media.screenshot("results-way-back")
    end
  end

  it "captures the host's own seat page changing when the last other seat submits" do
    england = game.take_seat!("england").first
    germany = game.seats.find_by(power: "germany")
    %w[austria france italy russia turkey].each { |power| submit(game.take_seat!(power).first) } # a full table, so it can wait

    with_viewport(390, 844) do
      sign_in_as_host(started)
      visit "/games/#{id}/seat-link?token=#{started.seat_token}"
      visit "/games/#{id}"
      connected(2)
      submit(germany)
      block_says("Orders submitted")
      media.frame("table-waiting")

      submit(england)
      block_says("The table is waiting for you")
      sleep 0.3 # the redraw reuses the button, so its color is still changing for a moment
      media.screenshot("host-seat-table-waiting")
      media.frame("table-waiting")

      click_link "Go to host controls"
      expect(page).to have_css(".turn-block", text: "No one is left to submit.")
      media.screenshot("host-page-table-waiting")
      media.frame("table-waiting")
      media.finish("table-waiting")
    end
  end
end

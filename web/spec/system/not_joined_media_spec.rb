require "rails_helper"

# Pull request media (MEDIA=1, or bin/pr-media --only spec/system/not_joined_media_spec.rb <number>): what a power nobody holds
# reads before the first reveal and after it, on the seat page, the host page and the reveal confirmation.
RSpec.describe "Pull request media: a power that has not joined yet", type: :system, media: true do
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "england") }
  let(:id) { started.game.public_id }
  let!(:france) { started.game.take_seat!("france") }

  def table = Game.find(started.game.id)

  def scroll_to(selector) = execute_script("document.querySelector(#{selector.to_json}).scrollIntoView({ block: 'start' })")

  def shows(power, word) = expect(page).to(have_css("#seat-status [data-power='#{power}'] .seat-status__state", text: word, exact_text: true, wait: 5))

  # Each state is held for two frames, so the clip can be read.
  def hold_frame = 2.times { media.frame("not-joined") }

  it "captures the seat page, the host page, the reveal confirmation and the list turning at the first reveal" do
    with_viewport(360, 640) do
      sign_in_as_host(started)
      visit "/games/#{id}/seat-link?token=#{started.seat_token}"
      visit "/games/#{id}/host"
      connected(3)
      shows("turkey", "Not joined")
      scroll_to("#who-has-submitted")
      media.screenshot("host-not-joined")

      click_on "Reveal orders"
      expect(page).to have_css("li .text-muted", text: "Not joined: nobody holds it", minimum: 5)
      scroll_to("ul.list")
      media.screenshot("reveal-not-joined")

      visit "/games/#{id}"
      connected(2)
      shows("turkey", "Not joined")
      scroll_to("#who-has-submitted")
      media.screenshot("seat-not-joined")
      hold_frame

      table.take_seat!("italy")
      shows("italy", "Not submitted")
      hold_frame

      table.open_phase.reveal!
      expect(page).to have_css("section[data-results]", wait: 5)
      shows("turkey", "Absent")
      scroll_to("#who-has-submitted")
      media.screenshot("seat-absent")
      hold_frame
    end

    media.finish("not-joined")
  end
end

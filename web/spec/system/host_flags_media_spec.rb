require "rails_helper"

# The pull request's media. The host's page is open on a phone; a seat flags the board in another browser and the banner appears on the
# host's page with no reload; the host dismisses it and the banner goes. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media);
# a normal run and CI skip it.
RSpec.describe "Pull request media: board flags on the host page, live", type: :system, media: true do
  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }

  def connected(count) = expect(page).to have_css("turbo-cable-stream-source[connected]", count: count, visible: :all, wait: 5)

  # The banner is under the phase header on the host page: scroll so the frame shows where it appears.
  def show_banner_area = execute_script("document.querySelector('h1').scrollIntoView(true)")

  it "captures the host page before a flag, the banner arriving without a reload, and the banner going after a dismissal" do
    with_viewport(360, 720) do
      sign_in_as_host(started)
      visit "/games/#{id}/host"
      connected(3)
      show_banner_area
      media.screenshot("host-page-before-flag")
      media.frame("host-flag-live")

      using_session(:france) do
        with_viewport(360, 720) do
          visit "/games/#{id}/seat-link?token=#{france.last}"
          visit "/games/#{id}"
          unfold_board_check
          find_field("What looks wrong? (optional)").fill_in(with: "My fleet is in Gascony, not Brest")
          click_button "This doesn't match the table"
          expect(page).to have_css(".banner--info", text: "You told the host at")
        end
      end

      expect(page).to have_css(".drift-flag .banner--warning", text: "France says the board doesn't match the table", wait: 5)
      show_banner_area
      media.screenshot("host-banner-arrived")
      media.frame("host-flag-live")
      media.frame("host-flag-live")

      click_button "Dismiss"
      expect(page).to have_css(".banner--info", text: "Dismissed France's flag. The board is unchanged.")
      media.screenshot("host-banner-dismissed")
      media.frame("host-flag-live")
    end

    media.finish("host-flag-live")
  end
end

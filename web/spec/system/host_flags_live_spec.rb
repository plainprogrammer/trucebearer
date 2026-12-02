require "rails_helper"

# A board flag reaches an open host page without a reload, and goes from it the same way. The test cable adapter delivers inside this
# process, so these specs exercise Turbo and the pages, not Solid Cable's own delivery (docs/behavior/live-updates.md, "The host-flag stream").
RSpec.describe "Board flags on the host page, live", type: :system do
  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }

  def connected(count) = expect(page).to have_css("turbo-cable-stream-source[connected]", count: count, visible: :all, wait: 5)

  # The host page's three sources are connected, and a marker on the window shows later that the document was never reloaded.
  def open_host_page
    sign_in_as_host(started)
    visit "/games/#{id}/host"
    connected(3)
    execute_script("window.sameDocument = true")
  end

  def same_document? = evaluate_script("window.sameDocument === true")

  def france_flags(note = "My fleet is in Gascony, not Brest")
    Capybara.using_session(:france) do
      with_viewport(360) do
        visit "/games/#{id}/seat-link?token=#{france.last}"
        visit "/games/#{id}"
        find_field("What looks wrong? (optional)").fill_in(with: note)
        click_button "This doesn't match the table"
        expect(page).to have_css(".banner--info", text: "You told the host at")
      end
    end
  end

  it "shows a banner for a flag a seat raises in another browser, without a reload" do
    with_viewport(360) do
      open_host_page
      expect(page).to have_no_css(".drift-flag")

      france_flags

      expect(page).to have_css(".drift-flag .banner--warning", text: "France says the board doesn't match the table", wait: 5)
      expect(page).to have_css(".drift-flag", text: %(Note: "My fleet is in Gascony, not Brest"))
      expect(same_document?).to be(true)
    end
  end
end

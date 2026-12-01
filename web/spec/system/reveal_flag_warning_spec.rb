require "rails_helper"

# Spec 171 Story 4: the reveal screen's flag warning at 360 pixels, with no sideways scroll and controls of at least 44 pixels, above the
# reveal button; and a Dismiss that comes back to the reveal screen, from which the host reveals.
RSpec.describe "The reveal screen's flag warning", type: :system do
  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }
  let!(:england) { game.take_seat!("england") }

  def measure(label)
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at 360"
    small = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(a:not(p a), button, select, input:not([type=hidden]))")).filter((el) => {
        const r = el.getBoundingClientRect(); return r.width > 0 && (r.width < 43.5 || r.height < 43.5);
      }).map((el) => el.className || el.tagName)
    JS
    expect(small).to be_empty, "#{label}: controls under 44 by 44: #{small.join(', ')}"
  end

  def rect_of(script) = evaluate_script(script)

  it "draws the warning above Reveal orders with one flag and with two (AC-4.1)" do
    with_viewport(360) do
      sign_in_as_host(started)
      game.flag_board!(france.first, 1, "My fleet is in Gascony")
      visit "/games/#{id}/host/phases/1/reveal"
      expect(page).to have_css(".drift-flag", count: 1)
      expect(page).to have_css("h2", text: "The board may not match the table")
      measure("the reveal screen with one flag")

      game.flag_board!(england.first, 1, nil)
      visit "/games/#{id}/host/phases/1/reveal"
      expect(page).to have_css(".drift-flag", count: 2)
      measure("the reveal screen with two flags")

      last_block_bottom = rect_of("Array.from(document.querySelectorAll('.drift-flag')).pop().getBoundingClientRect().bottom")
      button_top = rect_of("Array.from(document.querySelectorAll('button')).find((b) => b.textContent.trim() === 'Reveal orders').getBoundingClientRect().top")
      expect(last_block_bottom).to be <= button_top
    end
  end

  it "comes back to the reveal screen after Dismiss, and then reveals (AC-4.2)" do
    with_viewport(360) do
      sign_in_as_host(started)
      game.flag_board!(france.first, 1, nil)
      game.flag_board!(england.first, 1, nil)
      visit "/games/#{id}/host/phases/1/reveal"

      within(first(".drift-flag")) { click_button "Dismiss" }
      expect(page).to have_current_path("/games/#{id}/host/phases/1/reveal")
      expect(page).to have_css(".banner--info", text: "Dismissed England's flag. The board is unchanged.")
      expect(page).to have_css(".drift-flag", count: 1)
      expect(page).to have_css(".drift-flag", text: "France says")

      within(".drift-flag") { click_button "Dismiss" }
      expect(page).to have_current_path("/games/#{id}/host/phases/1/reveal")
      expect(page).to have_no_css(".drift-flag")
      expect(page).to have_no_css("h2", text: "The board may not match the table")

      click_button "Reveal orders"
      expect(page).to have_current_path("/games/#{id}/host")
      expect(page).to have_css(".banner--info", text: "was revealed")
    end
  end

  it "reveals with a flag still open (AC-2.1)" do
    with_viewport(360) do
      sign_in_as_host(started)
      game.flag_board!(france.first, 1, "My fleet is in Gascony")
      visit "/games/#{id}/host/phases/1/reveal"

      click_button "Reveal orders"

      expect(page).to have_current_path("/games/#{id}/host")
      expect(page).to have_css(".banner--info", text: "was revealed")
      expect(BoardFlag.sole.cleared_at).to be_nil
    end
  end
end

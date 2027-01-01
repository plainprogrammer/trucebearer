require "rails_helper"

# A power nobody holds reads "Not joined" until the first reveal and "Absent" after it, on a seat page left open at 360 pixels
# (docs/behavior/phase-lifecycle.md, "Absent powers"). One change is made at a time and waited for, because the test cable adapter
# can deliver messages sent close together out of order. A reveal and a reopening also refresh the page, so this shows what the phone
# ends up with; spec/models/seat_status_broadcast_spec.rb checks the status message each of them sends.
RSpec.describe "A power that has not joined yet", type: :system do
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:id) { started.game.public_id }
  let!(:england) { started.game.take_seat!("england") }

  # A fresh record for each change, as each request has its own.
  def table = Game.find(started.game.id)

  def shows(power, word) = expect(page).to(have_css("#seat-status [data-power='#{power}'] .seat-status__state", text: word, exact_text: true, wait: 5))

  # How far a row's parts stick out of the row: the list hides overflow, so a page-level scroll check would not see it.
  def overflow(power)
    evaluate_script(<<~JS)
      (() => {
        const row = document.querySelector("#seat-status [data-power='#{power}']").getBoundingClientRect();
        const state = document.querySelector("#seat-status [data-power='#{power}'] .seat-status__state").getBoundingClientRect();
        return Math.max(state.right - row.right, row.left - state.left);
      })()
    JS
  end

  it "changes an open seat page as a player joins, the host reveals and the host reopens" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{england.last}"
      visit "/games/#{id}"
      connected(2)
      mark_document
      shows("france", "Not joined")
      shows("turkey", "Not joined")
      expect(overflow("turkey")).to be <= 0

      table.take_seat!("france")
      shows("france", "Not submitted")

      table.open_phase.reveal!
      expect(page).to have_css("section[data-results]", wait: 5)
      shows("turkey", "Absent")
      # The refresh took "connected" off the status element, which it left in place, so the subscriptions themselves are asked for.
      confirmed
      server_holds(id, "Results", "SeatStatus")

      table.reopen_latest!(1)
      expect(page).to have_css(".banner--warning", text: "The host reopened Spring 1901 · Movement", wait: 5)
      shows("turkey", "Not joined")
      expect(same_document?).to be(true)
    end
  end
end

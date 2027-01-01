require "rails_helper"
require_relative "../support/cable_streams"

# The phones left open when a host deletes their account (docs/behavior/access.md, "Deleting an account"). The test cable
# adapter delivers inside this process, so this exercises Turbo and the pages, not Solid Cable's own delivery.
RSpec.describe "A hand-over on open phones", type: :system do
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let(:ann) { make_account(email: "ann@example.org") }

  before { game.take_seat!("england").first.claim_by(ann) }

  def phone(name, &) = Capybara.using_session(name) { with_viewport(360, &) }

  it "takes the host page away from the former host and tells the new one on their seat page" do
    phone("host") do
      sign_in_browser(host_account)
      visit "/games/#{id}/host"
      server_holds(id, "HostFlags", "Results", "SeatStatus")
    end
    phone("seat") do
      sign_in_browser(ann)
      visit "/games/#{id}"
      expect(page).to have_css("h1", text: "You hold England")
      expect(page).not_to have_css("[data-new-host]")
    end
    # Both pages' subscriptions are in place before the deletion, so neither can miss its message.
    phone("seat") { confirmed }
    phone("host") { confirmed }

    AccountDeletion.run!(host_account, choices: { id => "england" })

    phone("seat") do
      expect(page).to have_css("[data-new-host]", text: "You host this game now.", wait: 5)
      expect(page).to have_link("Go to the host page")
    end
    phone("host") do
      expect(page).to have_css("h1", text: "We can't find that page.", wait: 5)
    end
  end
end

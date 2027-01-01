require "rails_helper"

# Pull request media: what a player sees after a host deletes their account and hands them the game.
RSpec.describe "Pull request media: a hand-over", type: :system, media: true do
  let(:started) { Game.start!(host: host_account, power: "germany", name: "Thursday table") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let(:ann) { make_account(email: "ann@example.org") }

  before do
    game.take_seat!("england").first.claim_by(ann)
    AccountDeletion.run!(host_account, choices: { id => "england" })
  end

  it "captures the new host's seat page and the history" do
    sign_in_browser(ann)

    with_viewport(360, 640) do
      visit "/games/#{id}"
      expect(page).to have_css("[data-new-host]")
      find("[data-new-host]").scroll_to(:center)
      media.screenshot("new-host-seat")

      visit "/games/#{id}/history"
      expect(page).to have_css("[data-handovers]")
      media.screenshot("new-host-history")
    end
  end
end

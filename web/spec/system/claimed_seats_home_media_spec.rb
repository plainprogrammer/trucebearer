require "rails_helper"

# Spec 181: pull request media for claimed seats on the home page. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media); a
# normal run and CI skip it. A player who claimed two guest seats signs in on a browser with no seat cookie, finds both games under
# "Your games" on the home page, and opens one seat from its card.
RSpec.describe "Pull request media: claimed seats on the home page", type: :system, media: true do
  it "captures the home page of a browser with no cookie, signed in, and opening a claimed seat from its card" do
    ann = make_account(email: "ann@example.org")
    older = Game.start!(host: make_account(email: unique_email), power: "england", name: "Friday at Sam's").game
    newer = Game.start!(host: make_account(email: unique_email), power: "germany").game
    older.take_seat!("france").first.claim_by(ann)
    newer.take_seat!("russia").first.claim_by(ann)
    older.update_columns(created_at: 3.days.ago)
    newer.update_columns(created_at: 1.day.ago)

    with_viewport(360, 640) do
      visit "/"
      media.screenshot("home-signed-out")
      media.frame("find-a-claimed-seat")

      sign_in_by_email_link("ann@example.org")
      visit "/"
      expect(page).to have_css("a.game-card", count: 2)
      media.screenshot("home-claimed-games")
      media.frame("find-a-claimed-seat")

      find("a.game-card", text: "Friday at Sam's").click
      expect(page).to have_css("h1", text: "You hold France")
      media.screenshot("seat-from-home")
      media.frame("find-a-claimed-seat")
    end

    media.finish("find-a-claimed-seat")
  end
end

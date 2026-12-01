require "rails_helper"

# Spec 044: pull request media for claiming a guest seat. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media); a normal
# run and CI skip it. A guest joins and plays as before, taps to sign in and comes back to the seat page, claims the seat, and then a second phone with no cookie signs in
# with the same account and opens the seat from the account page.
RSpec.describe "Pull request media: claiming a guest seat", type: :system, media: true do
  around do |example|
    original = ENV["TRUCEBEARER_PASSPHRASE"]
    ENV["TRUCEBEARER_PASSPHRASE"] = "open sesame"
    example.run
  ensure
    ENV["TRUCEBEARER_PASSPHRASE"] = original
  end

  def scroll_to_callout = page.execute_script("document.querySelector('section.callout').scrollIntoView({block: 'center'})")

  it "captures the offer signed out and signed in, the claim, and a second phone opening the seat" do
    join_code = nil
    game_path = nil

    with_viewport(360, 640) do
      sign_in_browser(host_account)
      visit "/games/new"
      fill_in "Passphrase", with: "open sesame"
      click_button "England"
      expect(page).to have_css(".qr-card svg[role=img]")
      join_code = find(".join-code").text.delete(" ")
    end

    using_session(:player) do
      with_viewport(360, 640) do
        visit "/join"
        fill_in "Game code", with: join_code
        click_button "Join"
        click_button "France"
        expect(page).to have_css("h1", text: "You hold France")
        game_path = URI(current_url).path
        scroll_to_callout
        media.screenshot("offer-signed-out")
        media.frame("claim-a-seat")

        click_button "Sign in to claim this seat"
        sign_in_by_email_link("ann@example.org")
        expect(page).to have_current_path(game_path) # the claim route stored the seat page for the return (spec 044 D4)
        expect(page).to have_css("section.callout", text: "ann@example.org")
        scroll_to_callout
        media.screenshot("offer-signed-in")
        media.frame("claim-a-seat")

        click_button "Claim this seat"
        expect(page).to have_css(".banner--info", text: "Your account now holds this seat.")
        scroll_to_callout
        media.screenshot("claimed")
        media.frame("claim-a-seat")
      end
    end

    using_session(:laptop) do
      with_viewport(360, 640) do
        sign_in_by_email_link("ann@example.org")
        visit "/account"
        expect(page).to have_css("section[aria-labelledby=seats-heading]", text: "France")
        page.execute_script("document.getElementById('seats-heading').scrollIntoView({block: 'start'})")
        media.screenshot("your-seats")
        media.frame("claim-a-seat")

        click_link "Open"
        expect(page).to have_css("h1", text: "You hold France")
        media.screenshot("seat-on-another-device")
        media.frame("claim-a-seat")
      end
    end

    media.finish("claim-a-seat")
  end
end

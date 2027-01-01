require "rails_helper"

# Pull request media: every state of deleting an account, and the flow as a clip.
RSpec.describe "Pull request media: deleting an account", type: :system, media: true do
  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }
  let(:cat) { make_account(email: "cat@example.org") }

  def game_of(account, name) = Game.start!(host: account, power: "england", name: name).game

  def claimed(game, power, account) = game.take_seat!(power).first.claim_by(account)

  def a_code = DeletionCode.issue!(ann).last

  # The whole page in one picture, at a phone's width.
  def picture(name)
    height = evaluate_script("Math.max(document.documentElement.scrollHeight, 640)")
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 360, height: height, deviceScaleFactor: 1, mobile: false)
    media.screenshot(name)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 360, height: 640, deviceScaleFactor: 1, mobile: false)
  end

  before { sign_in_browser(ann) }

  it "captures a player's account page and confirmation" do
    claimed(game_of(bob, "Autumn league"), "france", ann)

    with_viewport(360, 640) do
      visit "/account"
      expect(page).to have_link("Delete my account")
      picture("delete-account-entry")
      with_mail_on do
        visit "/account/delete"
        expect(page).to have_button("Email me a code")
        picture("delete-player")
      end
    end
  end

  it "captures the flow of a host with a running game, with no mail server, to the goodbye" do
    game = game_of(ann, "Thursday table")
    claimed(game, "france", bob)
    claimed(game, "italy", cat)
    claimed(game_of(bob, "Autumn league"), "france", ann)
    game_of(ann, "Old game").retire!

    with_viewport(360, 640) do
      with_mail_on do
        visit "/account/delete"
        expect(page).to have_button("Email me a code")
        picture("delete-host")
      end
      visit "/account/delete"
      media.frame("delete-flow")
      find("label.choice", text: /Hand it to\s+France/).click
      scroll_to(find("label.choice", text: /Retire it/), align: :center)
      media.frame("delete-flow")
      click_button "Get a code"
      expect(page).to have_field("Code")
      picture("delete-code-no-mail")
      media.frame("delete-flow")
      fill_in "Code", with: a_code
      media.frame("delete-flow")
      click_button "Delete my account"
      expect(page).to have_content("Your account is deleted.")
      media.screenshot("delete-goodbye")
      media.frame("delete-flow")
      media.finish("delete-flow")
    end
  end

  it "captures a host with nobody to hand a game to, and a refusal" do
    game = game_of(ann, "Thursday table")
    claimed(game, "france", bob)

    with_viewport(360, 640) do
      visit "/account/delete"
      find("label.choice", text: /Hand it to\s+France/).click
      click_button "Get a code"
      expect(page).to have_field("Code")
      game.seats.find_by!(power: "france").update!(account_id: nil)
      fill_in "Code", with: a_code
      click_button "Delete my account"
      expect(page).to have_css("[role=alert]", text: "Something changed. Check your choices.")
      picture("delete-refused-no-candidate")
    end
  end

  it "captures a host whose players have no account" do
    game_of(ann, "Thursday table")

    with_viewport(360, 640) do
      visit "/account/delete"
      expect(page).to have_content("No other player has an account")
      picture("delete-host-no-candidate")
    end
  end

  it "captures the only admin" do
    ann.update!(admin: true)

    with_viewport(360, 640) do
      visit "/account/delete"
      expect(page).to have_content("You're the only admin")
      picture("delete-only-admin")
    end
  end

  it "captures the code page with mail" do
    with_viewport(360, 640) do
      with_mail_on do
        visit "/account/delete"
        click_button "Email me a code"
        expect(page).to have_content("We sent an 8-digit code")
        picture("delete-code-mail")
      end
    end
  end
end

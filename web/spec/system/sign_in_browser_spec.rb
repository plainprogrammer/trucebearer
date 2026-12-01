require "rails_helper"

# The system-spec helper that signs a browser in (spec 043): headless Chrome must send the cookie and the app must accept it.
RSpec.describe "Signing a browser in for a spec", type: :system do
  it "shows the Account link to a browser signed in as an account" do
    sign_in_browser(make_account)
    visit "/"

    expect(page).to have_link("Account")
    expect(page).not_to have_link("Sign in")
  end

  it "shows Sign in to a browser nobody signed in" do
    visit "/"

    expect(page).to have_link("Sign in")
    expect(page).not_to have_link("Account")
  end

  it "signs in on the localhost host too", :localhost do
    sign_in_browser(make_account)
    visit "/"

    expect(page).to have_link("Account")
  end

  it "lands the host on the host page" do
    started = Game.start!(host: host_account, power: "england")
    sign_in_as_host(started)

    expect(page).to have_current_path("/games/#{started.game.public_id}/host")
  end

  it "lands the host on the seat page when the browser holds the host's own seat cookie" do
    started = Game.start!(host: host_account, power: "england")
    visit "/"
    name = "seat_#{started.game.public_id}"
    page.driver.browser.manage.add_cookie(name: name, value: signed_cookie_value(name, started.seat_token), path: "/")
    sign_in_as_host(started)

    expect(page).to have_current_path("/games/#{started.game.public_id}")
  end

  it "gives a legacy host cookie no right to the game" do
    legacy = legacy_game
    legacy_cookie(legacy)
    visit "/games/#{legacy.game.public_id}/host"

    expect(page).to have_text("We can't find that page.")
  end
end

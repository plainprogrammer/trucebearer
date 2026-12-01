# Signs a system spec's browser in without the real sign-in pages (spec 043): a live session of the account is started and its
# account_session cookie, signed the way the app signs it, is added to the browser. Specs of the sign-in pages themselves use
# SignInUi instead.
module SignInBrowser
  # The browser must be on a page of the app's host first, or the cookie jar refuses a cookie for it. A spec with the :localhost tag
  # has Capybara.app_host set, so visiting "/" lands on that host.
  def sign_in_browser(account)
    _row, token = Session.start(account)
    visit "/"
    add_browser_cookie("account_session", signed_cookie_value("account_session", token))
    account
  end

  # Signs in as the game's host account, then follows the host link, which sends the host to the page the old host-link visit ended
  # on: the host page, or the seat page when this browser holds the host's own seat.
  def sign_in_as_host(started)
    sign_in_browser(started.game.host_account)
    visit "/games/#{started.game.public_id}/host-link"
  end

  # A browser holding only the host cookie a playtest game's host held (spec 043 D5): a valid claim proof and never a right.
  def legacy_cookie(legacy)
    visit "/"
    name = "host_#{legacy.game.public_id}"
    add_browser_cookie(name, signed_cookie_value(name, legacy.host_token))
  end

  private

  def add_browser_cookie(name, value)
    page.driver.browser.manage.add_cookie(name: name, value: value, path: "/")
  end
end

RSpec.configure { |config| config.include SignInBrowser, type: :system }

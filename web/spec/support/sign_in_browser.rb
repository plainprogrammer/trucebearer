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

  # Signs in as the game's host account and visits the page the app sends a host to first (the same rule as own_seat_target): the seat
  # page when this browser holds the host's own seat cookie, else the host page.
  def sign_in_as_host(started)
    sign_in_browser(started.game.host_account)
    visit holds_hosts_own_seat?(started.game) ? "/games/#{started.game.public_id}" : "/games/#{started.game.public_id}/host"
  end

  # A browser holding only the host cookie a playtest game's host held (spec 043 D5): a valid claim proof and never a right.
  def legacy_cookie(legacy)
    visit "/"
    name = "host_#{legacy.game.public_id}"
    add_browser_cookie(name, signed_cookie_value(name, legacy.host_token))
  end

  private

  # True when the browser's seat_ cookie for the game verifies and names the host's own seat. The browser must be on the app's host.
  def holds_hosts_own_seat?(game)
    name = "seat_#{game.public_id}"
    raw = page.driver.browser.manage.all_cookies.find { |cookie| cookie[:name] == name }&.fetch(:value)
    return false unless raw

    request = ActionDispatch::Request.new(Rails.application.env_config.merge("HTTP_COOKIE" => "#{name}=#{raw}"))
    token = request.cookie_jar.signed[name]
    token.present? && game.seat_for(token) == game.host_seat
  end

  def add_browser_cookie(name, value)
    page.driver.browser.manage.add_cookie(name: name, value: value, path: "/")
  end
end

RSpec.configure { |config| config.include SignInBrowser, type: :system }

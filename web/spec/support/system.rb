# System specs: Capybara drives headless Chrome (decision in Issue #72).
# Selenium Manager finds the Chrome driver, so no driver gem is needed.
# Specs live in spec/system and opt in with `type: :system`.

# Selenium Manager sends usage statistics unless told not to.
ENV["SE_AVOID_STATS"] ||= "true"

module ViewportHelper
  # Runs the block with the page laid out at the given CSS size.
  #
  # A desktop Chrome window cannot be made narrower than about 500 pixels, so
  # resizing the window would not give a 360 pixel page. Device metrics
  # emulation sets the real viewport instead: window.innerWidth, media queries,
  # dvh and position: sticky all see this size. It is not full phone emulation
  # (mobile is off, so there is no touch and the viewport meta tag is not
  # applied), which keeps the layout the same as an iframe of the wanted size would give. Visit pages inside the block.
  # The override is cleared afterwards, so a failure screenshot is taken at the
  # window size from driven_by, not at this one.
  def with_viewport(width, height = 800)
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride",
      width: width, height: height, deviceScaleFactor: 1, mobile: false)
    yield
  ensure
    begin
      browser&.execute_cdp("Emulation.clearDeviceMetricsOverride")
    rescue Selenium::WebDriver::Error::WebDriverError
      # The browser is gone; keep the original failure rather than hide it.
    end
  end

  # Runs the block with the browser sending this user agent (a native shell's, for example), and clears the override afterwards.
  # Give an agent the browser check lets through (Safari 17.2 or Chrome 120 and later).
  def with_user_agent(agent)
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: agent)
    yield
  ensure
    begin
      browser&.execute_cdp("Emulation.setUserAgentOverride", userAgent: "")
    rescue Selenium::WebDriver::Error::WebDriverError
      # The browser is gone; keep the original failure rather than hide it.
    end
  end
end

# The seat page folds "Check the board" until it has something to say (docs/behavior/board.md, "Board drift flags").
module BoardCheckSteps
  # Opens the fold, unless the page drew it open. Waits for the page first, so call it after a visit.
  def unfold_board_check
    expect(page).to have_css(".board-check details")
    find(".board-check summary").click unless page.has_css?(".board-check details[open]", wait: 0)
  end
end

# The seat and host pages fold what is rarely needed (docs/design-system.md, "Closed section").
module FoldSteps
  # Opens the closed section with this id, unless it is open. Waits for the page first, so call it after a visit.
  def open_section(id)
    expect(page).to have_css("details##{id}")
    find("details##{id} > summary").click unless page.has_css?("details##{id}[open]", wait: 0)
  end
end

# A virtual authenticator for the passkey specs: headless Chrome plays the phone's part, so the browser's own JSON
# helpers, the Stimulus controller and the routes run together. `overrides` change what it does: user_verified: false (with user
# verification required) makes the browser raise NotAllowedError at once, as a person cancelling does; user_consenting: false stalls.
module VirtualAuthenticatorHelper
  def with_virtual_authenticator(**overrides)
    options = Selenium::WebDriver::VirtualAuthenticatorOptions.new
    options.protocol = :ctap2
    options.transport = :internal
    options.resident_key = true
    options.user_verification = true
    options.user_verified = true
    overrides.each { |name, value| options.public_send("#{name}=", value) }
    authenticator = page.driver.browser.add_virtual_authenticator(options)
    yield authenticator
  ensure
    authenticator&.remove!
  end
end

RSpec.configure do |config|
  config.include ViewportHelper, type: :system
  config.include VirtualAuthenticatorHelper, type: :system
  config.include BoardCheckSteps, type: :system
  config.include FoldSteps, type: :system

  config.before(:each, type: :system) do
    # Media capture (Issue #162) hides the scrollbar, which headless Chrome would otherwise draw along the right edge of every
    # screenshot. Nothing changes unless MEDIA=1, so a normal run and CI lay pages out as before.
    driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 900 ] do |options|
      Media.chrome_arguments.each { |argument| options.add_argument(argument) }
    end
  end

  # An IP address cannot be a relying-party id, so the passkey specs run with the server as localhost. This is a before hook declared
  # after the driven_by one: an around hook would run first, when the session is still rack_test and has no server. The Rails
  # system-test server sets Capybara.always_include_port, so only the host is given.
  config.before(:each, :localhost, type: :system) { Capybara.app_host = "http://localhost" }
  config.after(:each, :localhost, type: :system) { Capybara.app_host = nil }
end

# Chrome 158 rejects the wildcard origin that Capybara 3.40.0 sends when it
# resets the browser between examples (Storage.clearDataForOrigin with origin
# "*"), so every system spec after the first failed with "* is not a valid
# URL". This shim sends the same clear with real values instead: all cookies
# through Network.clearBrowserCookies, and local storage for the app's own
# origin. Remove it once a Capybara release stops sending "*".
module ChromeResetWithoutWildcardOrigin
  private

  def execute_cdp(cmd, params = {})
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
    types = params[:storageTypes].to_s.split(",") - [ "cookies" ]
    server = Capybara.current_session.server
    if types.any? && server
      [ server.host, "localhost" ].uniq.each { |host| super(cmd, origin: "http://#{host}:#{server.port}", storageTypes: types.join(",")) }
    end
  end
end

require "capybara/selenium/driver"
require "capybara/selenium/driver_specializations/chrome_driver"
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcardOrigin)

# The user agents the native shells send. The marker is the application name, so the iOS agent has no Version/ or Safari/ token.
module NativeAgents
  IOS = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Hotwire Native iOS; Turbo Native iOS; bridge-components: []"
  ANDROID = "Mozilla/5.0 (Linux; Android 14; Pixel 8 Build/AP2A.240805.005; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/131.0.0.0 Mobile Safari/537.36 Hotwire Native Android; Turbo Native Android; bridge-components: []"
  LEGACY = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Turbo Native iOS"
  OLD_IOS = IOS.sub("17_2", "16_0")
  OLD_ANDROID = ANDROID.sub("Chrome/131", "Chrome/100")
  CHROME = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
  OLD_CHROME = CHROME.sub("Chrome/131", "Chrome/100")
  LOOKALIKE = "#{CHROME} Native Browser"
end

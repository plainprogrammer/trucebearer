require "rails_helper"

# In headless Chrome with a virtual authenticator, served on localhost: the browser's own JSON helpers,
# the one Stimulus controller and the routes, together.
RSpec.describe "Passkeys in the browser", type: :system, localhost: true do
  # Removes the helpers (or the whole object) before the page's own scripts run, and collects script errors so a spec can say there
  # were none. The browser is reused by later examples, so the script is taken off again.
  def with_browser_lacking(kind)
    source = case kind
    when :helpers then "delete PublicKeyCredential.parseCreationOptionsFromJSON; delete PublicKeyCredential.parseRequestOptionsFromJSON;"
    when :object then "delete window.PublicKeyCredential;"
    end
    source += "window.addEventListener('error', (e) => { (window.__errors = window.__errors || []).push(e.message) });"
    browser = page.driver.browser
    id = browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: source)["identifier"]
    yield
  ensure
    browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: id) if id
  end

  it "adds a passkey, signs out, and signs in with it, with no email typed" do
    with_virtual_authenticator do
      sign_in_by_email_link("ann@example.org")

      visit "/account/passkeys/new"
      click_button "Add a passkey on this device"
      expect(page).to have_current_path("/account")
      expect(page).to have_content("Added")

      click_button "Sign out"
      expect(page).to have_link("Sign in")

      visit "/sign-in"
      click_button "Sign in with a passkey"
      expect(page).to have_current_path("/")
      expect(page).to have_link("Account")
      expect(page).to have_no_link("Sign in")
      expect(Session.count).to eq(1)
    end
  end

  it "shows a short message and keeps the email route when the person cancels" do
    with_virtual_authenticator(user_verified: false) do
      sign_in_by_email_link("ann@example.org")

      visit "/account/passkeys/new"
      click_button "Add a passkey on this device"
      expect(page).to have_content("That was cancelled")
      expect(page).to have_current_path("/account/passkeys/new")
      expect(page).to have_button("Add a passkey on this device")
      expect(Passkey.count).to eq(0)

      visit "/account"
      click_button "Sign out"
      expect(page).to have_link("Sign in") # signing out is a full page load: wait for it before visiting another page
      visit "/sign-in"
      click_button "Sign in with a passkey"
      expect(page).to have_content("That was cancelled")
      expect(page).to have_field("Email address")
      expect(page).to have_current_path("/sign-in")
    end
  end

  it "shows a short message when the server refuses, and the email form still works" do
    with_virtual_authenticator do
      visit "/sign-in"
      evaluate_async_script(<<~JS)
        const done = arguments[arguments.length - 1];
        const token = document.querySelector("meta[name=csrf-token]")?.content; // none while forgery protection is off in tests
        Promise.all(Array.from({ length: 21 }, () => fetch("/sign-in/passkey/options", {
          method: "POST", headers: { "Content-Type": "application/json", "X-CSRF-Token": token || "" }, body: "{}" }))).then(() => done(true));
      JS
      click_button "Sign in with a passkey"

      expect(page).to have_content("That didn't work")
      expect(page).to have_field("Email address")
      expect(page).to have_current_path("/sign-in")
    end
  end

  [ :helpers, :object ].each do |kind|
    it "hides the passkey button, shows the email form and throws no script error when the browser lacks #{kind == :helpers ? 'the JSON helpers' : 'passkeys altogether'}" do
      with_browser_lacking(kind) do
        visit "/sign-in"

        expect(page).to have_no_button("Sign in with a passkey")
        expect(page).to have_field("Email address")
        fill_in "Email address", with: "ann@example.org"
        click_button "Email me a link"
        expect(page).to have_content("Check your email")
        expect(evaluate_script("window.__errors || []")).to be_empty
      end
    end

    it "says in a sentence that this browser can't make a passkey, on the add page (#{kind})" do
      with_browser_lacking(kind) do
        sign_in_by_email_link("ann@example.org")
        visit "/account/passkeys/new"

        expect(page).to have_content("This browser can't make a passkey")
        expect(page).to have_no_button("Add a passkey on this device")
        expect(page).to have_link("Not now")
        expect(evaluate_script("window.__errors || []")).to be_empty
      end
    end
  end
end

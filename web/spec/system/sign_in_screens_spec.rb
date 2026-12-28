require "rails_helper"

# The sign-in pages at 360 pixels. SCREENSHOTS=<dir> also writes the screenshots of the sign-in pages.
RSpec.describe "The sign-in pages on a phone", type: :system do
  def screenshot(name)
    dir = ENV["SCREENSHOTS"]
    page.save_screenshot(File.join(dir, "#{name}.png")) if dir
  end

  def no_sideways_scroll
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"]
  end

  # Every button and link in the page that a person taps is at least 44 pixels tall (links inside running text are exempt, and there
  # are none on these pages).
  def tap_targets_at_least_44
    small = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("main a, main button, main input:not([type=hidden]), header a, footer a"))
        .filter((el) => el.offsetParent !== null && el.getBoundingClientRect().height < 43.5)
        .map((el) => el.outerHTML.slice(0, 60))
    JS
    expect(small).to eq([])
  end

  def every_field_labelled_and_described
    problems = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("main input:not([type=hidden])")).flatMap((el) => {
        const out = [];
        if (!document.querySelector(`label[for="${el.id}"]`)) out.push(`${el.name} has no label`);
        const hint = el.getAttribute("aria-describedby");
        if (hint && !document.getElementById(hint)) out.push(`${el.name} points at a missing hint`);
        return out;
      })
    JS
    expect(problems).to eq([])
  end

  def focus_ring_is_the_token
    # The token's value, as the browser computes it, against the ring of the focused control.
    token = evaluate_script(<<~JS)
      (() => {
        const probe = document.createElement("span");
        probe.style.color = "var(--color-focus)";
        document.body.appendChild(probe);
        const value = getComputedStyle(probe).color;
        probe.remove();
        return value;
      })()
    JS
    # Tab to the first control in main, as a keyboard does (script focus does not always match :focus-visible).
    6.times do
      break if evaluate_script("!!document.activeElement.closest('main')")

      page.driver.browser.action.send_keys(:tab).perform
    end
    ring = evaluate_script("getComputedStyle(document.activeElement).outlineColor")
    expect(ring).to eq(token)
  end

  def check_page(name)
    expect(page).to have_css("h1")
    no_sideways_scroll
    tap_targets_at_least_44
    every_field_labelled_and_described
    focus_ring_is_the_token
    screenshot(name)
  end

  it "fits the sign-in page, the check page and the link page, with the longest address" do
    long = "#{'a' * 60}@#{'b' * 60}.example.org"
    with_viewport(360, 900) do
      visit "/sign-in"
      check_page("01-sign-in")

      fill_in "Email address", with: long
      with_mail_on do
        click_button "Email me a link"
        expect(page).to have_content("Check your email")
      end
      expect(page).to have_css(".notice-page")
      check_page("02-check-your-email")

      path = ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/sign-in/link\?\S+}]
      visit path
      expect(page).to have_css("h1", text: "Sign in as #{long}")
      check_page("03-confirm-link")

      # Where the link was not asked for, the page also carries the warning, which has to fit as well.
      using_session(:elsewhere) do
        with_viewport(360, 900) do
          visit path
          expect(page).to have_css(".banner--warning")
          check_page("03-confirm-link-elsewhere")
        end
      end

      visit "/sign-in/link?token=junk"
      expect(page).to have_content("That link didn't work")
      check_page("04-link-did-not-work")
    end
  end

  it "fits the account page with a passkey and a name, the add page and the removal page" do
    account = make_account_in_browser
    account.passkeys.create!(external_id: "x", public_key: "y", last_used_at: Time.utc(2026, 12, 1))
    with_viewport(360, 1100) do
      visit "/account"
      fill_in "Your name (optional)", with: "W" * 40
      click_button "Save name"
      expect(page).to have_content("Signed in as")
      check_page("05-account")

      visit "/account/passkeys/new"
      expect(page).to have_css("h1", text: "Add a passkey")
      check_page("06-add-a-passkey")

      visit "/account/passkeys/#{account.passkeys.first.id}/remove"
      expect(page).to have_css("h1", text: "Remove this passkey")
      check_page("07-remove-a-passkey")
    end
  end

  # Signs in by the emailed link, with no passkey support needed, and returns the account.
  def make_account_in_browser
    sign_in_by_email_link("ann@example.org")
    Account.find_by!(email: "ann@example.org")
  end
end

require "rails_helper"

# Spec 051 Story 7: the About page and the footer at 360 pixels. SCREENSHOTS=<dir> also writes the screenshots of AC-7.4.
RSpec.describe "The About page on a phone", type: :system do
  names = %w[TRUCEBEARER_VERSION TRUCEBEARER_COMMIT TRUCEBEARER_MODIFICATIONS TRUCEBEARER_MODIFIED_ON TRUCEBEARER_OPERATOR_CONTACT
             TRUCEBEARER_SOURCE_URL TRUCEBEARER_PASSPHRASE]
  sha = "0123456789abcdef0123456789abcdef01234567"

  around do |example|
    saved = names.to_h { |name| [ name, ENV[name] ] }
    example.run
  ensure
    saved.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
  end

  def settings(hash)
    hash.each { |name, value| ENV[name] = value }
  end

  def screenshot(name)
    dir = ENV["SCREENSHOTS"]
    page.save_screenshot(File.join(dir, "#{name}.png")) if dir
  end

  def no_sideways_scroll
    widths = evaluate_script(<<~JS)
      ({ page: [document.documentElement.scrollWidth, document.documentElement.clientWidth],
         blocks: Array.from(document.querySelectorAll(".key-value, .prose")).map((el) => [el.scrollWidth, el.clientWidth]) })
    JS
    expect(widths["page"].first).to be <= widths["page"].last
    widths["blocks"].each { |scroll, client| expect(scroll).to be <= client }
  end

  def tap_targets_at_least_44(selector)
    small = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(#{selector.to_json})).filter((el) => el.getBoundingClientRect().height < 43.5).length
    JS
    expect(small).to eq(0)
  end

  it "fits a published, unmodified build with a contact, with tappable links (AC-7.1)" do
    settings("TRUCEBEARER_VERSION" => "0.3.1", "TRUCEBEARER_COMMIT" => sha, "TRUCEBEARER_OPERATOR_CONTACT" => "ops@example.org")
    with_viewport(360, 2000) do # tall, so the screenshot shows the whole page
      visit "/about"
      expect(page).to have_css("h1", text: "About this instance")
      no_sideways_scroll
      tap_targets_at_least_44(".key-value a, a.list__row, .app-footer a")
      screenshot("01-about-published")
    end
  end

  it "fits a modified, unpublished build with the longest sensible values (AC-7.2)" do
    settings("TRUCEBEARER_MODIFICATIONS" => "Changed the order pickers. " * 15, "TRUCEBEARER_MODIFIED_ON" => "2026-11-20",
             "TRUCEBEARER_OPERATOR_CONTACT" => "a" * 120, "TRUCEBEARER_SOURCE_URL" => "https://git.example.org/#{'path/' * 20}trucebearer")
    with_viewport(360, 2600) do
      visit "/about"
      expect(page).to have_css(".banner--warning")
      no_sideways_scroll
      screenshot("02-about-modified")
    end
  end

  it "keeps the footer link clear of the sticky action area at the end of an order screen (AC-7.3)" do
    settings("TRUCEBEARER_PASSPHRASE" => "open sesame")
    sign_in_browser(host_account)
    with_viewport(360, 480) do # short, so the order screen overflows and the scroll below moves the page
      visit "/games/new"
      fill_in "Passphrase", with: "open sesame"
      click_button "England"
      expect(page).to have_css("h1", text: "Your game") # the game exists once the host page shows
      visit "/games/#{Game.order(:id).last.public_id}/phases/1/orders"
      expect(page).to have_css(".app-actions") # the order screen's sticky bar
      expect(evaluate_script("document.documentElement.scrollHeight > document.documentElement.clientHeight")).to be(true)
      execute_script("window.scrollTo(0, document.documentElement.scrollHeight)")
      expect(evaluate_script("window.scrollY")).to be > 0
      rects = evaluate_script(<<~JS)
        (() => {
          const link = document.querySelector(".app-footer a").getBoundingClientRect();
          return { top: link.top, bottom: link.bottom, height: link.height, bar: document.querySelector(".app-actions").getBoundingClientRect().top };
        })()
      JS
      expect(rects["height"]).to be >= 43.5
      expect(rects["top"]).to be >= 0
      expect(rects["bottom"]).to be <= rects["bar"] + 0.5 # the link ends above the bar, which never covers it
      screenshot("03-footer-above-the-action-bar")
    end
  end
end

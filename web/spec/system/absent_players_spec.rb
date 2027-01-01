require "rails_helper"

# The screens of absent players at 360 pixels, in a real browser, with no sideways scroll and a tap target of at least 44
# pixels; and one example (tagged media: true, so it runs only with MEDIA=1) that captures the three flows for the pull request.
#
# The game: England is the host, France takes a seat, joining is closed, and the host steps into Turkey, a power nobody holds. Austria,
# Germany, Italy and Russia are nobody's, and France and England have not submitted: in this first turn the status list reads
# "Not joined" and "Not submitted".
RSpec.describe "Absent players at phone width", type: :system do
  # Nothing scrolls sideways, and every link and button on the page is at least 44 pixels tall (the measuring of live_status_spec, on the
  # height alone). It also says how many targets it saw, so a selector that found none could not pass.
  def measure(label, at_least: 1)
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at 360 (#{widths['scroll']} > #{widths['client']})"
    targets = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(a:not(p a), button, input:not([type=hidden]))")).map((el) => {
        const r = el.getBoundingClientRect();
        return { name: (el.className || el.tagName) + " " + el.textContent.trim().slice(0, 30), height: r.height };
      })
    JS
    expect(targets.size).to be >= at_least, "#{label}: only #{targets.size} tap targets found"
    small = targets.select { |target| target["height"] < 43.5 }.map { |target| "#{target['name']} (#{target['height']}px)" }
    expect(small).to be_empty, "#{label}: tap targets under 44 pixels: #{small.join('; ')}"
  end

  def scroll_to(selector) = execute_script("document.querySelector(#{selector.to_json}).scrollIntoView({ block: 'start' })")

  let(:started) { Game.start!(host: host_account, power: "england") }
  let(:game) { started.game }
  let(:id) { game.public_id }

  before do
    game.take_seat!("france")
    game.close_joining!
  end

  # The host's phone: signed in as the host and as England, the host's own seat.
  def host_phone_signs_in
    sign_in_as_host(started)
    visit "/games/#{id}/seat-link?token=#{started.seat_token}"
  end

  it "lays out the host page, the status list, the step-in screens, the reveal screen and the results" do
    with_viewport(360) do
      host_phone_signs_in

      visit "/games/#{id}/host"
      expect(page).to have_css("#seat-status [data-power='turkey'] .seat-status__absent", text: "Not joined")
      expect(page).to have_css("h3", text: "Seats")
      open_section("seats")
      open_section("step-in")
      expect(page).to have_css("ul.list li", text: "Nobody holds this seat", minimum: 4)
      expect(page).to have_css("p", text: "A player who can't come can be replaced by a stand-in")
      expect(page).to have_css("[data-step-in-entry] li", count: 6) # every power but England: France is held, the other five are not
      expect(page).to have_css("[data-step-in-entry] .text-muted", text: "nobody holds it", count: 5)
      measure("the host page", at_least: 11)
      # The step-in list's rows each hold a badge, "Step in" and "nobody holds it"; none may be short.
      rows = evaluate_script("Array.from(document.querySelectorAll('[data-step-in-entry] a')).map((a) => a.getBoundingClientRect().height)")
      expect(rows.size).to eq(6)
      expect(rows.min).to be >= 43.5

      find("[data-step-in-entry] a[href$='/seats/turkey/phases/1/step-in']").click
      expect(page).to have_css("h1", text: "Step into Turkey's seat")
      expect(page).to have_css("p", text: "Nobody holds Turkey.")
      measure("the unheld step-in confirmation", at_least: 2)

      click_on "Step into Turkey"
      expect(page).to have_css(".banner--warning", text: "Acting as Turkey, which nobody holds.")
      expect(page).to have_css(".unit-row", count: 3)
      measure("the stepped-in order screen of an unheld power", at_least: 5)
      click_on "Submit orders"
      expect(page).to have_css(".banner--info", text: "Submitted.")

      visit "/games/#{id}"
      expect(page).to have_css("h1", text: "You hold England")
      expect(page).to have_css("#seat-status [data-power='austria'] .seat-status__absent", text: "Not joined")
      expect(page).to have_css("#seat-status [data-power='france'] .seat-status__state", text: "Not submitted")
      expect(page).to have_css("#seat-status [data-power='turkey'] .seat-status__state", text: "Submitted")
      measure("a seat page with a Not joined row", at_least: 2)

      visit "/games/#{id}/host"
      click_on "Reveal orders"
      expect(page).to have_css("h1", text: "Reveal Spring 1901")
      expect(page).to have_css("li .text-muted", text: "Not joined: nobody holds it", minimum: 4)
      expect(page).to have_css("li .text-muted", text: "Not submitted", exact_text: true, minimum: 2) # France, and England the host
      expect(page).to have_css("p", text: "A power that sends nothing is in civil disorder")
      expect(page).to have_css("p", text: "Their unordered units will hold.")
      expect(page).to have_no_css("li .text-muted", text: "Not joined: nobody holds it (the host stepped in)") # Turkey submitted
      measure("the reveal screen with both kinds of row", at_least: 2)

      click_button "Reveal orders"
      expect(page).to have_css(".banner--info", text: "was revealed")
      %w[austria germany italy russia turkey].each { |power| open_section("results-#{power}") }
      expect(page).to have_css(".result-group", text: "Entered by the host.")
      expect(page).to have_css(".result-group", text: "Nobody held Austria.")
      expect(page).to have_css(".result-group", text: "Civil disorder: its units held.", minimum: 4)
      measure("the host page after the reveal, with the notes", at_least: 4)

      visit "/games/#{id}/host/phases/1/results"
      expect(page).to have_css(".result-group", text: "Entered by the host.")
      expect(page).to have_css(".result-group", text: "Nobody held Russia.")
      measure("the host's results page", at_least: 1)
    end
  end

  # The pull request media (Issue #162): run with MEDIA=1, or through bin/pr-media --only spec/system/absent_players_spec.rb <number>.
  # One clip, "absent-players", and a screenshot of each of the three flows.
  it "captures the status list, a step-in into a power nobody holds, the reveal screen and the results", media: true do
    with_viewport(360, 640) do
      host_phone_signs_in

      visit "/games/#{id}/host"
      expect(page).to have_css("#seat-status [data-power='turkey'] .seat-status__absent", text: "Not joined")
      scroll_to("#seat-status")
      media.screenshot("absent-status")
      media.frame("absent-players")

      open_section("step-in")
      scroll_to("[data-step-in-entry]")
      find("[data-step-in-entry] a[href$='/seats/turkey/phases/1/step-in']").click
      expect(page).to have_css("h1", text: "Step into Turkey's seat")
      media.screenshot("step-in-unheld")
      media.frame("absent-players")

      click_on "Step into Turkey"
      click_on "Fleet in Ankara"
      click_on "Hold"
      expect(page).to have_css(".unit-row__order", text: "holds", minimum: 1)
      click_on "Submit orders"
      expect(page).to have_css(".banner--info", text: "Submitted.")
      media.frame("absent-players")

      visit "/games/#{id}/host"
      click_on "Reveal orders"
      expect(page).to have_css("li .text-muted", text: "Not joined: nobody holds it", minimum: 4)
      expect(page).to have_css("li .text-muted", text: "Not submitted", exact_text: true, minimum: 2)
      scroll_to("ul.list")
      media.screenshot("reveal-screen")
      media.frame("absent-players")

      click_button "Reveal orders"
      open_section("results-austria")
      open_section("results-turkey")
      expect(page).to have_css(".result-group", text: "Entered by the host.")
      scroll_to(".result-group") # the first group: Austria, which nobody held, and its civil-disorder note
      media.screenshot("results-notes")
      media.frame("absent-players")

      execute_script("Array.from(document.querySelectorAll('.result-group')).find((group) => group.textContent.includes('Entered by the host.')).scrollIntoView({ block: 'start' })")
      media.screenshot("results-entered-by-host")
      media.frame("absent-players") # the clip ends on Turkey's group, entered by the host
    end

    media.finish("absent-players")
  end
end

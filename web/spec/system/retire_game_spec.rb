require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/cable_streams"

# The host retires a game on a phone, and the phones left open on it say so (docs/behavior/phase-lifecycle.md, "Retiring a game").
# The test cable adapter delivers inside this process, so this exercises Turbo and the pages, not Solid Cable's own delivery.
RSpec.describe "Retiring a game in the browser", type: :system do
  include RulesHelpers
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") } # [seat, token]
  let(:line) { "The host retired this game" }

  def phone(name, &) = Capybara.using_session(name) { with_viewport(360, &) }

  def england_arrives = visit("/games/#{id}/seat-link?token=#{england.last}")

  def no_sideways_scroll
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"]
  end

  def full_tap_target(selector)
    short = evaluate_script("(() => { const r = document.querySelector(#{selector.to_json}).getBoundingClientRect(); return r.width < 43.5 || r.height < 43.5; })()")
    expect(short).to be(false), selector
  end

  it "lets the host retire from the host page through the confirmation, at phone width" do
    with_viewport(360) do
      sign_in_as_host(started)
      open_section("change-game")
      click_on "Retire this game"
      expect(page).to have_css("h1", text: "Retire this game")
      expect(page).to have_css(".confirm__body p", text: "This can't be undone.")
      no_sideways_scroll
      full_tap_target(".confirm__actions .button--danger")

      click_button "Retire the game"

      expect(page).to have_css("[data-retired]", text: line)
      expect(page).to have_current_path("/games/#{id}/host")
      expect(page).not_to have_css("a", text: "Reveal orders")
      no_sideways_scroll
    end
  end

  it "changes a seat page and an order screen left open, without a reload" do
    phone("seat") do
      england_arrives
      visit "/games/#{id}"
      connected(2)
      mark_document
    end
    phone("orders") do
      england_arrives
      visit "/games/#{id}/phases/1/orders"
      connected(1)
      mark_document
    end

    game.retire!

    phone("seat") do
      expect(page).to have_css("[data-retired]", text: line, wait: 5)
      expect(page).not_to have_css("#turn")
      expect(same_document?).to be(true)
      no_sideways_scroll
    end
    phone("orders") do
      expect(page).to have_css("[data-retired]", text: line, wait: 5)
      expect(page).to have_current_path("/games/#{id}")
    end
  end

  it "shows no card for the game when Back returns to the home page" do
    with_viewport(360) do
      england_arrives
      visit "/"
      expect(page).to have_css("a.game-card")
      find("a.game-card").click
      expect(page).to have_css("h1", text: "You hold England")
      connected(2)

      game.retire!
      expect(page).to have_css("[data-retired]", text: line, wait: 5)
      page.go_back

      expect(page).to have_css("h2, p", text: "Enter secret orders") # the home page, drawn
      expect(page).not_to have_css("a.game-card")
    end
  end
end

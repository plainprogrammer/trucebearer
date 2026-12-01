require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 047 AC-8.1: the new pages and the pages that gain a line, at a phone's width.
RSpec.describe "The reopening's screens at 360 pixels", type: :system do
  include RulesHelpers

  def measure(label) # as live_status_spec does: nothing scrolls sideways, no control under 44 by 44
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at 360"
    small = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(a:not(p a), button, input:not([type=hidden]))")).filter((el) => {
        const r = el.getBoundingClientRect(); return r.width < 43.5 || r.height < 43.5;
      }).map((el) => el.className || el.tagName)
    JS
    expect(small).to be_empty, "#{label}: controls under 44 by 44: #{small.join(', ')}"
  end

  let(:started) { Game.start!(power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") }
  let(:phase1) { game.phases.find_by(number: 1) }

  before do
    england.first.save_orders!(phase1, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
    phase1.reveal!
    StepIn.record!(phase: game.open_phase, seat: england.first)
    game.edit_position!(2, { "action" => "date_set", "to_season" => "fall", "to_year" => 1902 })
  end

  it "lays out the confirmation, the host page with a reopening, the seat page with the notice and a marked results page without scrolling sideways" do
    with_viewport(360) do
      visit "/games/#{id}/host-link?token=#{started.host_token}"
      visit "/games/#{id}/host/phases/1/reopen"
      expect(page).to have_css(".confirm .button--danger")
      measure("the confirmation")

      click_button "Reopen Spring 1901 · Movement"
      expect(page).to have_css(".banner--info", text: "is open again")
      visit "/games/#{id}/host"
      expect(page).not_to have_css("[data-seat-history]")
      expect(page).to have_css(".banner--warning", text: "The host reopened")
      measure("the host page with the reopening")
      visit "/games/#{id}/history"
      expect(page).to have_css("[data-open-block]", text: "reopened")
      measure("the history page with the reopening")

      Capybara.using_session(:england) do # a browser that holds the host cookie would be sent to a step-in by another seat's link
        with_viewport(360) do
          visit "/games/#{id}/seat-link?token=#{england.last}"
          visit "/games/#{id}"
          expect(page).to have_css(".banner--warning", text: "The host reopened Spring 1901 · Movement")
          measure("the seat page with the notice")

          england.first.save_orders!(phase1.reload, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
          phase1.reload.reveal!
          visit "/games/#{id}/phases/1/results"
          expect(page).to have_css(".changed-marker", text: "Changed")
          measure("the results page with the marker")
        end
      end
      visit "/games/#{id}/host/phases/1/results"
      measure("the host's results page with the marker")
    end
  end
end

require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 047 AC-3.4 and AC-8.2: the host reopens in one browser and every phone is told in its own, without a reload. The test cable adapter
# delivers inside this process, so this exercises Turbo and the pages, not Solid Cable's own delivery (as spec 024 and spec 025 did).
RSpec.describe "Reopening a phase on every phone", type: :system do
  include RulesHelpers

  def connected(count) = expect(page).to have_css("turbo-cable-stream-source[connected]", count: count, visible: :all, wait: 5)

  let(:started) { Game.start!(power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") }
  let!(:france) { game.take_seat!("france") }
  let(:phase1) { game.phases.find_by(number: 1) }

  before do
    england.first.save_orders!(phase1, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
    france.first.save_orders!(phase1, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
    phase1.reveal! # phase 2 is open, phase 1 revealed
  end

  def host_reopens
    Capybara.using_session(:reopener) do
      with_viewport(360) do
        visit "/games/#{id}/host-link?token=#{started.host_token}"
        click_on "Reopen Spring 1901 · Movement"
        expect(page).to have_css("h1", text: "Reopen Spring 1901 · Movement")
        click_button "Reopen Spring 1901 · Movement"
        expect(page).to have_css(".banner--info", text: "Spring 1901 · Movement is open again. Fall 1901 · Movement was removed.")
      end
    end
  end

  it "moves a seat page, an order screen of the next phase and a picker step to the seat page with the notice (AC-3.4)" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{england.last}"
      visit "/games/#{id}/phases/2/orders"
      connected(1)
      Capybara.using_session(:picker) do
        with_viewport(360) do
          visit "/games/#{id}/seat-link?token=#{england.last}"
          visit "/games/#{id}/phases/2/orders/edi"
          connected(1)
          Capybara.using_session(:france) do
            with_viewport(360) do
              visit "/games/#{id}/seat-link?token=#{france.last}"
              visit "/games/#{id}"
              connected(2)
              expect(page).to have_css("section[data-results]")

              host_reopens

              expect(page).to have_css(".banner--warning", text: "The host reopened Spring 1901 · Movement", wait: 5)
              expect(page).not_to have_css("section[data-results]")
              expect(page).to have_css(".phase-header", text: /spring 1901/i)
            end
          end
          expect(page).to have_current_path("/games/#{id}", wait: 5) # the picker step of the removed phase
          expect(page).to have_css(".banner--warning", text: "The host reopened Spring 1901 · Movement")
        end
      end
      expect(page).to have_current_path("/games/#{id}", wait: 5) # the order screen of the removed phase
      expect(page).to have_css(".banner--warning", text: "The host reopened Spring 1901 · Movement")
    end
  end

  it "takes a phone from the results to the notice and back to the results with the change marked, without a reload (AC-8.2)" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}"
      connected(2)
      expect(page).to have_css("section[data-results] .result-row", text: "Move to North Sea (NTH)")

      host_reopens
      expect(page).to have_css(".banner--warning", text: "The host reopened", wait: 5)
      expect(page).not_to have_css("section[data-results]")

      england.first.save_orders!(phase1.reload, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
      phase1.reload.reveal!

      expect(page).to have_css("section[data-results] .changed-marker", text: "1 result changed", wait: 5)
      expect(page).to have_css(".result-row .changed-marker", text: "Changed", count: 1)
      expect(page).not_to have_css(".banner--warning", text: "The host reopened")
    end
  end
end

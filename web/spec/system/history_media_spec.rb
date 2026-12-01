require "rails_helper"
require_relative "../support/rules_helpers"

# Issue #50: the pull request's media. A seat's history with its event log, the host's history with the removed-phase lines, the replaced results,
# the host declaring a draw while a seat watches its page change to the game-over page, and the drawn game's standings. Tagged media: true, so it
# runs only with MEDIA=1 (bin/pr-media); a normal run and CI skip it.
RSpec.describe "Pull request media: the history and the draw", type: :system, media: true do
  include RulesHelpers

  let(:centers) { %w[bel hol den swe nwy spa] }
  let(:started) { Game.start!(power: "england") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }
  let!(:germany) { game.take_seat!("germany") }
  let(:sentence) { "Game over: the table agreed a draw." }

  def phase(number) = game.phases.find_by(number: number)

  def events!(number, center)
    game.flag_board!(france.first, number, "never shown on a page")
    game.edit_position!(number, { "action" => "owner_set", "center" => center, "to" => "germany" })
    StepIn.record!(phase: phase(number), seat: france.first)
    game.reissue_seat!(germany.first)
    game.flag_board!(germany.first, number, nil)
  end

  before do
    (1..5).each do |number|
      events!(number, centers[number]) if [ 2, 4 ].include?(number)
      phase(number).reveal!
    end
    events!(6, centers[5]) # the open phase, which the reopening removes
    game.reopen_latest!(5)
    phase(5).reveal!
    StepIn.record!(phase: phase(6), seat: france.first)
  end

  def scroll_to(selector) = page.execute_script("document.querySelector(#{selector.to_json}).scrollIntoView({ block: 'start' })")

  it "captures the history, its event log, the replaced results, the draw confirmation, the draw on a watching phone and the standings" do
    using_session(:france) do
      with_viewport(360, 720) do
        visit "/games/#{id}/seat-link?token=#{france.last}"
        visit "/games/#{id}/history"
        expect(page).to have_css("[data-timeline] li", minimum: 5)
        media.screenshot("history")
        scroll_to("[data-event-log]")
        media.screenshot("history-event-log")
        click_on "Results it replaced"
        expect(page).to have_css("h1", text: "Results it replaced")
        media.screenshot("replaced-results")
      end
    end

    with_viewport(360, 720) do
      visit "/games/#{id}/host-link?token=#{started.host_token}"
      visit "/games/#{id}/history"
      expect(page).to have_css("[data-removed] li")
      scroll_to("[data-open-block]")
      media.screenshot("history-host-removed-lines")
    end

    using_session(:france) do
      with_viewport(360, 720) do
        visit "/games/#{id}"
        expect(page).to have_css("turbo-cable-stream-source[connected]", minimum: 1, visible: :all, wait: 5)
        media.frame("declare-a-draw")

        using_session(:host) do
          with_viewport(360, 720) do
            visit "/games/#{id}/host-link?token=#{started.host_token}"
            click_on "Declare a draw after #{phase(5).title}"
            expect(page).to have_css("h1", text: "Declare a draw")
            media.screenshot("draw-confirmation")
            media.frame("declare-a-draw")
            click_button "Declare a draw"
            expect(page).to have_css(".banner--info", text: "The game ended in a draw.")
            media.frame("declare-a-draw")
          end
        end

        expect(page).to have_css("[data-game-over]", text: sentence, wait: 5)
        media.frame("declare-a-draw")
        media.frame("declare-a-draw")
        media.screenshot("seat-game-over")
      end
    end

    media.finish("declare-a-draw")

    using_session(:france) do
      with_viewport(360, 720) do
        visit "/games/#{id}/history"
        expect(page).to have_css(".sc-table")
        scroll_to(".sc-table")
        media.screenshot("drawn-standings")
      end
    end
  end
end

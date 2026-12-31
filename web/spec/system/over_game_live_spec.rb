require "rails_helper"
require_relative "../support/results_fixtures"
require_relative "../support/cable_streams"

# A phone left on a finished game's page hears the host take the ending back (docs/behavior/live-updates.md, "The reveal refresh").
# The test cable adapter delivers inside this process, so this exercises Turbo and the pages, not Solid Cable's own delivery.
RSpec.describe "Reopening a finished game on the phones left on it", type: :system do
  include ResultsFixtures
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") } # [seat, token]
  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }
  let(:reopened) { "The host reopened Fall 1901 · Retreat" }

  # Germany wins at the reveal of phase 1, which is the phase a reopening takes back.
  def win! = reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })

  def phone(name, &) = Capybara.using_session(name) { with_viewport(360, &) }

  # Puts one phone on one page of the finished game. A host phone signs in as the host's account; any other holds England's seat.
  def leave_on(name, path)
    phone(name) do
      name.start_with?("host") ? sign_in_as_host(started) : visit("/games/#{id}/seat-link?token=#{england.last}")
      visit path
      expect(page).to have_css("[data-game-over]")
      connected(1) # so the reopening reaches this phone as it is broadcast, not only when it reconnects
      mark_document
    end
  end

  # Waits for what only the fresh page has, before any check that something is gone.
  def expect_seat_or_host_page(path)
    expect(page).to have_css(".banner--warning", text: reopened, wait: 5)
    expect(page).to have_current_path(path)
    expect(page).not_to have_css("[data-game-over]")
    expect(same_document?).to be(true)
  end

  it "refreshes a seat phone and a host phone that watched the game end, without a reload" do
    phone("seat") do
      visit "/games/#{id}/seat-link?token=#{england.last}"
      visit "/games/#{id}"
      connected(2)
      mark_document
    end
    phone("host") do
      sign_in_as_host(started)
      visit "/games/#{id}/host"
      connected(3)
      mark_document
    end

    win!
    %w[seat host].each do |name|
      phone(name) do
        expect(page).to have_css("[data-game-over]", wait: 5)
        expect(page).to have_link("See the board map") if name == "seat" # it arrives with the ending, with no reload
        connected(1) # the over page's one stream, on the element the open page's was
      end
    end

    game.reload.reopen_latest!(1)

    phone("seat") { expect_seat_or_host_page("/games/#{id}") }
    phone("host") { expect_seat_or_host_page("/games/#{id}/host") }
  end

  it "refreshes the seat, host, history and results pages without a reload" do
    win!
    leave_on("seat", "/games/#{id}")
    leave_on("host", "/games/#{id}/host")
    leave_on("history", "/games/#{id}/history")
    leave_on("results", "/games/#{id}/phases/1/results")
    leave_on("host results", "/games/#{id}/host/phases/1/results")

    phone("seat") { expect(page).to have_link("See the board map") }

    game.reopen_latest!(1)

    phone("seat") do
      expect_seat_or_host_page("/games/#{id}")
      expect(page).to have_no_link("See the board map")
    end
    phone("host") { expect_seat_or_host_page("/games/#{id}/host") }
    phone("results") { expect_seat_or_host_page("/games/#{id}") } # the results are gone, so the seat page
    phone("host results") { expect_seat_or_host_page("/games/#{id}/host") }
    phone("history") do
      expect(page).to have_css("[data-history]", text: "No phase has been revealed yet.", wait: 5)
      expect(page).not_to have_css("[data-game-over], .sc-table")
      expect(same_document?).to be(true)
    end
  end

  # Closes or reopens the page's Action Cable consumer, through the module turbo-rails exports.
  def socket(action)
    page.evaluate_async_script(<<~JS, action)
      const [action, done] = [arguments[0], arguments[arguments.length - 1]]
      import("@hotwired/turbo-rails").then(({ cable }) => cable.getConsumer()).then((consumer) => { consumer[action](); done(true) })
    JS
  end

  it "catches up a phone whose socket was closed while the host reopened" do
    win!
    leave_on("seat", "/games/#{id}")
    phone("seat") do
      socket("disconnect")
      expect(page).to have_no_css("turbo-cable-stream-source[connected]", visible: :all)

      game.reopen_latest!(1) # broadcast now: this phone is not listening
      socket("connect")

      expect_seat_or_host_page("/games/#{id}")
    end
  end
end

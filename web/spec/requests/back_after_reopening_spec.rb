require "rails_helper"
require_relative "../support/results_fixtures"

# A reopening takes back how a game ended, and Turbo restores a snapshot on Back without asking the server, so no page that
# draws the Game over line, the draw or the final standings may be kept (docs/behavior/secrecy.md, "No-store pages"). The
# seat and host pages are in seat_status_pages_spec.rb.
RSpec.describe "Back after a reopening", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") }
  let(:england_phone) { open_session.tap { |phone| phone.get "/games/#{id}/seat-link", params: { token: england.last } } }

  def win!
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
  end

  def draw!
    reveal_position!(game, units: [], orders: [])
    game.declare_draw!(1)
  end

  def page_of(session, path)
    session.get path
    expect(session.response).to have_http_status(:ok), path
    Nokogiri::HTML5(session.response.body)
  end

  def cache_tags(page) = page.css("meta[name='turbo-cache-control']").map { |meta| meta["content"] }

  def pages_that_say_how_it_ended
    [ [ england_phone, "/games/#{id}/history" ], [ england_phone, "/games/#{id}/phases/1/results" ],
      [ created.session, "/games/#{id}/history" ], [ created.session, "/games/#{id}/host/phases/1/results" ] ]
  end

  it "keeps no snapshot of the history or either results page of an over game" do
    win!

    pages_that_say_how_it_ended.each do |session, path|
      page = page_of(session, path)

      expect(page.css("[data-game-over]")).not_to be_empty, path
      expect(cache_tags(page)).to eq([ "no-cache" ]), path
    end
  end

  # A reopening in a game that is going on takes back results too, so the tag does not wait for the end.
  it "keeps no snapshot of the history or either results page of an open game" do
    reveal_position!(game, units: [], orders: [])
    expect(game).not_to be_over

    pages_that_say_how_it_ended.each do |session, path|
      expect(cache_tags(page_of(session, path))).to eq([ "no-cache" ]), path
    end
  end

  # Why the home page needs no tag for this: a card shows the game's latest phase and no word of how it ended, and reopening
  # the phase that ended a game leaves that phase the latest.
  %w[win draw].each do |ending|
    it "draws the same home cards before and after the phase that ended the game by a #{ending} is reopened" do
      account = make_account(email: unique_email)
      game.take_seat!("france").first.claim_by(account)
      account_phone = sign_in_session(account).first
      phones = { "host" => created.session, "guest seat" => england_phone, "claimed seat" => account_phone }
      send("#{ending}!")
      expect(game).to be_over
      cards = -> { phones.transform_values { |phone| page_of(phone, "/").css(".game-cards").map(&:to_html) } }
      before = cards.call

      game.reopen_latest!(1)

      expect(game).not_to be_over
      expect(before.values).to all(be_present)
      expect(cards.call).to eq(before)
    end
  end
end

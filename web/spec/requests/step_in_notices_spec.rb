require "rails_helper"
require_relative "../support/rules_helpers"

# The seat's owner is told, and the game's history keeps the step-ins.
RSpec.describe "Step-in notices and history", type: :request do
  include RulesHelpers

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:england_and_token) { game.take_seat!("england") }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:host) { created.session }

  def page(session = host) = Nokogiri::HTML5(session.response.body)

  def phone_for(token) = open_session.tap { |phone| phone.get "/games/#{id}/seat-link", params: { token: token } }

  # A step-in counts only from the seat's held_since, which is the real time the seat was taken, so a step-in at a chosen
  # time of day is made tomorrow. Read once, so an example that runs across midnight cannot disagree with itself.
  let(:tomorrow) { Time.current.utc.tomorrow }

  def tomorrow_at(hour, minute) = tomorrow.change(hour: hour, min: minute)

  # The step-ins are made at a later time than the seats' held_since, as they always are for a held seat.
  # Some examples travel in time, so the host's session row is made as new as the request first (it lasts 30 days from its last use).
  def confirm(power = "france", number = 1)
    created.account.sessions.update_all(last_seen_at: Time.current)
    host.post("/games/#{id}/host/seats/#{power}/phases/#{number}/step-in")
  end

  def notice(session) = page(session).css(".banner--warning").map { |banner| banner.text.squish }.grep(/The host entered/)

  it "shows France one banner with the time on its seat page and order screen" do
    travel_to(tomorrow_at(20, 42)) { confirm }
    phone = phone_for(france_and_token.last)

    [ "/games/#{id}", "/games/#{id}/phases/1/orders" ].each do |path|
      phone.get path
      expect(notice(phone)).to eq([ "Warning: The host entered your orders at 8:42 PM UTC." ]), path
      expect(page(phone).at_css(".banner--warning time")["datetime"]).to eq(tomorrow_at(20, 42).iso8601), path
    end
  end

  it "lists every time in the one banner" do
    travel_to(tomorrow_at(20, 42)) { confirm }
    travel_to(tomorrow_at(21, 5)) { confirm }
    phone = phone_for(france_and_token.last)
    phone.get "/games/#{id}"

    expect(notice(phone)).to eq([ "Warning: The host entered your orders at 8:42 PM UTC, 9:05 PM UTC." ])
  end

  it "shows it to no one else, not even the stepped-in host on France's own screen" do
    confirm
    host.get "/games/#{id}/host/seats/france/phases/1/orders"
    expect(notice(host)).to be_empty
    england = phone_for(england_and_token.last)
    [ "/games/#{id}", "/games/#{id}/phases/1/orders" ].each do |path|
      england.get path
      expect(notice(england)).to be_empty, path
      # France is named in the status list of the seven powers, and only there.
      outside_status = Nokogiri::HTML5(england.response.body).tap { |doc| doc.at_css("#seat-status")&.remove }.to_html
      expect(outside_status).not_to match(/France|stepped/), path
    end
    host.get "/games/#{id}"
    expect(notice(host)).to be_empty
  end

  it "tells France in the new link's seat page after a reissue and a step-in" do
    host.post "/games/#{id}/host/seats/france/reissue"
    host.follow_redirect!
    link = page.at_css(".qr-card__link").text.delete_prefix("http://www.example.com")
    host.get link
    host.post "/games/#{id}/host/seats/france/phases/1/step-in"
    phone = open_session
    phone.get link
    phone.get "/games/#{id}"

    expect(notice(phone).size).to eq(1)
  end

  it "keeps the history on the history page, and drops the notice in the next phase" do
    travel_to(tomorrow_at(20, 42)) { confirm }
    travel_to(tomorrow_at(20, 43)) { game.current_phase.reveal! }
    phone = phone_for(france_and_token.last)
    phone.get "/games/#{id}"
    expect(notice(phone)).to be_empty

    host.get "/games/#{id}/history"
    expect(page.css("[data-timeline] > li > a").map { |a| a.text.squish }).to eq([ "Spring 1901 · Movement revealed 8:43 PM UTC" ])
    expect(page.css("[data-event-log] > li").map { |li| reading_text(li) }).to eq([ "The host stepped in for France at 8:42 PM UTC." ])
    expect(page.at_css("[data-event-log] .power-badge").text).to eq("France")
  end

  it "says so when there are none, and lists several oldest first" do
    host.get "/games/#{id}/history"
    expect(page.at_css("[data-history]").text).to include("No phase has been revealed yet.")

    confirm("england")
    confirm("france")
    host.get "/games/#{id}/history"
    expect(page.css("[data-open-block] [data-event-log] .power-badge").map(&:text)).to eq([ "England", "France" ]) # the open phase's block, for the host
  end

  it "shows no order, count or submitted state in the history, and the host page stays free of them" do
    england_and_token.first.save_orders!(game.current_phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
    confirm("england")
    host.get "/games/#{id}/history"

    history = page.at_css("[data-history]")
    expect(history.at_css("[data-event-log]")).not_to be_nil
    expect(history.css("select, option")).to be_empty
    expect(history.text).not_to match(/ordered|Submitted|\d of \d|Hold/)
    host.get "/games/#{id}/host"
    expect(host.response.body).not_to match(/\bordered\b/)
  end
end

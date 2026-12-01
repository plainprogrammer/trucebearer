require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 044 Story 9: a claim changes how a seat is opened and nothing about who sees its orders.
RSpec.describe "Claimed seats and secrecy", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let(:ann) { make_account(email: "ann@example.org") }

  def page(session) = Nokogiri::HTML5(session.response.body)
  def hold(power, at) = json_of(rules_order(:hold, power, at))

  def stripped(session)
    doc = page(session)
    doc.css("header a.app-header__link, section.callout").each(&:remove)
    doc.to_html.gsub(/\s+/, " ")
  end

  before do
    france.save_orders!(game.current_phase, { "par" => hold(:france, :par) })
    france.claim_by(ann)
  end

  it "shows an account-opened seat's pages exactly as the cookie-opened seat's, apart from the callout and the header link (AC-9.5)" do
    by_cookie = open_session
    by_cookie.get "/games/#{id}/seat-link", params: { token: france_and_token.last }
    by_account = sign_in_session(ann).first

    [ "/games/#{id}", "/games/#{id}/phases/1/orders", "/games/#{id}/phases/1/orders/par", "/games/#{id}/history" ].each do |path|
      by_cookie.get path
      by_account.get path
      expect(by_account.response.status).to eq(by_cookie.response.status), path
      expect(stripped(by_account)).to eq(stripped(by_cookie)), path
    end
  end

  it "shows an account-opened seat's results page as the cookie-opened seat's, apart from the callout and the header link (AC-9.5)" do
    game.open_phase.reveal!
    by_cookie = open_session
    by_cookie.get "/games/#{id}/seat-link", params: { token: france_and_token.last }
    by_account = sign_in_session(ann).first

    [ "/games/#{id}/phases/1/results", "/games/#{id}" ].each do |path|
      by_cookie.get path
      by_account.get path
      expect(by_account.response.status).to eq(by_cookie.response.status), path
      expect(stripped(by_account)).to eq(stripped(by_cookie)), path
    end
  end

  it "gives the host no order of a claimed seat before a step-in into it (AC-9.4; the route sweeps of order_secrecy_spec cover every page)" do
    host = created.session
    host.get "/games/#{id}/host/seats/france/phases/1/orders"
    expect(host.response).to have_http_status(:not_found)

    host.get "/games/#{id}/host/seats/france/phases/1/orders/par"
    expect(host.response).to have_http_status(:not_found)
  end

  it "tells the owner of a claimed seat of a step-in on whichever device the account opens it (AC-9.1)" do
    host = created.session
    host.post "/games/#{id}/host/seats/france/phases/1/step-in"
    by_account = sign_in_session(ann).first
    by_account.get "/games/#{id}"

    expect(page(by_account).css(".banner--warning").text).to include("The host entered your orders")
  end

  it "does not end a step-in when the seat is claimed, because the seat did not become held (AC-9.2)" do
    host = created.session
    host.post "/games/#{id}/host/seats/france/phases/1/step-in"
    claimer = open_session.tap { |phone| sign_in_session(ann, session: phone) }
    claimer.cookies["seat_#{id}"] = signed_cookie_value("seat_#{id}", france_and_token.last)
    france.update_columns(account_id: nil) # the setup claim, so this phone claims it now
    claimer.post "/games/#{id}/seat/claim"
    expect(france.reload.account_id).to eq(ann.id)

    host.get "/games/#{id}/host/seats/france/phases/1/orders"
    expect(host.response).to have_http_status(:ok)
  end
end

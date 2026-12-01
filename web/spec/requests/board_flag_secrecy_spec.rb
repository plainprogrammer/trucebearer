require "rails_helper"
require_relative "../support/secrecy_routes"

# Spec 049 Story 7 (D12): the flag routes are classified, a flag sends nothing over the cable, and the note reaches only the two pages it
# may. The seat page's section is the same whatever a seat has ordered (spec 049 AC-1.7, in board_check_spec.rb).
RSpec.describe "Board flags and secrecy", type: :request do
  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france_and_token) { game.take_seat!("france") }
  let!(:england_and_token) { game.take_seat!("england") }
  let(:host) { created.session }
  let(:france) { phone(france_and_token.last) }
  let(:england) { phone(england_and_token.last) }
  let(:note) { "zz-flag-note-zz" }

  def phone(token) = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: token } }

  it "classifies both routes as showing no order (AC-7.1)" do
    %w[POST\ /games/:public_id/phases/:number/board-flag POST\ /games/:public_id/host/phases/:number/board-flags/:id/dismiss].each do |key|
      expect(SecrecyRoutes::APP.fetch(key)).to include(shows: :none, revealed: :none)
    end
  end

  it "sends nothing over the cable for a flag or a dismissal (AC-7.2)" do
    expect(Turbo::StreamsChannel).not_to receive(:broadcast_stream_to)

    france.post "/games/#{id}/phases/1/board-flag", params: { flag: { note: note } }
    host.post "/games/#{id}/host/phases/1/board-flags/#{BoardFlag.sole.id}/dismiss"
  end

  it "does not change the status snapshot or the results refresh by a flag (AC-7.2)" do
    status = game.seat_status_message
    refresh = game.results_refresh_message

    france.post "/games/#{id}/phases/1/board-flag", params: { flag: { note: note } }

    expect(game.reload.seat_status_message).to eq(status)
    expect(game.results_refresh_message).to eq(refresh)
  end

  it "puts the note only on the host page, the host's reveal screen and the flagging seat's own page (D9, spec 171)" do
    france.post "/games/#{id}/phases/1/board-flag", params: { flag: { note: note } }
    game.phases.find_by(number: 1) # the open phase

    { "the host page" => [ host, "/games/#{id}/host", true ], "France's page" => [ france, "/games/#{id}", true ],
      "England's page" => [ england, "/games/#{id}", false ], "England's order screen" => [ england, "/games/#{id}/phases/1/orders", false ],
      "France's order screen" => [ france, "/games/#{id}/phases/1/orders", false ], "the reveal page" => [ host, "/games/#{id}/host/phases/1/reveal", true ],
      "the position editor" => [ host, "/games/#{id}/host/phases/1/position", false ] }.each do |label, (session, path, shown)|
      session.get path
      expect(session.response.body.include?(note)).to eq(shown), label
    end
  end
end

require "rails_helper"

# Spec 121: an optional name for a game, from the create form to the host page.
RSpec.describe "Naming a game", type: :request do
  # The passphrase variable must be set, or `GamesController` answers 403 (spec 021 AC-1.6).
  around { |example| with_passphrase { example.run } }

  def post_game(name:, power: "england", passphrase: GameFlow::PASSPHRASE, session: open_session)
    session.post "/games", params: { passphrase: passphrase, power: power, name: name }
    session
  end

  it "stores the name and shows it on the host page (AC-1.1)" do
    session = post_game(name: "Friday group")
    expect(Game.count).to eq(1)
    expect(Game.last.name).to eq("Friday group")

    session.follow_redirect!
    expect(session.response).to have_http_status(:ok)
    expect(Nokogiri::HTML5(session.response.body).at_css("main p[data-game-name] strong").text).to eq("Friday group")
  end
end

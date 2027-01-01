require "rails_helper"

# A game whose host deleted their account has no host, for good (docs/behavior/access.md, "Deleting an account"): every
# host route is the stranger page to everyone, and its other pages still work.
RSpec.describe "A game with no host", type: :request do
  let(:ann) { make_account(email: "ann@example.org") }
  # Made before accounts and claimed since, so an old host cookie and an old host link exist for it.
  let(:legacy) { legacy_game }
  let(:game) { legacy.game }
  let(:id) { game.public_id }
  let(:france_taken) { game.take_seat!("france") }
  let(:ending) { :retired }

  before do
    Game.claim!(game, ann, legacy.host_token)
    france_taken
    game.current_phase.reveal!
    ending == :drawn ? game.declare_draw!(1) : game.retire!
    AccountDeletion.run!(ann)
    game.reload
  end

  def page(session) = Nokogiri::HTML5(session.response.body)

  def france_phone = open_session.tap { |phone| phone.get "/games/#{id}/seat-link", params: { token: france_taken.last } }

  def viewers
    { "a stranger" => open_session, "a seat" => france_phone, "another account" => sign_in_session(make_account(email: unique_email)).first,
      "an admin" => sign_in_session(make_account(email: unique_email, admin: true)).first, "the old host cookie" => legacy_cookie_session(legacy),
      "the old host cookie, signed in" => sign_in_session(make_account(email: unique_email), session: legacy_cookie_session(legacy)).first }
  end

  # Every route of the app's table under the host pages, as [verb, path].
  def host_routes
    values = { "public_id" => id, "power" => "england", "number" => "1", "id" => "1", "province" => "lon" }
    SecrecyRoutes::APP.keys.filter_map do |key|
      verb, pattern = key.split(" ", 2)
      next unless pattern.match?(%r{\A/games/:public_id/host(/|\z)})

      [ verb.downcase.to_sym, pattern.gsub(/:(\w+)/) { values.fetch(Regexp.last_match(1)) } ]
    end
  end

  def stored = [ game.reload.attributes, Seat.order(:id).map(&:attributes), Phase.order(:id).map(&:attributes), [ StepIn, Reissue, Draw, Reopening, Handover ].map(&:count) ]

  it "has no host and can't be claimed" do
    expect(game.host_account_id).to be_nil
    expect(game.claimable?).to be(false)
  end

  it "gives the old host link nothing, by its token or by the cookie" do
    viewers.each do |name, session|
      Rails.cache.clear
      session.get "/games/#{id}/host-link", params: { token: legacy.host_token }
      expect(session.response.status).to eq(404), name
      session.post "/games/#{id}/host-link", params: { token: legacy.host_token }
      expect(session.response.status).to eq(404), name
      session.get "/games/#{id}/host-link"
      expect(session.response.status).to eq(404), name
    end

    expect(game.reload.host_account_id).to be_nil
  end

  shared_examples "a game left without a host" do
    it "answers every host route with the stranger page and writes nothing" do
      expect(host_routes.size).to be > 25
      before = stored

      viewers.each do |name, session|
        Rails.cache.clear
        host_routes.each do |verb, path|
          session.public_send(verb, path)
          expect(session.response.status).to eq(404), "#{name}: #{verb} #{path} answered #{session.response.status}"
        end
      end

      expect(stored).to eq(before)
    end

    it "still shows a seat its page, the history, the results and the board, with no host control" do
      phone = france_phone
      [ "/games/#{id}", "/games/#{id}/history", "/games/#{id}/phases/1/results", "/games/#{id}/board" ].each do |path|
        phone.get path

        expect(phone.response).to have_http_status(:ok), path
        expect(page(phone).css("a[href^='/games/#{id}/host'], form[action^='/games/#{id}/host'], .host-section")).to be_empty, path
      end
    end
  end

  it_behaves_like "a game left without a host"

  context "that ended in a draw and was never retired" do
    let(:ending) { :drawn }

    it_behaves_like "a game left without a host"
  end
end

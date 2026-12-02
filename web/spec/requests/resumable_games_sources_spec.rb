require "rails_helper"

# Spec 043 AC-6.8, D6: the home list is built from the names in ResumableGames::SOURCES, so a source is one more name. The claimed seats
# are the third source (spec 181); the spec adds a fourth, test-only one the same way: a private method on the controller, named in the list.
RSpec.describe "The sources of the resumable games", type: :request do
  # What the extra source answers in the example that sets it: rows of [game, host, seat], as every source answers. The module that
  # defines the source is prepended once; it is only called while an example has stubbed the list of names.
  extra_rows = []
  extra_source = Module.new do
    define_method(:extra_games) { extra_rows }
    private :extra_games
  end

  before(:all) { HomeController.prepend(extra_source) }

  before do
    extra_rows.clear
    stub_const("ResumableGames::SOURCES", ResumableGames::SOURCES + [ :extra_games ])
  end

  after { extra_rows.clear }

  def hrefs(phone) = Nokogiri::HTML5(phone.response.body).css("a.game-card").map { |card| card["href"] }

  it "names the cookie, account and claimed-seat sources, and the extra one is last" do
    expect(ResumableGames::SOURCES).to eq(%i[cookie_games account_games claimed_games extra_games])
  end

  it "merges the entries of a second source with the others, newest first and one card per game" do
    ann = make_account
    oldest = Game.start!(host: make_account(email: unique_email), power: "england").game
    middle = Game.start!(host: ann, power: "france").game
    newest = Game.start!(host: make_account(email: unique_email), power: "germany").game
    seated = Game.start!(host: make_account(email: unique_email), power: "italy")
    oldest.update_columns(created_at: 3.days.ago)
    middle.update_columns(created_at: 2.days.ago)
    newest.update_columns(created_at: 1.day.ago)
    seated.game.update_columns(created_at: 4.days.ago)
    extra_rows.push([ oldest, false, nil ], [ newest, false, nil ], [ middle, false, nil ]) # middle is the account's own game too

    phone, = sign_in_session(ann)
    phone.get "/games/#{seated.game.public_id}/seat-link", params: { token: seated.seat_token }
    phone.get "/"

    expect(hrefs(phone)).to eq([ "/games/#{newest.public_id}", "/games/#{middle.public_id}/host", "/games/#{oldest.public_id}", "/games/#{seated.game.public_id}" ])
  end

  it "reads only the signed-in account in the account source, never another account's games" do
    ann = make_account
    bob = make_account(email: unique_email)
    mine = Game.start!(host: ann, power: "england").game
    Game.start!(host: bob, power: "france")

    ann_phone, = sign_in_session(ann)
    ann_phone.get "/"
    expect(hrefs(ann_phone)).to eq([ "/games/#{mine.public_id}/host" ])

    signed_out = open_session
    signed_out.get "/"
    expect(hrefs(signed_out)).to be_empty
  end
end

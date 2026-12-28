require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Over HTTP: the host's confirmation and the retirement, and who may reach them (docs/behavior/phase-lifecycle.md, "Retiring a game").
RSpec.describe "Retiring a game by the host", type: :request do
  include RulesHelpers
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france_phone) { open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france_and_token.last } } }
  let(:path) { "/games/#{id}/host/retire" }
  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }

  def page(session = host) = Nokogiri::HTML5(session.response.body)

  def stranger_page?(response) = response.status == 404 && response.body.include?("We can't find that page.")

  def reveal_first! = game.open_phase.reveal!

  def offered? = page.at_css(".host-section a[href='#{path}']")&.text&.strip == "Retire this game"

  def said = page.css(".confirm__body p").map { |paragraph| paragraph.text.squish }

  {
    "never revealed" => -> { },
    "open after a reveal" => -> { reveal_first! },
    "open on a reopened phase" => -> { reveal_first!; game.reopen_latest!(1) },
    "won" => -> { reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :england ] }) },
    "drawn" => -> { reveal_first!; game.declare_draw!(1) }
  }.each do |stage, arrange|
    it "is offered on the host page of a game that is #{stage}" do
      instance_exec(&arrange)

      host.get "/games/#{id}/host"

      expect(offered?).to be(true)
    end
  end

  it "is not offered once the game is retired" do
    game.retire!

    host.get "/games/#{id}/host"

    expect(page.at_css("a[href='#{path}']")).to be_nil
  end

  describe "the confirmation" do
    it "says what retiring does, for a game in play, and is kept by no cache" do
      reveal_first!
      before = game.reload.attributes

      host.get path

      expect(page.at_css("h1").text).to eq("Retire this game")
      expect(said).to eq([ "Retiring ends the game for everyone, with no winner and no draw.",
                           "It leaves Your games on every phone. Nothing is deleted: the results and the history stay.",
                           "Fall 1901 · Movement will never be revealed. Its orders are never shown to anyone.",
                           "Joining closes, and the join code stops working.",
                           "Every phone is told. This can't be undone." ])
      expect(page.at_css(".confirm__actions .button--danger").text).to eq("Retire the game")
      expect(page.at_css(".confirm__actions a").then { |back| [ back.text, back["href"] ] }).to eq([ "Back", "/games/#{id}/host" ])
      expect(host.response.headers["Cache-Control"]).to eq("no-store")
      expect(page.at_css("meta[name=turbo-cache-control][content=no-cache]")).to be_present
      expect(game.reload.attributes).to eq(before)
    end

    it "says that a finished game keeps how it ended, and leaves out what no longer applies" do
      reveal_first!
      game.declare_draw!(1)
      game.close_joining!

      host.get path

      expect(said).to eq([ "The game is already over, and how it ended stays.",
                           "It leaves Your games on every phone. Nothing is deleted: the results and the history stay.",
                           "Every phone is told. This can't be undone." ])
    end

    it "shows no order, count or power" do
      game.seats.find_by(power: "england").save_orders!(game.open_phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)

      host.get path

      text = page.at_css("main").text
      expect(text).not_to match(/England|France|Submitted|London|LON|\b\d+ (of|orders?)\b/)
    end
  end

  describe "the post" do
    it "retires the game and lands on the host page with no banner" do
      host.post path

      expect(host.response).to have_http_status(:see_other)
      expect(host.response.location).to eq("http://www.example.com/games/#{id}/host")
      expect(host.flash[:banner]).to be_nil
      expect(game.reload).to be_retired
    end

    it "writes nothing the second time, and a GET is the same answer" do
      host.post path
      before = game.reload.attributes

      %i[post get].each do |verb|
        host.public_send(verb, path)
        expect(host.response).to have_http_status(:see_other), verb.to_s
        expect(host.response.location).to eq("http://www.example.com/games/#{id}/host")
        expect(host.flash[:banner]).to be_nil
      end
      expect(game.reload.attributes).to eq(before)
    end

    it "is the stranger response to everyone but the host, and writes nothing" do
      viewers = {
        "a seat" => france_phone,
        "another account" => sign_in_session(make_account(email: unique_email)).first,
        "a signed-out browser" => open_session
      }

      viewers.each do |name, session|
        %i[get post].each do |verb|
          session.public_send(verb, path)
          expect(stranger_page?(session.response)).to be(true), "#{name} #{verb}"
        end
      end
      expect(game.reload).not_to be_retired
    end

    it "is the stranger response to a legacy host cookie and for an unknown game" do
      legacy = legacy_game
      cookie_phone = legacy_cookie_session(legacy)

      %i[get post].each do |verb|
        cookie_phone.public_send(verb, "/games/#{legacy.game.public_id}/host/retire")
        expect(stranger_page?(cookie_phone.response)).to be(true), "legacy #{verb}"
        host.public_send(verb, "/games/#{GameFlow::MISSING_ID}/host/retire")
        expect(stranger_page?(host.response)).to be(true), "unknown #{verb}"
      end
      expect(legacy.game.reload).not_to be_retired
    end
  end
end

require "rails_helper"
require_relative "../support/results_fixtures"

# Spec 171 Story 3: a Dismiss pressed on the reveal screen returns to the reveal screen. `return_to` is a switch with one honored value.
RSpec.describe "Dismissing a flag from the reveal screen", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france_and_token) { game.take_seat!("france") }
  let!(:england_and_token) { game.take_seat!("england") }
  let(:host) { created.session }
  let(:france) { phone(france_and_token.last) }
  let(:england) { phone(england_and_token.last) }

  def phone(token) = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: token } }
  def reveal_path(number = 1) = "/games/#{id}/host/phases/#{number}/reveal"
  def page(session = host) = Nokogiri::HTML5(session.response.body)
  def blocks = page.css(".drift-flag")
  def flag_for(session, note = nil) = session.post("/games/#{id}/phases/1/board-flag", params: { flag: { note: note } })
  def dismiss_path(flag, number = 1) = "/games/#{id}/host/phases/#{number}/board-flags/#{flag.id}/dismiss"
  def banner_texts(session = host) = page(session).css(".banner").map { |banner| banner.text.squish }
  def flag_of(power) = BoardFlag.joins(:seat).find_by!(seats: { power: power })
  def open_flag = BoardFlag.where(cleared_at: nil).order(:id).last
  def back_to(path) = expect(URI(host.response.location).then { |uri| [ uri.path, uri.query ] }).to eq([ path, nil ])

  it "puts the form field on the reveal screen's Dismiss and nowhere else (AC-1.1, AC-3.6)" do
    flag_for(france)

    host.get reveal_path
    expect(blocks.sole.at_css("form input[name=return_to]")["value"]).to eq("reveal")

    host.get "/games/#{id}/host"
    expect(blocks.sole.css("input[name=return_to]")).to be_empty
    host.get "/styleguide"
    expect(page.css(".drift-flag input[name=return_to]")).to be_empty
  end

  it "returns to the reveal screen with the banner and the other flag's block only (AC-3.1)" do
    flag_for(france)
    flag_for(england)

    host.post dismiss_path(flag_of("france")), params: { return_to: "reveal" }

    expect(host.response).to have_http_status(:see_other)
    back_to(reveal_path)
    expect(flag_of("france")).to have_attributes(cleared_by: "dismissed")
    host.follow_redirect!
    expect(banner_texts.join).to include("Dismissed France's flag. The board is unchanged.")
    expect(blocks.map { |block| block.at_css(".banner").text.squish[/\AWarning: (\w+)/, 1] }).to eq(%w[England])
  end

  it "leaves no section when the last flag is dismissed from the reveal screen (AC-3.2)" do
    flag_for(france, "Check Brest")

    host.post dismiss_path(BoardFlag.sole), params: { return_to: "reveal" }
    host.follow_redirect!

    expect(page.css(".confirm__body h2")).to be_empty
    expect(blocks).to be_empty
    expect(host.response.body).not_to include("Check Brest")
  end

  it "goes to the host page for any other return_to, and leaves nothing of it in the redirect (AC-3.3)" do
    [ nil, "", "host", "https://evil.example/", "//evil.example", "/games/x", "reveal ", "Reveal", [ "reveal" ], { "a" => "reveal" } ].each do |value|
      flag_for(france)
      flag = open_flag

      host.post dismiss_path(flag), params: (value.nil? ? {} : { return_to: value })

      expect(host.response).to have_http_status(:see_other), value.inspect
      back_to("/games/#{id}/host")
      expect(flag.reload.cleared_by).to eq("dismissed"), value.inspect
    end
  end

  it "answers a flag already ended from the reveal screen, writing nothing (AC-3.4)" do
    flag_for(france)
    flag = BoardFlag.sole
    flag.end!("edit", Time.current)

    host.post dismiss_path(flag), params: { return_to: "reveal" }

    back_to(reveal_path)
    host.follow_redirect!
    expect(banner_texts.join).to include("That flag was already cleared.")
    expect(flag.reload.cleared_by).to eq("edit")
  end

  it "answers a revealed phase, a removed phase and an over game as spec 049 does, whatever return_to says (AC-3.5)" do
    flag_for(france)
    flag = BoardFlag.sole

    allow_any_instance_of(Game).to receive(:dismiss_board_flag!).and_raise(Phase::Gone) # rubocop:disable RSpec/AnyInstance
    host.post dismiss_path(flag), params: { return_to: "reveal" }
    back_to("/games/#{id}/host")
    host.follow_redirect!
    expect(banner_texts.join).to include("That phase was taken back.")
    allow_any_instance_of(Game).to receive(:dismiss_board_flag!).and_call_original # rubocop:disable RSpec/AnyInstance

    game.current_phase.reveal!
    host.post dismiss_path(flag), params: { return_to: "reveal" }
    back_to("/games/#{id}/host")
    host.follow_redirect!
    expect(banner_texts.join).to include("That phase was already revealed.")
    expect(flag.reload.cleared_at).to be_nil

    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
    host.post dismiss_path(flag, 2), params: { return_to: "reveal" }
    expect(host.response).to have_http_status(:see_other)
    back_to("/games/#{id}/host")
    host.follow_redirect!
    expect(banner_texts.join).not_to match(/flag|phase was/i)
    expect(flag.reload.cleared_at).to be_nil
  end

  it "is the stranger response for a seat, a stranger, another game's host, a bad id and a later number, writing nothing (AC-3.5)" do
    flag_for(france)
    flag = BoardFlag.sole
    other = create_game(power: "italy")

    [ france, england, open_session, other.session ].each do |session|
      session.post dismiss_path(flag), params: { return_to: "reveal" }
      expect(session.response).to have_http_status(:not_found)
    end
    host.post "/games/#{id}/host/phases/1/board-flags/abc/dismiss", params: { return_to: "reveal" }
    expect(host.response).to have_http_status(:not_found)
    host.post dismiss_path(flag, 99), params: { return_to: "reveal" }
    expect(host.response).to have_http_status(:not_found)
    expect(flag.reload.cleared_at).to be_nil
  end

  it "keeps the host page's own Dismiss as spec 049 gives it (AC-3.6)" do
    flag_for(france)

    host.post dismiss_path(BoardFlag.sole)

    expect(host.response).to have_http_status(:see_other)
    back_to("/games/#{id}/host")
    host.follow_redirect!
    expect(banner_texts.join).to include("Dismissed France's flag. The board is unchanged.")
  end
end

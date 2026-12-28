require "rails_helper"

# The admin sees every game, and of each only what its own host sees (docs/behavior/secrecy.md, "Order secrecy").
RSpec.describe "The admin's list of games", type: :request do
  let(:admin) { make_admin }
  let(:phone) { admin_phone(admin) }
  let(:host) { make_account(email: "host@example.org", name: "Zelda Displayname") }

  def body = phone.response.body
  def page = Nokogiri::HTML5(phone.response.body)
  def rows = page.css("main [data-admin-game]").map { |node| node.text.squish }

  def start(name: nil, at:)
    Game.start!(power: "england", host: host, name: name).game.tap { |game| game.update_columns(created_at: at) }
  end

  it "lists every game newest first with its host, date, phase and state" do
    start(at: Time.utc(2026, 11, 1, 12))
    drawn = start(name: "Friday group", at: Time.utc(2026, 11, 2, 12))
    drawn.current_phase.reveal!
    drawn.declare_draw!(1)
    unclaimed = start(name: "Old playtest", at: Time.utc(2026, 11, 3, 12))
    unclaimed.update_columns(host_account_id: nil, host_token_digest: Token.digest("x"))

    phone.get "/admin/games"

    expect(page.at_css("main h1").text).to eq("Games")
    expect(rows).to eq([
      "Old playtest Host: No host yet. Created 3 Nov 2026. Spring 1901 · Movement. Open.",
      "Friday group Host: host@example.org. Created 2 Nov 2026. Spring 1901 · Movement. Over.",
      "Started 1 Nov 2026 Host: host@example.org. Created 1 Nov 2026. Spring 1901 · Movement. Open."
    ])
  end

  it "reads Retired for a game its host retired" do
    game = start(name: "Friday group", at: Time.utc(2026, 11, 2, 12))
    game.retire!

    phone.get "/admin/games"

    expect(rows).to eq([ "Friday group Host: host@example.org. Created 2 Nov 2026. Spring 1901 · Movement. Retired." ])
  end

  it "says when there is none" do
    phone.get "/admin/games"

    expect(body).to include("No games yet.")
  end

  it "shows no display name, join code, public id, seat or order on any admin page" do
    admin.update!(name: "Quentin Adminname")
    game = start(name: "Friday group", at: Time.current)
    france, token = game.take_seat!("france")
    player = make_account(email: "player@example.org", name: "Pat Playername")
    france.update!(account_id: player.id)
    france.save_orders!(game.current_phase, {}, submit: true)
    Invitation.make!(sent_by: admin, email: "bob@example.org")

    [ "/admin", "/admin/invitations", "/admin/hosts", "/admin/games" ].each do |path|
      phone.get path
      expect(phone.response).to have_http_status(:ok), path
      [ "Zelda", "Quentin", "Pat Playername", "player@example.org", game.join_code, game.public_id, token, "France", "Submitted" ].each do |secret|
        expect(page.at_css("main").to_html).not_to include(secret), "#{path} shows #{secret}"
      end
    end
  end

  it "asks the same number of queries for one game, host and invitation as for many" do
    paths = [ "/admin/invitations", "/admin/hosts", "/admin/games" ]
    start(at: Time.current)
    used, = Invitation.make!(sent_by: admin, email: "first@example.org")
    used.accept!(make_account(email: "first@example.org"))
    phone
    one = paths.map { |path| queries_during { phone.get path } }

    4.times do |n|
      other = make_account(email: "other#{n}@example.org")
      Game.start!(power: "england", host: other)
      start(at: Time.current)
      row, = Invitation.make!(sent_by: make_admin(email: "admin#{n}@example.org"))
      row.accept!(make_account(email: "used#{n}@example.org"))
    end
    many = paths.map { |path| queries_during { phone.get path } }

    expect(many).to eq(one)
  end
end

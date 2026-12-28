require "rails_helper"

RSpec.describe "The admin's list of hosts", type: :request do
  let(:admin) { make_admin }
  let(:phone) { admin_phone(admin) }

  def body = phone.response.body
  def page = Nokogiri::HTML5(phone.response.body)
  def rows = page.css("main [data-host]")
  def row_of(account) = page.at_css("main [data-host='#{account.id}']")
  def game_for(account, power: "england", name: nil) = Game.start!(power: power, host: account, name: name).game

  def account(address, **attributes) = make_account(email: address, **attributes)

  def remove_link(account) = row_of(account).at_css("a[href='/admin/hosts/#{account.id}/remove']")

  it "lists only accounts with host right, by address, with how each got it and its games" do
    invited = account("bea@example.org", host_invited_at: Time.utc(2026, 12, 1, 12))
    had = account("cal@example.org", hosted_a_game: true)
    hosting = account("dee@example.org")
    player = account("eve@example.org")
    game = game_for(hosting, name: "Friday group")
    game.take_seat!("france").first.update!(account_id: player.id)

    phone.get "/admin/hosts"

    expect(page.at_css("main h1").text).to eq("Hosts")
    expect(rows.map { |row| row["data-host"].to_i }).to eq([ admin, invited, had, hosting ].map(&:id))
    expect(row_of(admin).text.squish).to include("admin@example.org").and include("Admin")
    expect(row_of(invited).text.squish).to include("Invited 1 Dec 2026")
    expect(row_of(had).text.squish).to include("Has hosted")
    expect(row_of(hosting).text.squish).to include("Has hosted").and include("Friday group. Spring 1901 · Movement. Open.")
    expect(body).not_to include("eve@example.org")
  end

  it "names a game with no name by its start date" do
    host = account("dee@example.org")
    game = game_for(host)
    game.update_columns(created_at: Time.utc(2026, 11, 5, 12))

    phone.get "/admin/hosts"

    expect(row_of(host).text.squish).to include("Started 5 Nov 2026.")
  end

  it "reads Retired for a retired game, which still counts as hosted" do
    host = account("dee@example.org", host_invited_at: Time.current)
    game_for(host, name: "Friday group").retire!

    phone.get "/admin/hosts"

    expect(row_of(host).text.squish).to include("Friday group. Spring 1901 · Movement. Retired.")
    expect(remove_link(host)).to be_nil
    expect(host.reload.host_right?).to be(true)
    expect(Account.remove_host_right(host.id)).to be(false)
  end

  it "offers Remove host right only where it can work" do
    invited = account("bea@example.org", host_invited_at: Time.current)
    had = account("cal@example.org", host_invited_at: Time.current, hosted_a_game: true)
    hosting = account("dee@example.org", host_invited_at: Time.current)
    game_for(hosting)
    boss = account("fay@example.org", admin: true, host_invited_at: Time.current)

    phone.get "/admin/hosts"

    expect(remove_link(invited).text.strip).to eq("Remove host right")
    [ had, hosting, boss, admin ].each { |other| expect(remove_link(other)).to be_nil, other.email }
  end

  it "asks first, then removes it, and the account can no longer create on an invite-only instance" do
    invited = account("bea@example.org", host_invited_at: Time.current)

    phone.get "/admin/hosts/#{invited.id}/remove"
    expect(page.at_css("main h1").text).to eq("Remove host right?")
    expect(body).to include("bea@example.org will not be able to create games on an invite-only server. You can invite them again.")
    expect(invited.reload.host_invited_at).to be_present

    phone.delete "/admin/hosts/#{invited.id}"
    expect(redirect_path(phone)).to eq("/admin/hosts")
    expect(invited.reload.host_right?).to be(false)
  end

  it "says why when the account has hosted since, and writes nothing" do
    invited = account("bea@example.org", host_invited_at: Time.current)
    game_for(invited)

    [ -> { phone.get "/admin/hosts/#{invited.id}/remove" }, -> { phone.delete "/admin/hosts/#{invited.id}" } ].each do |request|
      expect { request.call }.not_to(change { invited.reload.host_invited_at })
      expect(redirect_path(phone)).to eq("/admin/hosts")
      phone.follow_redirect!
      expect(body).to include("bea@example.org keeps host right: only an invited account that has never hosted can lose it.")
    end
  end

  it "answers an account that does not exist with the stranger response" do
    [ "999999", "abc" ].each do |id|
      phone.get "/admin/hosts/#{id}/remove"
      expect(phone.response).to have_http_status(:not_found), id
      phone.delete "/admin/hosts/#{id}"
      expect(phone.response).to have_http_status(:not_found), id
    end
  end

  it "links the hosts and the games from the admin page" do
    phone.get "/admin"

    expect(page.css("main a.list__row").map { |a| [ a.text.strip, a["href"] ] })
      .to eq([ [ "Invitations", "/admin/invitations" ], [ "Hosts", "/admin/hosts" ], [ "Games", "/admin/games" ] ])
  end
end

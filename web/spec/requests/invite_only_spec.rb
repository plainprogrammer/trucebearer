require "rails_helper"

# Creating a game on an invite-only instance (web/README.md, "Admins and invitations").
RSpec.describe "Invite-only game creation", type: :request do
  around do |example|
    saved = ENV[InviteOnly::VARIABLE]
    ENV[InviteOnly::VARIABLE] = "true"
    example.run
  ensure
    ENV[InviteOnly::VARIABLE] = saved
  end

  let(:account) { make_account }
  let(:phone) { sign_in_session(account).first }
  let(:refusal) { "Creating games is by invitation" }

  it "refuses a new game without host right, whatever the post holds" do
    phone.get "/games/new"
    expect(phone.response).to have_http_status(:forbidden)
    expect(phone.response.body).to include(refusal)
      .and include("Your account can't create games on this server yet. Ask the person who runs it for an invitation. You can still join a game and play.")
      .and include("Join a game")

    [ { power: "england" }, { power: "nobody" }, {} ].each do |params|
      expect { phone.post "/games", params: params }.not_to change { [ Game.count, Seat.count ] }
      expect(phone.response).to have_http_status(:forbidden)
      expect(phone.response.body).to include(refusal)
      expect(cookie_lines(phone.response).grep(/\A(?:host|seat)_/)).to be_empty
    end
  end

  it "creates for each ground of host right" do
    grounds = [ { admin: true }, { host_invited_at: Time.current }, { hosted_a_game: true } ]
    grounds.each_with_index do |ground, index|
      session = sign_in_session(make_account(email: "g#{index}@example.org", **ground)).first
      expect { session.post "/games", params: { power: "england" } }.to change(Game, :count).by(1)
    end

    host = make_account(email: "host@example.org")
    Game.start!(power: "france", host: host)
    expect { sign_in_session(host).first.post "/games", params: { power: "england" } }.to change(Game, :count).by(1)
  end

  it "creates for anyone with invite-only off" do
    ENV.delete(InviteOnly::VARIABLE)

    expect { phone.post "/games", params: { power: "england" } }.to change(Game, :count).by(1)
  end

  it "sends a signed-out browser to sign in, not to the refusal" do
    get "/games/new"

    expect(response).to redirect_to("/sign-in")
  end

  it "warns in the log only when no account is an admin" do
    expect(Rails.logger).to receive(:warn).with(/no account is an admin.*admins:add/)
    phone.get "/games/new"

    make_account(email: "admin@example.org", admin: true)
    expect(Rails.logger).not_to receive(:warn)
    phone.get "/games/new"
  end

  describe "the home page" do
    it "says creating is by invitation to a signed-in account without the right" do
      phone.get "/"

      expect(phone.response.body).to include("Creating games on this server is by invitation.")
        .and include("You have no games yet. Join one with a code.")
      expect(phone.response.body).not_to include("Create a game")
    end

    it "is as before for a signed-out browser and for an account with the right" do
      get "/"
      expect(response.body).to include("Sign in to host a game")
      expect(response.body).not_to include("by invitation")

      account.update!(host_invited_at: Time.current)
      phone.get "/"
      expect(phone.response.body).to include("Create a game").and include("You have no games yet. Create one, or join one with a code.")
    end
  end

  it "asks no right of joining" do
    game = Game.start!(power: "england", host: make_account(email: "host@example.org")).game

    expect { post "/join/#{game.join_code}/seat", params: { power: "france" } }.to change(Seat, :count).by(1)
  end

  it "lets an account without the right order, claim its seat and claim a playtest game" do
    game = Game.start!(power: "england", host: make_account(email: "host@example.org")).game
    phone.post "/join/#{game.join_code}/seat", params: { power: "france" }

    phone.put "/games/#{game.public_id}/phases/1/orders", params: { submit: "1" }
    expect(phone.response).to have_http_status(:see_other)
    expect(Submission.where(seat: game.seats.find_by(power: "france")).count).to eq(1)

    phone.post "/games/#{game.public_id}/seat/claim"
    expect(game.seats.find_by(power: "france").account_id).to eq(account.id)

    legacy = legacy_game
    phone.post "/games/#{legacy.game.public_id}/host-link", params: { token: legacy.host_token }
    expect(legacy.game.reload.host_account).to eq(account)
  end

  it "costs the home page at most two more queries than an open instance" do
    phone
    held = queries_during { phone.get "/" }
    ENV[InviteOnly::VARIABLE] = nil
    open = queries_during { phone.get "/" }

    expect(held - open).to be_between(0, 2)
  end

  it "has no passphrase field and ignores one that is posted" do
    account.update!(host_invited_at: Time.current)

    phone.get "/games/new"
    expect(phone.response.body).not_to match(/passphrase/i)
    expect { phone.post "/games", params: { power: "england", passphrase: "anything" } }.to change(Game, :count).by(1)
  end

  # The passphrase is gone from everything that runs or describes the app; only the change log keeps its history.
  it "names the old passphrase setting nowhere but in the change log" do
    name = "TRUCEBEARER_" + "PASSPHRASE"
    files = `git ls-files --cached --others --exclude-standard`.split("\n") - [ "CHANGELOG.md" ]

    expect(files.select { |path| File.file?(path) && File.binread(path).include?(name) }).to be_empty
  end

  it "stops the boot on a value it does not know" do
    ENV[InviteOnly::VARIABLE] = "ture"

    expect { load Rails.root.join("config/initializers/invite_only.rb") }.to raise_error(ArgumentError, /TRUCEBEARER_INVITE_ONLY/)
  end
end

require "rails_helper"

RSpec.describe "Forgery protection", type: :request do
  around do |example|
    with_passphrase do
      original = ActionController::Base.allow_forgery_protection
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = original
    end
  end

  # Games are made with the check off, as the helper posts the form without a token; the check goes on for the attempt.
  let!(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }

  def state
    [ Game.count, Seat.count, game.reload.joining_closed_at, Seat.order(:id).pluck(:token_digest), Seat.order(:id).pluck(:account_id),
      Phase.count, game.current_phase.revealed_at, SavedOrder.count, Submission.count, StepIn.count, Reissue.count ]
  end

  # Posts without a token on a phone that holds every cookie the host has, and says what became of it.
  def post_without_token(path, verb: :post, **params)
    ActionController::Base.allow_forgery_protection = true
    before = state
    refused = begin
      created.session.public_send(verb, path, params: params)
      created.session.response.status == 422
    rescue ActionController::InvalidAuthenticityToken
      true
    end
    expect(refused).to be(true)
    expect(state).to eq(before)
  end

  it "refuses a new game without a token (AC-11.1)" do
    post_without_token "/games", passphrase: GameFlow::PASSPHRASE, power: "france"
  end

  it "refuses a code lookup without a token (AC-11.1)" do
    post_without_token "/join", code: game.join_code
  end

  it "refuses taking a power without a token (AC-11.1)" do
    post_without_token "/join/#{game.join_code}/seat", power: "france"
  end

  it "refuses closing joining without a token (AC-11.1)" do
    post_without_token "/games/#{id}/host/close"
    expect(game.reload.joining_closed_at).to be_nil
  end

  it "refuses reissuing a seat without a token (AC-11.1)" do
    post_without_token "/games/#{id}/host/seats/england/reissue"
  end

  it "refuses claiming a seat without a token, from a signed-in holder (spec 044 Security)" do
    created.session.cookies["account_session"] = sign_in_session(make_account).first.cookies["account_session"]
    post_without_token "/games/#{id}/seat/claim"
    expect(game.seats.pluck(:account_id)).to all(be_nil)
  end

  it "refuses releasing a seat without a token, from the account that holds it (spec 044 Security)" do
    holder = make_account
    created.game.seats.first.claim_by(holder)
    created.session.cookies["account_session"] = sign_in_session(holder).first.cookies["account_session"]
    post_without_token "/account/seats/#{id}", verb: :delete
    expect(game.seats.first.reload.account_id).to eq(holder.id)
  end

  it "does accept the same posts with a token, so the check is really on" do
    ActionController::Base.allow_forgery_protection = true
    created.session.get "/games/#{id}/host/close"
    token = Nokogiri::HTML5(created.session.response.body).at_css("input[name=authenticity_token]")["value"]
    created.session.post "/games/#{id}/host/close", params: { authenticity_token: token }
    expect(created.session.response).to have_http_status(:redirect)
    expect(game.reload.joining_closed_at).not_to be_nil
  end

  it "refuses saving orders without a token (spec 022 NFR security)" do
    hold = JSON.generate({ "format" => 1, "type" => "hold", "power" => "england", "at" => "lon" })
    post_without_token "/games/#{id}/phases/1/orders", verb: :put, orders: { lon: hold }, submit: "1"
  end

  it "refuses a reveal without a token, and the phase stays open (spec 022 NFR security)" do
    post_without_token "/games/#{id}/host/phases/1/reveal"
    expect(game.current_phase.number).to eq(1)
  end

  describe "claiming a playtest game (spec 043 AC-3.7, AC-4.4)" do
    let(:legacy) { legacy_game }
    let(:link) { "/games/#{legacy.game.public_id}/host-link" }

    def claim_state = [ legacy.game.reload.host_account_id, legacy.game.host_token_digest, Game.count, Seat.count ]

    def refused?(phone, **params)
      phone.post link, params: params
      phone.response.status == 422
    rescue ActionController::InvalidAuthenticityToken
      true
    end

    def csrf_token(phone) = Nokogiri::HTML5(phone.response.body).at_css("meta[name=csrf-token]")["content"]

    it "refuses the claim of a signed-in browser without a token, and nothing is claimed" do
      ActionController::Base.allow_forgery_protection = true
      phone = sign_in_session(make_account(email: unique_email)).first
      before = claim_state

      expect(refused?(phone, token: legacy.host_token)).to be(true)
      expect(claim_state).to eq(before)
      expect(legacy.game).to be_claimable
    end

    it "refuses a signed-out post without a token, and stores no return path" do
      ActionController::Base.allow_forgery_protection = true
      phone = open_session
      before = claim_state

      expect(refused?(phone, token: legacy.host_token)).to be(true)
      expect(claim_state).to eq(before)
      expect(phone.cookies["sign_in_return"]).to be_nil
    end

    it "answers a signed-out post with a token by the sign-in redirect and claims nothing, and the same with a signed-in claim, so the check is really on" do
      ActionController::Base.allow_forgery_protection = true
      signed_out = open_session
      signed_out.get link, params: { token: legacy.host_token }
      signed_out.post link, params: { token: legacy.host_token, authenticity_token: csrf_token(signed_out) }
      expect(signed_out.response).to have_http_status(:see_other)
      expect(URI(signed_out.response.location).path).to eq("/sign-in")
      expect(legacy.game.reload).to be_claimable

      account = make_account(email: unique_email)
      phone = sign_in_session(account).first
      phone.get link, params: { token: legacy.host_token }
      phone.post link, params: { token: legacy.host_token, authenticity_token: Nokogiri::HTML5(phone.response.body).at_css("form input[name=authenticity_token]")["value"] }
      expect(legacy.game.reload.host_account_id).to eq(account.id)
    end
  end

  describe "stepping into a seat (spec 026 AC-8.7)" do
    before { game.take_seat!("france") }

    it "refuses the confirmation without a token, and records nothing" do
      post_without_token "/games/#{id}/host/seats/france/phases/1/step-in"
      expect(StepIn.count).to eq(0)
    end

    it "refuses Leave without a token, and the step-in stays in force" do
      created.session.post "/games/#{id}/host/seats/france/phases/1/step-in" # forgery protection is still off here
      post_without_token "/games/#{id}/host/seats/france/step-in", verb: :delete
      expect(created.session.cookies["step_in_#{id}"]).to be_present
      created.session.get "/games/#{id}/host/seats/france/phases/1/orders"
      expect(created.session.response).to have_http_status(:ok)
    end

    it "does record the confirmation with a token, so the refusal is not just a missing route" do
      ActionController::Base.allow_forgery_protection = true
      created.session.get "/games/#{id}/host/seats/france/phases/1/step-in"
      token = Nokogiri::HTML5(created.session.response.body).at_css(".confirm input[name=authenticity_token]")["value"]
      expect { created.session.post "/games/#{id}/host/seats/france/phases/1/step-in", params: { authenticity_token: token } }
        .to change(StepIn, :count).by(1)
    end

    it "refuses saving orders through a stepped-in URL without a token" do
      created.session.post "/games/#{id}/host/seats/france/phases/1/step-in" # forgery protection is still off here
      hold = JSON.generate({ "format" => 1, "type" => "hold", "power" => "france", "at" => "par" })
      post_without_token "/games/#{id}/host/seats/france/phases/1/orders", verb: :put, orders: { par: hold }
    end
  end
end

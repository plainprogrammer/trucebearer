require "rails_helper"

# Spec 043 D10, AC-8.3: guest play is as it was. A browser that is signed in and one that is not, holding the same guest cookies,
# are answered alike by the join page, a seat link, the order screen, the status and results subscription pages and the stranger page,
# and none of those answers, and no stream message, mentions accounts. The one exception is the claim offer on a seat page (spec 044
# D3, D16), which is left out of the comparison: the signed-in offer names the viewer's own email, the signed-out one says "sign in".
RSpec.describe "Guest play for a browser that is signed in or not", type: :request do
  let!(:started) { Game.start!(host: make_account(email: unique_email), power: "england") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") } # [seat, token]: the guest who plays

  # Two browsers holding the same seat cookie of France; the second is signed in as an account that has nothing to do with the game.
  def browsers
    signed_out = open_session
    signed_in, = sign_in_session(make_account(email: unique_email))
    [ signed_out, signed_in ]
  end

  def with_france_cookie(phone)
    phone.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france.last } }
  end

  # The answer of one path, with the per-session csrf token left out (it differs on every page of every session).
  def answer(phone, path, id: self.id)
    phone.get path
    status, body, headers, cookies = comparable(phone.response, id)
    body = Nokogiri::HTML5(body).tap { |page| page.css("section.callout").each(&:remove) }.to_html # the seat page's claim offer names the account (spec 044 D3, D16)
    [ status, body.gsub(/(name="csrf-token" content=")[^"]*/, '\1TOKEN'), headers, cookies ]
  end

  def expect_alike(path, **options)
    signed_out, signed_in = browsers.map { |phone| with_france_cookie(phone) }
    out = answer(signed_out, path, **options)
    inn = answer(signed_in, path, **options)

    expect(inn).to eq(out), path
    expect(out[1].gsub("ACCOUNT LINK", "")).not_to match(/account/i), "#{path} mentions accounts"
    out
  end

  it "answers the join page alike" do
    signed_out, signed_in = browsers
    expect(answer(signed_in, "/join/#{game.join_code}")).to eq(answer(signed_out, "/join/#{game.join_code}"))
    expect(answer(signed_out, "/join/#{game.join_code}")[1].gsub("ACCOUNT LINK", "")).not_to match(/account/i)
  end

  it "answers a seat link alike: the same redirect and the same cookie, and no mention of accounts" do
    signed_out, signed_in = browsers
    path = "/games/#{id}/seat-link?token=#{france.last}"
    out = answer(signed_out, path)
    inn = answer(signed_in, path)

    expect(inn).to eq(out)
    expect(out.first).to eq(302)
    expect(signed_out.response.location).to eq(signed_in.response.location)
    expect(signed_in.response.headers["Set-Cookie"].to_s).to include("seat_#{id}")
  end

  it "answers the order screen alike" do
    expect_alike("/games/#{id}/phases/1/orders")
  end

  it "answers the status subscription page alike, and its stream message mentions no account" do
    out = expect_alike("/games/#{id}")
    expect(out[1]).to include("turbo-cable-stream-source")

    france.first.save_orders!(game.current_phase, {}, submit: true)
    messages = ActionCable.server.pubsub.broadcasts("seat_status:#{id}")
    expect(messages).not_to be_empty
    expect(messages.join).not_to match(/account/i)
  end

  it "answers the results subscription page alike" do
    game.current_phase.reveal!
    out = expect_alike("/games/#{id}/phases/1/results")
    expect(out.first).to eq(200)
  end

  it "answers the stranger page alike, for a game that is there and one that is not" do
    other = Game.start!(host: make_account(email: unique_email), power: "england").game
    [ other.public_id, GameFlow::MISSING_ID ].each do |stranger_id|
      signed_out, signed_in = browsers
      out = answer(signed_out, "/games/#{stranger_id}", id: stranger_id)
      inn = answer(signed_in, "/games/#{stranger_id}", id: stranger_id)

      expect(inn).to eq(out)
      expect(out.first).to eq(404)
      expect(out[1].gsub("ACCOUNT LINK", "")).not_to match(/account/i)
    end
  end
end

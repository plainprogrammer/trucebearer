require "rails_helper"

# A challenge is made for one purpose and, when registering, one account; it is spent by one delete (spec 042 D3, FR-2).
RSpec.describe PasskeyChallenge do
  include ActiveSupport::Testing::TimeHelpers

  it "gives the challenge back once, for the purpose and account it was made for" do
    nonce = PasskeyChallenge.issue!(purpose: "register", account_id: 7, challenge: "abc")

    expect(PasskeyChallenge.consume(nonce, purpose: "register", account_id: 7)).to eq("abc")
    expect(PasskeyChallenge.consume(nonce, purpose: "register", account_id: 7)).to be_nil
  end

  it "does not give it for another purpose or account, and a refusal leaves it for its owner" do
    nonce = PasskeyChallenge.issue!(purpose: "register", account_id: 7, challenge: "abc")

    expect(PasskeyChallenge.consume(nonce, purpose: "sign_in")).to be_nil
    expect(PasskeyChallenge.consume(nonce, purpose: "register", account_id: 8)).to be_nil
    expect(PasskeyChallenge.consume(nonce, purpose: "register", account_id: 7)).to eq("abc")
  end

  it "stores a digest of the nonce, never the nonce" do
    nonce = PasskeyChallenge.issue!(purpose: "sign_in", challenge: "abc")

    expect(PasskeyChallenge.last.nonce_digest).to eq(Token.digest(nonce))
    expect(PasskeyChallenge.last.attributes.values.map(&:to_s)).not_to include(nonce)
  end

  it "is good for 5 minutes" do
    nonce = PasskeyChallenge.issue!(purpose: "sign_in", challenge: "abc")
    travel 6.minutes

    expect(PasskeyChallenge.consume(nonce, purpose: "sign_in")).to be_nil
  end

  it "gives nothing for no nonce, a blank one or an unknown one" do
    expect([ PasskeyChallenge.consume(nil, purpose: "sign_in"), PasskeyChallenge.consume("", purpose: "sign_in"), PasskeyChallenge.consume("x", purpose: "sign_in") ]).to all(be_nil)
  end

  it "deletes expired rows when a new one is issued" do
    PasskeyChallenge.issue!(purpose: "sign_in", challenge: "old")
    travel 6.minutes
    PasskeyChallenge.issue!(purpose: "sign_in", challenge: "new")

    expect(PasskeyChallenge.pluck(:challenge)).to eq([ "new" ])
  end
end

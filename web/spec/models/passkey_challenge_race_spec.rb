require "rails_helper"

# Two requests at once present the same challenge: exactly one gets it (spec 042 D3, FR-2). The fixture transaction is off, so the
# two threads use two real connections, and the example cleans up after itself.
RSpec.describe PasskeyChallenge, "under concurrent requests" do
  self.use_transactional_tests = false

  after { PasskeyChallenge.delete_all }

  it "gives a challenge to one of two simultaneous consumers" do
    nonce = PasskeyChallenge.issue!(purpose: "sign_in", challenge: "abc")

    results = Array.new(4) do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection { PasskeyChallenge.consume(nonce, purpose: "sign_in") }
      rescue StandardError => error
        error
      end
    end.map(&:value)

    expect(results.grep(Exception)).to be_empty
    expect(results.compact).to eq([ "abc" ])
  end
end

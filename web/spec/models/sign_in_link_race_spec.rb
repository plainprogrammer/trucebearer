require "rails_helper"

# Two requests at once, on two real database connections (spec 042 D4): a code works once, and the address's wrong tries never pass
# the cap, however the guesses interleave. The fixture transaction is switched off (with it on, both threads would share one
# connection and never wait), so the example cleans up after itself.
RSpec.describe SignInLink, "under concurrent requests" do
  self.use_transactional_tests = false

  after { [ Session, SignInLink, Account ].each(&:delete_all) }

  def in_thread
    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection { yield }
    rescue StandardError => error
      error
    end
  end

  it "lets exactly one of two simultaneous redemptions of one code win" do
    row, _token, code = SignInLink.issue!("ann@example.org")

    results = Array.new(2) { in_thread { SignInLink.redeem_code([ row.id ], code) } }.map(&:value)

    expect(results.grep(SignInLink).size).to eq(1)
    expect(results.reject { |r| r.is_a?(SignInLink) }).to all(eq(:wrong).or(eq(:unknown)))
    expect(row.reload.consumed_at).to be_present
  end

  it "lets exactly one of two simultaneous redemptions of one link win (AC-1.3)" do
    _row, token, = SignInLink.issue!("ann@example.org")

    results = Array.new(4) { in_thread { SignInLink.redeem_token(token) } }.map(&:value)

    expect(results.grep(Exception)).to be_empty
    expect(results.compact.size).to eq(1)
  end

  it "never lets the address's wrong tries pass the cap of 10, with 4 threads guessing at once" do
    row, = SignInLink.issue!("ann@example.org")

    results = Array.new(4) { in_thread { 5.times.map { SignInLink.redeem_code([ row.id ], "00000000") } } }.flat_map(&:value)

    expect(results.grep(Exception)).to be_empty
    expect(SignInLink.where(email: "ann@example.org").sum(:failed_attempts)).to eq(SignInLink::WRONG_TRIES_PER_DAY)
    expect(results.count(:wrong)).to eq(SignInLink::WRONG_TRIES_PER_DAY)
    expect(results.count(:refused)).to eq(20 - SignInLink::WRONG_TRIES_PER_DAY)
  end
end

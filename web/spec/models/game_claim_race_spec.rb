require "rails_helper"

# Two claims at once, on two real database connections (spec 043 D3): exactly one account wins. The fixture transaction is
# switched off (with it on, both threads would share one connection and never wait), so the example cleans up after itself.
RSpec.describe Game, "claimed under concurrent requests" do
  self.use_transactional_tests = false

  after { [ Seat, Phase, Game, Account ].each(&:delete_all) }

  def in_thread
    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection { yield }
    rescue StandardError => error
      error
    end
  end

  it "lets exactly one of two simultaneous claims of one game win" do
    started = legacy_game
    accounts = [ Account.create!(email: "ann@example.org"), Account.create!(email: "bob@example.org") ]

    results = accounts.map { |account| in_thread { Game.claim!(Game.find(started.game.id), account, started.host_token) } }.map(&:value)

    expect(results.grep(Exception)).to be_empty
    expect(results.count(true)).to eq(1)
    expect(results.count(false)).to eq(1)
    game = started.game.reload
    expect(accounts.map(&:id)).to include(game.host_account_id)
    expect(game.host_token_digest).to be_nil
  end
end

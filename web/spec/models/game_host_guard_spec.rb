require "rails_helper"

# The question every host write asks under its lock: is this account still the game's host
# (docs/behavior/phase-lifecycle.md, "Who may write for a host").
RSpec.describe Game, ".require_host_now!" do
  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:other) { make_account(email: unique_email) }

  it "passes the host, refuses anyone else, and asks nothing with no account" do
    expect { Game.require_host_now!(game.id, host_account.id) }.not_to raise_error
    expect { Game.require_host_now!(game.id, other.id) }.to raise_error(Game::NotHost)
    expect { Game.require_host_now!(game.id, nil) }.not_to raise_error
  end

  it "reads past a query cache that still holds the old host" do
    ActiveRecord::Base.cache do
      Game.require_host_now!(game.id, host_account.id)
      before = Game.where(id: game.id, host_account_id: host_account.id).exists?
      ActiveRecord::Base.uncached(dirties: false) { Game.where(id: game.id).update_all(host_account_id: other.id) }
      expect(Game.where(id: game.id, host_account_id: host_account.id).exists?).to eq(before) # the cached answer is stale

      expect { Game.require_host_now!(game.id, host_account.id) }.to raise_error(Game::NotHost)
    end
  end

  it "lets the host's own writes through" do
    france = game.take_seat!("france").first

    game.close_joining!(by: host_account.id)
    game.current_phase.reveal!(by: host_account.id)
    game.reopen_latest!(1, by: host_account.id)
    game.reissue_seat!(france, by: host_account.id)
    game.retire!(by: host_account.id)

    expect(game.reload).to be_retired
  end

  it "writes nothing for an account that does not host the game" do
    france = game.take_seat!("france").first
    held = france.token_digest

    [ -> { game.close_joining!(by: other.id) }, -> { game.retire!(by: other.id) }, -> { game.reissue_seat!(france, by: other.id) },
      -> { game.current_phase.reveal!(by: other.id) } ].each { |write| expect(&write).to raise_error(Game::NotHost) }

    expect(game.reload).to be_open.and have_attributes(retired_at: nil)
    expect(france.reload.token_digest).to eq(held)
    expect(game.history).to be_empty
  end
end

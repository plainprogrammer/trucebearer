require "rails_helper"

RSpec.describe Game, "hosting" do
  let(:ann) { Account.create!(email: "ann@example.org") }
  let(:bob) { Account.create!(email: "bob@example.org") }

  it "has exactly one of a host account and a token digest" do
    game = legacy_game.game
    expect { game.update_columns(host_token_digest: nil) }.to raise_error(ActiveRecord::StatementInvalid, /games_have_one_host_or_one_link/)
    expect { game.update_columns(host_account_id: ann.id) }.to raise_error(ActiveRecord::StatementInvalid, /games_have_one_host_or_one_link/)
  end

  it "refuses to delete an account that hosts a game" do
    game = legacy_game.game
    game.update_columns(host_account_id: ann.id, host_token_digest: nil)
    expect { ann.destroy }.to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it "lists the games an account hosts" do
    game = legacy_game.game
    Game.assign_host!(game, ann)
    expect(ann.hosted_games).to contain_exactly(game)
    expect(game.reload.host_account).to eq(ann)
  end

  it "is valid and claimable when written the pre-043 way (a digest and no account)" do
    game = legacy_game.game
    expect(game).to be_valid
    expect(game.host_account_id).to be_nil
    expect(game.host_token_digest).to be_present
    expect(game).to be_claimable
  end

  describe "#claimable? and the claim" do
    let(:started) { legacy_game }

    it "claims once, erases the digest and says who won" do
      expect(started.game).to be_claimable
      expect(Game.claim!(started.game, ann, started.host_token)).to be(true)
      game = started.game.reload
      expect(game.host_account_id).to eq(ann.id)
      expect(game.host_token_digest).to be_nil
      expect(game).not_to be_claimable
      expect(Game.claim!(game, bob, started.host_token)).to be(false)
      expect(game.reload.host_account_id).to eq(ann.id)
    end

    it "lets a stale copy of the game lose to a claim that already won, with the right token (the claim is one atomic write)" do
      stale = Game.find(started.game.id)
      fresh = Game.find(started.game.id)

      expect(Game.claim!(fresh, ann, started.host_token)).to be(true)
      expect(stale).to be_claimable # the stale copy still believes the digest is there
      expect(Game.claim!(stale, bob, started.host_token)).to be(false)

      game = started.game.reload
      expect(game.host_account_id).to eq(ann.id)
      expect(game.host_token_digest).to be_nil
    end

    it "does not claim with a wrong token" do
      expect(Game.claim!(started.game, ann, Token.generate)).to be(false)
      expect(started.game.reload).to be_claimable
    end
  end

  it "matches only the host token of a game that still has one" do
    legacy = legacy_game
    expect(legacy.game.host_token?(legacy.host_token)).to be(true)
    expect(legacy.game.host_token?(legacy.seat_token)).to be(false)
    expect(legacy.game.host_token?(nil)).to be(false)
  end

  it "makes no host token and no digest when an account starts a game" do
    started = Game.start!(host: ann, power: "england")
    expect(started).not_to respond_to(:host_token)
    expect(started.game).to have_attributes(host_account_id: ann.id, host_token_digest: nil)
  end

  it "assigns a game to an account, whether it has a host or not" do
    started = legacy_game
    Game.assign_host!(started.game, ann)
    expect(started.game.reload).to have_attributes(host_account_id: ann.id, host_token_digest: nil)
    Game.assign_host!(started.game, bob)
    expect(started.game.reload.host_account_id).to eq(bob.id)
  end
end

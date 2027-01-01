require "rails_helper"

# The deletion's guards when another action commits first, after the same request has already read the old answer. Each
# example warms the query cache with the guard's own read, changes the rows as another connection would (the cache is not
# cleared), shows the cached read is stale, and then deletes.
RSpec.describe AccountDeletion, "after another action" do
  around { |example| ActiveRecord::Base.cache { example.run } }

  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }

  def elsewhere(&) = ActiveRecord::Base.uncached(dirties: false, &)

  def refused(reason, &write) = expect(&write).to(raise_error(AccountDeletion::Refused) { |error| expect(error.reason).to eq(reason) })

  def running = described_class.running_games(ann.id).map(&:public_id)

  def candidates(game) = described_class.candidates(Game.includes(:seats).find(game.id), ann.id).map(&:power)

  context "on a running game with a candidate" do
    let(:game) { Game.start!(host: ann, power: "england").game }
    let!(:france) { game.take_seat!("france").first.tap { |seat| seat.claim_by(bob) }.reload }

    before { expect([ running, candidates(game) ]).to eq([ [ game.public_id ], [ "france" ] ]) }

    def refuses_the_choice
      expect(candidates(game)).to eq([ "france" ]) # the cached read is stale
      refused(:choices) { described_class.run!(ann, choices: { game.public_id => "france" }) }
      expect(Game.uncached { game.reload.host_account_id }).to eq(ann.id)
    end

    it "is refused when the candidate released the seat or deleted their account" do
      elsewhere { Seat.where(id: france.id).update_all(account_id: nil) }

      refuses_the_choice
    end

    it "is refused when the candidate's seat was reissued" do
      elsewhere { Seat.where(id: france.id).update_all(account_id: nil, token_digest: Token.digest("new")) }

      refuses_the_choice
    end

    it "hands nothing over when the game ended first" do
      elsewhere { Phase.where(game_id: game.id, revealed_at: nil).delete_all } # as a draw removes the open phase
      expect(running).to eq([ game.public_id ])

      described_class.run!(ann, choices: { game.public_id => "france" })

      expect(Game.uncached { game.reload }).to have_attributes(host_account_id: nil, host_by_handover: false)
      expect(Handover.count).to eq(0)
    end
  end

  it "is refused when a game that had ended was reopened" do
    game = Game.start!(host: ann, power: "england").game
    position = game.current_phase.position
    game.current_phase.reveal!
    game.declare_draw!(1)
    expect(running).to eq([])

    elsewhere do
      Draw.delete_all
      game.phases.create!(number: 2, position: position)
    end
    expect(running).to eq([])

    refused(:choices) { described_class.run!(ann) }
  end

  it "is refused when a game was created for the account" do
    expect(running).to eq([])
    elsewhere { Game.start!(host: ann, power: "england") }
    expect(running).to eq([])

    refused(:choices) { described_class.run!(ann) }
  end

  it "is refused when a playtest game was claimed, or the operator assigned a running game" do
    legacy = legacy_game
    assigned = Game.start!(host: bob, power: "england").game
    expect(running).to eq([])

    elsewhere do
      Game.claim!(Game.find(legacy.game.id), ann, legacy.host_token)
      Game.assign_host!(assigned, ann)
    end
    expect(running).to eq([])

    refused(:choices) { described_class.run!(ann) }
  end

  it "is refused when the other admin went first" do
    ann.make_admin!
    other = make_account(email: "root@example.org", admin: true)
    others = -> { Account.where(admin: true).where.not(id: ann.id).exists? }
    expect(others.call).to be(true)

    elsewhere { Account.where(id: other.id).update_all(admin: false) }
    expect(others.call).to be(true)

    refused(:only_admin) { described_class.run!(ann) }
  end

  it "clears a seat claimed and removes an invitation accepted or sent just before" do
    inviter = make_account(email: "root@example.org", admin: true)
    ann.make_admin!
    seat = Game.start!(host: bob, power: "england").game.take_seat!("france").first
    row, _token = Invitation.make!(sent_by: inviter)
    expect(Seat.where(account_id: ann.id).count).to eq(0)

    elsewhere do
      seat.claim_by(ann)
      Invitation.where(id: row.id).update_all(redeemed_at: Time.current, redeemed_by_id: ann.id)
      Invitation.make!(sent_by: ann)
    end

    described_class.run!(ann)

    Seat.uncached do
      expect(seat.reload.account_id).to be_nil
      expect(Invitation.count).to eq(0)
    end
  end
end

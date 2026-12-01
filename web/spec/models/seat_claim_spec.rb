require "rails_helper"

# Spec 044 D1, D2, D7, D8: a claim is one column on the seat, written in one conditional write; a reissue clears it.
RSpec.describe "Claiming a seat" do
  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:france) { game.take_seat!("france").first }
  let(:italy) { game.take_seat!("italy").first }
  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }

  it "claims an unclaimed seat for an account and changes nothing else about it" do
    before = france.attributes.slice("token_digest", "held_since")

    expect(france.claim_by(ann)).to eq(:claimed)

    expect(france.reload.account_id).to eq(ann.id)
    expect(france).to be_claimed
    expect(france.attributes.slice("token_digest", "held_since")).to eq(before)
    expect(ann.claimed_seats).to eq([ france ])
  end

  it "is a no-op success for the account that already holds the seat (a double tap)" do
    france.claim_by(ann)

    expect(france.claim_by(ann)).to eq(:already)
    expect(france.reload.account_id).to eq(ann.id)
  end

  it "refuses a seat another account holds, and leaves it with that account" do
    france.claim_by(ann)

    expect(france.claim_by(bob)).to eq(:taken)
    expect(france.reload.account_id).to eq(ann.id)
  end

  it "claims nothing when the seat was reissued after its holder was read" do
    stale = Seat.find(france.id)
    game.reissue_seat!(france)

    expect(stale.claim_by(ann)).to eq(:taken)
    expect(france.reload.account_id).to be_nil
  end

  it "refuses a second seat of the same game for one account, and writes nothing" do
    france.claim_by(ann)

    expect(italy.claim_by(ann)).to eq(:holds_other)
    expect(italy.reload.account_id).to be_nil
    expect(italy.other_seat_of(ann)).to eq(france)
  end

  it "lets one account claim a seat in each of two games" do
    other = Game.start!(host: host_account, power: "england").game.take_seat!("france").first

    expect(france.claim_by(ann)).to eq(:claimed)
    expect(other.claim_by(ann)).to eq(:claimed)
  end

  it "lets two accounts claim two seats of one game" do
    expect([ france.claim_by(ann), italy.claim_by(bob) ]).to eq(%i[claimed claimed])
  end

  describe "a reissue (D7)" do
    it "clears the claim with the token, so the seat is new and unclaimed" do
      france.claim_by(ann)
      old_digest = france.reload.token_digest

      game.reissue_seat!(france)

      expect(france.reload.account_id).to be_nil
      expect(france.token_digest).not_to eq(old_digest)
      expect(ann.claimed_seats.reload).to be_empty
    end

    it "clears a claim the reissue's own reload still shows as absent (written, not left to change tracking)" do
      seat = Seat.find(france.id)
      Seat.where(id: seat.id).update_all(account_id: ann.id)
      allow(seat).to receive(:reload).and_return(seat) # the copy in memory shows no account

      game.reissue_seat!(seat)

      expect(Seat.find(seat.id).account_id).to be_nil
    end

    it "stores neither the new token nor the cleared claim when the reissue's record fails (AC-4.1)" do
      france.claim_by(ann)
      digest = france.reload.token_digest
      allow(Reissue).to receive(:record!).and_raise(ActiveRecord::RecordInvalid)

      expect { game.reissue_seat!(france) }.to raise_error(ActiveRecord::RecordInvalid)

      expect(france.reload.account_id).to eq(ann.id)
      expect(france.token_digest).to eq(digest)
    end

    it "lets the new holder claim the reissued seat" do
      france.claim_by(ann)
      game.reissue_seat!(france)

      expect(france.reload.claim_by(bob)).to eq(:claimed)
    end

    it "is as before for a seat nobody holds" do
      game.step_in!(game.open_phase, "russia", unheld: true)
      russia = game.seats.find_by!(power: "russia")

      expect { game.reissue_seat!(russia) }.not_to raise_error
      expect(russia.reload.account_id).to be_nil
    end
  end
end

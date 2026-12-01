require "rails_helper"

RSpec.describe Seat do
  let(:game) { Game.start!(host: host_account, power: "england").game }

  it "accepts each of the seven powers" do
    RulesEngine.powers.each do |power|
      expect(Seat.new(game: game, power: power.id.to_s, token_digest: Token.digest(power.id.to_s))).to be_valid
    end
  end

  it "refuses a power the rules engine does not report" do
    seat = Seat.new(game: game, power: "narnia", token_digest: Token.digest("x"))
    expect(seat).not_to be_valid
    expect(seat.errors).to include(:power)
  end

  # Spec 046 D13: the refusal sentences are in one place, and each that names a unit reads right for a move, a retreat and a build.
  describe "REASONS read for a move, a retreat and a build" do
    phrases = [ "the army in LON", "the dislodged army in VIE", "an army in STP" ]

    it "gives every sentence a capital, a full stop and no leftover placeholder, whichever noun phrase it is given" do
      Seat::REASONS.each do |reason, text|
        phrases.each do |phrase|
          sentence = format(text, unit: phrase, Unit: phrase.upcase_first, things: "2 builds")

          expect(sentence).to match(/\A[A-Z].*\.\z/), "#{reason}: #{sentence}"
          expect(sentence).not_to include("%{"), reason.to_s
        end
      end
    end

    it "keeps the three rewritten sentences free of any word about moving" do
      %i[coast_required coast_not_allowed no_such_unit].each do |reason|
        expect(Seat::REASONS.fetch(reason)).not_to match(/\bmove\b|\bboard\b/i), reason.to_s
      end
      expect(Seat::REASONS.fetch(:no_such_unit)).to eq("There is no such unit to order.")
    end
  end
end

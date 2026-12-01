require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe Game do
  include ActiveSupport::Testing::TimeHelpers

  describe ".start!" do
    it "makes one game and one seat for the host's power" do
      expect { Game.start!(host: host_account, power: "france") }.to change(Game, :count).by(1).and change(Seat, :count).by(1)
      expect(Seat.last.power).to eq("france")
    end

    it "stores digests and never a token (AC-2.4, AC-4.4)" do
      started = Game.start!(host: host_account, power: "england")
      stored = [ Game, Seat ].flat_map { |model| model.pluck(*model.column_names) }.flatten.map(&:to_s)

      expect(stored).not_to include(started.seat_token)
      expect(started.game.host_token_digest).to be_nil
      expect(started.game.host_account).to eq(host_account)
      expect(started.game.seats.first.token_digest).to eq(Token.digest(started.seat_token))
    end

    it "gives the game a 12-character public id and a code of the right shape" do
      game = Game.start!(host: host_account, power: "england").game
      expect(game.public_id).to match(/\A[A-Za-z0-9]{12}\z/)
      expect(game.join_code).to match(JoinCode::SHAPE)
      expect(game).to be_open
    end

    it "tries another code when an open game already holds it (AC-3.6)" do
      allow(JoinCode).to receive(:generate).and_return("ACDEFG", "ACDEFG", "HJKMNP")
      first = Game.start!(host: host_account, power: "england").game
      second = Game.start!(host: host_account, power: "france").game

      expect([ first.join_code, second.join_code ]).to eq(%w[ACDEFG HJKMNP])
    end

    it "lets a new game take the code of a closed game (AC-3.7)" do
      allow(JoinCode).to receive(:generate).and_return("ACDEFG")
      first = Game.start!(host: host_account, power: "england").game
      first.close_joining!

      expect(Game.start!(host: host_account, power: "france").game.join_code).to eq("ACDEFG")
    end

    it "gives up after five clashes and leaves no game behind" do
      allow(JoinCode).to receive(:generate).and_return("ACDEFG")
      Game.start!(host: host_account, power: "england")

      expect { Game.start!(host: host_account, power: "france") }.to raise_error(ActiveRecord::RecordNotUnique)
      expect([ Game.count, Seat.count ]).to eq([ 1, 1 ])
      expect(JoinCode).to have_received(:generate).exactly(1 + Game::CODE_TRIES).times
    end
  end

  it "has an index that refuses two open games with one code" do
    first = Game.start!(host: host_account, power: "england").game

    expect { Game.create!(public_id: "zzzzzzzzzzzz", host_token_digest: "d", join_code: first.join_code) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end

  describe ".open_by_code" do
    let!(:game) { Game.start!(host: host_account, power: "england").game }

    it "finds the open game by a forgivingly typed code" do
      typed = " #{game.join_code[0, 3].downcase}-#{game.join_code[3, 3]} "
      expect(Game.open_by_code(typed)).to eq(game)
    end

    it "gives nil for an unknown, closed or malformed code" do
      unknown = (%w[ACDEFG HJKMNP] - [ game.join_code ]).first
      expect(Game.open_by_code(unknown)).to be_nil
      expect(Game.open_by_code("nope")).to be_nil
      expect(Game.open_by_code(nil)).to be_nil

      game.close_joining!
      expect(Game.open_by_code(game.join_code)).to be_nil
    end
  end

  describe "#take_seat!" do
    let!(:game) { Game.start!(host: host_account, power: "england").game }

    it "creates a seat and returns a token that seat_for finds" do
      seat, token = game.take_seat!("france")

      expect(seat.power).to eq("france")
      expect(game.seat_for(token)).to eq(seat)
      expect(game.seat_for(Token.generate)).to be_nil
    end

    it "raises SeatTaken for a power already held" do
      expect { game.take_seat!("england") }.to raise_error(Game::SeatTaken)
    end

    it "raises SeatTaken when the check was bypassed and the insert ran second (AC-4.6)" do
      game.take_seat!("france")
      expect { game.seats.create!(power: "france", token_digest: Token.digest("other"), held_since: Time.current) }.to raise_error(ActiveRecord::RecordNotUnique)
      expect { game.take_seat!("france") }.to raise_error(Game::SeatTaken)
    end

    it "raises NotOpen after joining closed" do
      game.close_joining!
      expect { game.take_seat!("france") }.to raise_error(Game::NotOpen)
      expect(game.seats.count).to eq(1)
    end

    it "checks the database, not the loaded record, for whether joining is open" do
      stale = Game.find(game.id)
      game.close_joining!
      expect { stale.take_seat!("france") }.to raise_error(Game::NotOpen)
    end
  end

  describe "#reissue_seat!" do
    it "makes the old token fail and the new one pass" do
      started = Game.start!(host: host_account, power: "england")
      game = started.game
      seat = game.seat_for(started.seat_token)

      new_token = game.reissue_seat!(seat)

      expect(game.reload.seat_for(started.seat_token)).to be_nil
      expect(game.seat_for(new_token)).to eq(seat)
    end

    context "with a seat to reissue" do
      let(:game) { described_class.start!(host: host_account, power: "germany").game }
      let!(:france) { game.take_seat!("france").first }

      it "writes one reissues row for the open phase and the seat, one for each reissue (AC-10.2)" do
        game.reissue_seat!(france)
        game.reissue_seat!(france)

        expect(Reissue.where(seat: france, phase: game.current_phase).count).to eq(2)
      end

      it "writes a row for the host's own seat too (AC-10.3)" do
        game.reissue_seat!(game.host_seat)

        expect(Reissue.where(seat: game.host_seat).count).to eq(1)
      end

      it "leaves the old token and no row when the row can't be written (AC-10.2)" do
        digest = france.token_digest
        allow(Reissue).to receive(:record!).and_raise(ActiveRecord::RecordInvalid)

        expect { game.reissue_seat!(france) }.to raise_error(ActiveRecord::RecordInvalid)
        expect(france.reload.token_digest).to eq(digest)
      end
    end
  end

  describe "#close_joining!" do
    it "keeps the first time when called twice" do
      game = Game.start!(host: host_account, power: "england").game
      game.close_joining!
      first = game.joining_closed_at

      travel(1.hour) { game.close_joining! }

      expect(game.reload.joining_closed_at).to eq(first)
      expect(game).not_to be_open
    end
  end

  describe "the host's seat and the step-in history (spec 026)" do
    it "names the seat made with the game as the host's own, whoever joins later (D5)" do
      game = described_class.start!(host: host_account, power: "germany").game
      game.take_seat!("england")
      game.take_seat!("france")

      expect(game.host_seat.power).to eq("germany")
    end

    it "lists this game's step-ins oldest first and no other game's (D1)" do
      game = described_class.start!(host: host_account, power: "germany").game
      other = described_class.start!(host: host_account, power: "germany").game
      first = StepIn.record!(phase: game.current_phase, seat: game.take_seat!("england").first)
      StepIn.record!(phase: other.current_phase, seat: other.take_seat!("england").first)
      second = StepIn.record!(phase: game.current_phase, seat: game.seats.find_by(power: "england"))

      expect(game.step_in_history.to_a).to eq([ first, second ])
    end

    it "lists this game's reissues and no other game's, and merges them with the step-ins, oldest first, a reissue before a step-in at the same instant (D10)" do
      game = described_class.start!(host: host_account, power: "germany").game
      other = described_class.start!(host: host_account, power: "germany").game
      england = game.take_seat!("england").first
      other_england = other.take_seat!("england").first
      step_in = reissue = later = nil
      travel_to(Time.utc(2026, 11, 26, 20, 0)) do
        step_in = StepIn.record!(phase: game.current_phase, seat: england)
        reissue = Reissue.record!(phase: game.current_phase, seat: england)
        Reissue.record!(phase: other.current_phase, seat: other_england)
      end
      travel_to(Time.utc(2026, 11, 26, 21, 0)) { later = Reissue.record!(phase: game.current_phase, seat: england) }

      expect(game.reissue_history.to_a).to eq([ reissue, later ])
      expect(game.seat_history).to eq([ reissue, step_in, later ])
    end
  end

  describe "the open phase, game over and the winner (spec 046 D8, D11)" do
    include RulesHelpers

    let(:game) { described_class.start!(host: host_account, power: "germany").game }
    let(:first) { game.phases.first }

    # Reveals a phase the way a stored game would hold it, without Phase#reveal!, so these examples read what the game derives and
    # not what the reveal does. A next phase is opened only when one is given.
    def reveal_by_hand!(phase, position, next_position: nil)
      phase.update_columns(position: position, adjudication: RulesEngine.adjudicate(position, []), revealed_at: Time.current)
      game.phases.create!(number: phase.number + 1, position: next_position) if next_position
      phase.reload
    end

    def fall_retreat(units: [], ownership: {}) = rules_position(units: units, ownership: ownership, season: "fall", phase: "retreat")

    def centers_of(power, count) = RulesEngine.supply_centers.first(count).to_h { |center| [ center.to_sym, power ] }

    describe "an open game" do
      it "has its unrevealed phase as the open phase and the current phase, and is not over" do
        expect(game.open_phase).to eq(first)
        expect(game.current_phase).to eq(first)
        expect(game.over?).to be(false)
        expect(game.victory).to be_nil
      end

      it "reads the newest unrevealed phase once an earlier one is revealed" do
        first.update_columns(adjudication: RulesEngine.adjudicate(first.position, []), revealed_at: Time.current)
        second = game.phases.create!(number: 2, position: first.position)

        expect([ game.open_phase, game.current_phase, game.over? ]).to eq([ second, second, false ])
      end
    end

    describe "a game whose last phase was revealed with no phase after it" do
      let(:over_position) { fall_retreat(ownership: centers_of(:germany, RulesEngine.victory_centers)) }

      before { reveal_by_hand!(first, over_position) }

      it "has no open phase, is over, and draws its pages from the last revealed phase" do
        expect(game.open_phase).to be_nil
        expect(game.over?).to be(true)
        expect(game.current_phase).to eq(first)
      end

      it "names the winner and the centers the step's position gives (AC-7.3)" do
        victory = game.victory

        expect([ victory.power, victory.centers ]).to eq([ "germany", 18 ])
      end

      it "gives the same answer every time it is asked (AC-7.3)" do
        answers = Array.new(3) { game.reload.victory }

        expect(answers.uniq.size).to eq(1)
      end
    end

    it "counts a center captured in the winning fall, which the stored result still shows under its old owner" do
      captured = RulesEngine.supply_centers[RulesEngine.victory_centers - 1]
      reveal_by_hand!(first, fall_retreat(units: [ [ :germany, :army, captured ] ], ownership: centers_of(:germany, RulesEngine.victory_centers - 1)))

      stored = first.reload.adjudication.position.ownership.count { |_, owner| owner == :germany }
      expect(stored).to eq(RulesEngine.victory_centers - 1)
      expect(game.victory.centers).to eq(RulesEngine.victory_centers)
    end

    it "names no winner for an over game whose last result the step does not call won" do
      reveal_by_hand!(first, fall_retreat(units: [ [ :france, :army, :par ] ], ownership: { par: :france }))

      expect([ game.over?, game.victory ]).to eq([ true, nil ])
    end

    describe "#adjustment_skipped? (D8)" do
      let(:balanced) { fall_retreat(units: [ [ :france, :army, :par ] ], ownership: { par: :france }) }
      let(:spring) { RulesEngine.next_phase(balanced).position }

      it "is true on the spring phase opened after a fall whose adjustment phase the gem skipped" do
        reveal_by_hand!(first, balanced, next_position: spring)

        expect(game.adjustment_skipped?).to be(true)
      end

      it "stays true after the host edits the open phase's date, a unit or an owner (AC-1.9)" do
        reveal_by_hand!(first, balanced, next_position: spring)
        number = game.open_phase.number

        game.edit_position!(number, { "action" => "date_set", "from_season" => "spring", "from_year" => 1902, "to_season" => "spring", "to_year" => 1905 })
        game.edit_position!(number, { "action" => "unit_added", "power" => "italy", "type" => "army", "province" => "ven", "coast" => nil })
        game.edit_position!(number, { "action" => "owner_set", "center" => "mun", "from" => nil, "to" => "germany" })

        expect(game.adjustment_skipped?).to be(true)
      end

      it "is false on the spring phase opened after an adjustment phase" do
        adjustment = rules_position(units: [ [ :germany, :army, :pru ] ], ownership: { kie: :germany, mun: :germany, war: :germany },
                                    season: "fall", phase: "adjustment")
        reveal_by_hand!(first, adjustment, next_position: RulesEngine.next_phase(RulesEngine.adjudicate(adjustment, []).position).position)

        expect([ game.open_phase.position.phase, game.adjustment_skipped? ]).to eq([ :movement, false ])
      end

      it "is false on the first phase, on a fall opened after a spring, and on a retreat phase" do
        expect(game.adjustment_skipped?).to be(false)

        spring_result = RulesEngine.adjudicate(first.position, [])
        reveal_by_hand!(first, first.position, next_position: RulesEngine.next_phase(spring_result.position).position)
        expect(game.adjustment_skipped?).to be(false)

        dislodged = rules_position(units: [ [ :germany, :army, :vie ] ], phase: "retreat", dislodged: [ [ :austria, :army, :vie, :boh ] ])
        game.open_phase.update_columns(position: dislodged)
        expect(game.adjustment_skipped?).to be(false)
      end
    end
  end
end

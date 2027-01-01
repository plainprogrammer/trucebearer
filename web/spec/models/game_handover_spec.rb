require "rails_helper"

# Handing a game to one of its players (docs/behavior/access.md, "Deleting an account"): what it writes, which seat is the
# host's own afterwards, what it ends and what it does not give.
RSpec.describe Game, "handed over" do
  include ActiveSupport::Testing::TimeHelpers

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }

  def claimed(power, account) = game.take_seat!(power).first.tap { |seat| seat.claim_by(account) }.reload

  def own_seat = Game.find(game.id).host_seat.power

  def with_invite_only
    saved = ENV[InviteOnly::VARIABLE]
    ENV[InviteOnly::VARIABLE] = "true"
    yield
  ensure
    ENV[InviteOnly::VARIABLE] = saved
  end

  it "makes the seat's account the host, marks the game and records the seat, and changes nothing else" do
    france = claimed("france", ann)
    seats = game.seats.reload.map(&:attributes)
    phases = game.phases.map(&:attributes)

    game.hand_to!(france)

    expect(game.reload).to have_attributes(host_account_id: ann.id, host_by_handover: true, joining_closed_at: nil, retired_at: nil)
    expect(Handover.of_game(game.id).pluck(:seat_id)).to eq([ france.id ])
    expect(game.seats.reload.map(&:attributes)).to eq(seats)
    expect(game.phases.reload.map(&:attributes)).to eq(phases)
  end

  it "refuses a seat nobody has claimed, and writes nothing" do
    france = game.take_seat!("france").first

    expect { game.hand_to!(france) }.to raise_error(ArgumentError)

    expect(game.reload).to have_attributes(host_account_id: host_account.id, host_by_handover: false)
    expect(Handover.count).to eq(0)
  end

  it "takes the host's own seat from the latest hand-over, and the first seat with none" do
    france = claimed("france", ann)
    germany = claimed("germany", bob)
    expect(own_seat).to eq("england")

    travel_to(Time.zone.local(2027, 1, 1, 12)) { game.hand_to!(france) }
    expect(own_seat).to eq("france")

    travel_to(Time.zone.local(2027, 1, 2, 12)) { game.hand_to!(germany) }
    expect(own_seat).to eq("germany")
  end

  it "keeps that seat the host's own when it is released or reissued" do
    france = claimed("france", ann)
    game.hand_to!(france)

    Seat.where(id: france.id).update_all(account_id: nil)
    expect(own_seat).to eq("france")

    game.reissue_seat!(france.reload)
    expect(own_seat).to eq("france")
  end

  it "reads the host's own seat with no further query when the hand-overs are loaded" do
    game.hand_to!(claimed("france", ann))
    loaded = Game.includes(seats: :handovers).find(game.id)
    queries = []

    ActiveSupport::Notifications.subscribed(->(*, payload) { queries << payload[:sql] }, "sql.active_record") { expect(loaded.host_seat.power).to eq("france") }

    expect(queries).to be_empty
  end

  it "leaves every game of an account with no host and closes joining where it was open" do
    closed = Game.start!(host: host_account, power: "france").game
    travel_to(Time.zone.local(2027, 1, 1, 12)) { closed.close_joining! }
    other = Game.start!(host: ann, power: "italy").game
    open = game

    Game.release_hosted!(host_account.id)

    expect([ open.reload, closed.reload ].map(&:host_account_id)).to eq([ nil, nil ])
    expect(open.joining_closed_at).to be_present
    expect(closed.joining_closed_at).to eq(Time.zone.local(2027, 1, 1, 12))
    expect([ open, closed ].map(&:claimable?)).to eq([ false, false ])
    expect(other.reload.host_account_id).to eq(ann.id)
  end

  it "makes a step-in made before it inactive, at the same instant either" do
    france = claimed("france", ann)
    freeze_time
    row = game.step_in!(game.current_phase, "germany", unheld: true).row
    expect(row).to be_active

    game.hand_to!(france)
    expect(row.reload).not_to be_active

    travel 1.second
    expect(game.step_in!(game.current_phase, "germany", unheld: true).row).to be_active
  end

  describe "host right" do
    before { game.hand_to!(claimed("france", ann)) }

    it "is not given by a game taken over" do
      expect(ann.reload.host_right?).to be(false)
      expect(Account.with_host_right).not_to include(ann)
      with_invite_only { expect(ann.may_create_games?).to be(false) }
    end

    it "can still be removed from an invited account that took one over" do
      ann.update!(host_invited_at: Time.current)

      expect(ann.reload.removable_host_right?).to be(true)
      expect(Account.remove_host_right(ann.id)).to be(true)
      expect(ann.reload.host_right?).to be(false)
    end

    it "is not marked by the operator moving that game on, and comes with being assigned one" do
      Game.assign_host!(game, bob)

      expect(ann.reload).to have_attributes(hosted_a_game: false, host_right?: false)
      expect(bob.reload.host_right?).to be(true)
      expect(game.reload.host_by_handover).to be(false)
    end
  end

  it "can be given a host again by the operator once it was left without one" do
    game.retire!
    AccountDeletion.run!(host_account, settle: 0)
    expect(game.reload.host_account_id).to be_nil

    Game.assign_host!(game, bob)

    expect(game.reload.host_account_id).to eq(bob.id)
  end
end

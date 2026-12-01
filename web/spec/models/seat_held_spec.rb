require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe "Held seats" do
  include RulesHelpers

  let(:game) { Game.start!(host: host_account, power: "england").game }

  it "sets held_since when a seat is made by start! and by take_seat!" do
    expect(game.seats.find_by(power: "england").held_since).to be_within(5.seconds).of(Time.current)
    seat, = game.take_seat!("france")
    expect(seat).to be_held
    expect(seat.token_digest).to be_present
  end

  it "has an unheld seat with neither a token nor held_since, and the table's check constraint refuses one with only one" do
    seat = game.seats.create!(power: "turkey", token_digest: nil, held_since: nil)
    expect(seat).not_to be_held
    expect { game.seats.create!(power: "italy", token_digest: "x", held_since: nil) }.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "allows several unheld seats in one game (SQLite's unique index allows several nulls)" do
    game.seats.create!(power: "turkey")
    game.seats.create!(power: "italy")
    expect(game.seats.where(token_digest: nil).count).to eq(2)
  end

  it "never matches a token to an unheld seat" do
    game.seats.create!(power: "turkey")
    expect(game.seat_for("")).to be_nil
    expect(game.seat_for(nil)).to be_nil
  end

  it "reissues an unheld seat: token, held_since, orders and submission of the open phase gone, a reissue row, one snapshot" do
    seat = game.seats.create!(power: "turkey")
    phase = game.open_phase
    seat.save_orders!(phase, { "ank" => json_of(rules_order(:hold, :turkey, :ank)) }, submit: true)
    expect(game).to receive(:broadcast_seat_status).once.and_call_original
    token = game.reissue_seat!(seat)
    seat.reload
    expect(seat).to be_held
    expect(Token.match?(token, seat.token_digest)).to be(true)
    expect(seat.orders_for(phase)).to be_empty
    expect(seat.submitted?(phase)).to be(false)
    expect(game.reissue_history.map(&:seat)).to eq([ seat ])
  end

  it "reads the seat again under the lock: a second reissue through a stale object keeps held_since and sends no second snapshot (D2)" do
    seat = game.seats.create!(power: "turkey")
    stale = Seat.find(seat.id)
    expect(game).to receive(:broadcast_seat_status).once.and_call_original
    game.reissue_seat!(seat)
    first = seat.reload.held_since
    expect(stale).not_to be_held

    game.reissue_seat!(stale)
    expect(seat.reload.held_since).to eq(first)
  end

  it "reissues a held seat as before: held_since unchanged, a snapshot only when a submission was removed (AC-4.14)" do
    seat, = game.take_seat!("france")
    first = seat.held_since
    expect(game).not_to receive(:broadcast_seat_status)
    game.reissue_seat!(seat)
    expect(seat.reload.held_since).to eq(first)
  end

  it "sends exactly one status snapshot after a join (AC-1.5)" do
    expect(game).to receive(:broadcast_seat_status).once
    game.take_seat!("france")
  end

  it "does not fail a join when the cable call fails (AC-1.5, spec 024 D7)" do
    allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise("down")
    expect { game.take_seat!("italy") }.not_to raise_error
  end

  it "keeps a stale check that works for an unheld seat: a save from the seat's own row passes, FR-2" do
    seat = game.seats.create!(power: "turkey")
    expect(seat.save_orders!(game.open_phase, { "ank" => json_of(rules_order(:hold, :turkey, :ank)) }).changed).to be(true)
  end

  it "lets the reveal carry out an unheld seat's saved orders, FR-2" do
    seat = game.seats.create!(power: "turkey")
    seat.save_orders!(game.open_phase, { "ank" => json_of(rules_order(:hold, :turkey, :ank)) }, submit: true)
    expect { game.open_phase.reveal! }.not_to raise_error
  end
end

require "rails_helper"

# Spec 048 D7: the host's confirmed step-in into a power, with the unheld seat made in the same transaction as the record.
RSpec.describe "Game#step_in!" do
  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:phase) { game.open_phase }

  it "makes an unheld seat and a step-in row for a power with no seat, given the marker (AC-4.3)" do
    entry = game.step_in!(phase, "france", unheld: true)
    expect(entry.status).to eq(:recorded)
    expect(entry.row.seat).not_to be_held
    expect(game.seats.where(power: "france").count).to eq(1)
  end

  it "uses the same seat on a second step-in (AC-4.4)" do
    2.times { game.step_in!(phase, "france", unheld: true) }
    expect([ game.seats.where(power: "france").count, game.step_in_history.size ]).to eq([ 1, 2 ])
  end

  it "allows an unheld seat for a second power in the same game (AC-4.3)" do
    game.step_in!(phase, "france", unheld: true)
    game.step_in!(phase, "turkey", unheld: true)
    expect(game.seats.where(token_digest: nil).count).to eq(2)
  end

  it "finds the seat another request made first when its insert hits the unique index (AC-4.4)" do
    game.seats.create!(power: "france") # the other request's seat is already there
    calls = 0
    allow(game.seats).to receive(:find_by).and_wrap_original do |original, *args|
      calls += 1
      calls == 1 ? nil : original.call(*args) # our lookup, made just before the other request's insert, saw nothing
    end
    expect(game.step_in!(phase, "france", unheld: true).status).to eq(:recorded)
    expect(game.seats.where(power: "france").count).to eq(1)
  end

  it "writes nothing when a joiner took the seat first and the marker says the host read the unheld words (AC-4.5)" do
    game.take_seat!("france")
    expect(game.step_in!(phase, "france", unheld: true).status).to eq(:taken)
    expect(game.step_in_history).to be_empty
  end

  it "writes nothing when the marker is missing for no seat (AC-4.5)" do
    expect(game.step_in!(phase, "france", unheld: false).status).to eq(:unheld_form)
    expect(game.seats.where(power: "france")).to be_empty
    expect(game.step_in_history).to be_empty
  end

  it "writes nothing when the marker is missing for an unheld seat (AC-4.5)" do
    game.seats.create!(power: "france")
    expect(game.step_in!(phase, "france", unheld: false).status).to eq(:unheld_form)
    expect(game.step_in_history).to be_empty
  end

  it "steps into a held seat without the marker exactly as spec 026 does (AC-4.10)" do
    game.take_seat!("france")
    entry = game.step_in!(phase, "france", unheld: false)
    expect(entry.status).to eq(:recorded)
    expect(entry.row.seat).to be_held
  end

  it "writes nothing and answers :revealed when the phase was revealed after the caller read it" do
    stale = game.open_phase
    game.open_phase.reveal!
    expect(game.step_in!(stale, "france", unheld: true).status).to eq(:revealed)
    expect(game.seats.where(power: "france")).to be_empty
    expect(game.step_in_history).to be_empty
  end

  it "answers :revealed for a held seat too, and records no step-in" do
    game.take_seat!("france")
    stale = game.open_phase
    game.open_phase.reveal!
    expect(game.step_in!(stale, "france", unheld: false).status).to eq(:revealed)
    expect(game.step_in_history).to be_empty
  end
end

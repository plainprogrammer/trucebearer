require "rails_helper"

# What a power nobody holds reads, before and after the first reveal (docs/behavior/phase-lifecycle.md, "Absent powers").
RSpec.describe "An unheld power's row by turn", type: :model do
  include SeatStatusHelper

  let(:game) { Game.start!(host: host_account, power: "england").game }

  def status_of(power) = game.open_phase.seat_statuses.find { |status| status.power == power }
  def word_of(power) = seat_status_word(status_of(power))

  it "reads Not joined for an unheld power in the first turn, joining open or closed" do
    expect(word_of("turkey")).to eq("Not joined")
    game.close_joining!
    expect(word_of("turkey")).to eq("Not joined")
  end

  it "reads Not joined for a power the host stepped into and has not submitted" do
    game.step_in!(game.open_phase, "turkey", unheld: true)

    expect(word_of("turkey")).to eq("Not joined")
  end

  it "reads Not submitted once the power is taken" do
    game.take_seat!("france")

    expect(word_of("france")).to eq("Not submitted")
  end

  [ false, true ].each do |closed|
    it "reads Absent after the first reveal, joining #{closed ? 'closed' : 'open'}" do
      game.close_joining! if closed
      game.open_phase.reveal!

      expect(word_of("turkey")).to eq("Absent")
    end
  end

  it "reads Not joined again when the first reveal is taken back" do
    game.open_phase.reveal!
    game.reopen_latest!(1)

    expect(word_of("turkey")).to eq("Not joined")
  end

  it "does not wait for a Not joined row" do
    expect(status_of("turkey")).to have_attributes(absent: true, first_turn: true, waited?: false)
  end
end

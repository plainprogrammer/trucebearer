require "rails_helper"

# One time a game was handed to one of its players: the record of it, and what is read from it.
RSpec.describe Handover do
  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:france) { game.take_seat!("france").first }

  it "cannot be changed or removed through the record" do
    row = described_class.create!(seat: france)

    expect { row.update!(created_at: 1.day.ago) }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { row.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it "tells when a game was last handed over, and nothing for a game that never was" do
    other = Game.start!(host: host_account, power: "england").game

    travel_to(Time.zone.local(2027, 1, 1, 12)) { described_class.create!(seat: france) }
    travel_to(Time.zone.local(2027, 1, 2, 12)) { described_class.create!(seat: game.seats.find_by!(power: "england")) }

    expect(described_class.latest_at(game.id)).to eq(Time.zone.local(2027, 1, 2, 12))
    expect(described_class.latest_at(other.id)).to be_nil
  end

  include ActiveSupport::Testing::TimeHelpers
end

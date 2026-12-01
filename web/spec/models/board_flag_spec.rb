require "rails_helper"

# Spec 049 D9: a flag row, its one allowed change and its checks.
RSpec.describe BoardFlag do
  let(:game) { Game.start!(host: host_account, power: "france").game }
  let(:seat) { game.seats.find_by(power: "france") }
  let(:phase) { game.current_phase }

  it "writes a row with no ending (AC-6.1)" do
    flag = described_class.create!(phase: phase, seat: seat, note: "My fleet is in Gascony")

    expect(flag).to be_persisted
    expect(flag.cleared_at).to be_nil
    expect(flag.cleared_by).to be_nil
    expect(flag.kind).to eq(:board_flag)
    expect(flag.power).to eq("france")
    expect(flag).to be_open
  end

  it "refuses a half ending, an unknown ending and a note over 140 characters (AC-6.1)" do
    expect(described_class.new(phase: phase, seat: seat, cleared_at: Time.current)).not_to be_valid
    expect(described_class.new(phase: phase, seat: seat, cleared_by: "edit")).not_to be_valid
    expect(described_class.new(phase: phase, seat: seat, cleared_at: Time.current, cleared_by: "reveal")).not_to be_valid
    expect(described_class.new(phase: phase, seat: seat, note: "x" * 141)).not_to be_valid
    expect(described_class.new(phase: phase, seat: seat, note: "x" * 140)).to be_valid
  end

  it "has the database checks too (AC-6.1)" do
    now = Time.current.utc.to_fs(:db)
    insert = ->(extra) { described_class.connection.execute("INSERT INTO board_flags (phase_id, seat_id, created_at#{extra[:cols]}) VALUES (#{phase.id}, #{seat.id}, '#{now}'#{extra[:vals]})") }

    expect { insert.call(cols: ", cleared_at", vals: ", '#{now}'") }.to raise_error(ActiveRecord::StatementInvalid)
    expect { insert.call(cols: ", cleared_at, cleared_by", vals: ", '#{now}', 'reveal'") }.to raise_error(ActiveRecord::StatementInvalid)
    expect { insert.call(cols: ", note", vals: ", '#{'x' * 141}'") }.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "can be ended once and never changed or deleted otherwise (AC-6.2)" do
    flag = described_class.create!(phase: phase, seat: seat, note: "a")
    expect { flag.update!(note: "b") }.to raise_error(ActiveRecord::RecordInvalid)
    flag.reload.end!("dismissed", Time.current)

    expect(flag.reload.cleared_by).to eq("dismissed")
    expect { flag.update!(cleared_by: "edit") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { flag.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { described_class.create!(phase: phase, seat: seat).destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it "allows one open row for a seat and a phase, by the index (D7)" do
    described_class.create!(phase: phase, seat: seat)
    expect { described_class.create!(phase: phase, seat: seat) }.to raise_error(ActiveRecord::RecordNotUnique)
    described_class.first.end!("edit", Time.current)
    expect { described_class.create!(phase: phase, seat: seat) }.not_to raise_error
  end

  it "is open only while its phase is open and it has no ending (D5)" do
    flag = described_class.create!(phase: phase, seat: seat)
    expect(flag).to be_open

    phase.reveal!
    expect(described_class.find(flag.id)).not_to be_open
    expect(described_class.find(flag.id).cleared_at).to be_nil # a reveal never ends a flag
  end

  it "cleans a note to one line and answers nil for a blank one (D2)" do
    expect(described_class.clean_note("  my \n fleet\t is   wrong ")).to eq("my fleet is wrong")
    expect(described_class.clean_note("   ")).to be_nil
    expect(described_class.clean_note(nil)).to be_nil
    expect(described_class.clean_note(%w[a])).to be_nil
  end

  it "finds a seat's latest flag of a phase and the open flags in power order (D4, D6)" do
    england = game.take_seat!("england").first
    first = described_class.create!(phase: phase, seat: seat)
    first.end!("dismissed", Time.current)
    second = described_class.create!(phase: phase, seat: seat)
    other = described_class.create!(phase: phase, seat: england)

    expect(described_class.latest_for(seat, phase)).to eq(second)
    expect(described_class.open_in(phase).to_a).to eq([ other, second ]) # england before france
  end

  it "ends every open flag of the given powers at one instant (D5)" do
    england = game.take_seat!("england").first
    france_flag = described_class.create!(phase: phase, seat: seat)
    england_flag = described_class.create!(phase: phase, seat: england)
    at = Time.utc(2026, 12, 1, 20, 50)

    described_class.end_open!(phase, powers: [ "france" ], by: "edit", at: at)

    expect(france_flag.reload).to have_attributes(cleared_by: "edit", cleared_at: at)
    expect(england_flag.reload.cleared_at).to be_nil
  end
end

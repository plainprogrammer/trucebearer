require "spec_helper"

# Spec 024 AC-8.2: a spec that another spec changes records the change in its own changelog.
RSpec.describe "Spec amendments" do
  it "records spec 024's changes to spec 022 in a 1.4.0 changelog row (spec 024 AC-8.2)" do
    spec = File.read(File.expand_path("../../docs/specs/022-phase-lifecycle/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| 1.4.0 |") }

    expect(row).not_to be_nil # the version line moves on with later amendments (1.5.0, spec 025); the row stays
    expect(row).to include("AC-1.5").and include("AC-7.5").and include("AC-7.2").and include("/cable").and include("spec 024")
  end

  it "records spec 025's changes to spec 022 in a 1.5.0 changelog row (spec 025 AC-9.1)" do
    spec = File.read(File.expand_path("../../docs/specs/022-phase-lifecycle/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| 1.5.0 |") }

    expect(row).not_to be_nil # the version line moves on with later amendments (spec 029); the row stays
    expect(row).to include("AC-6.3").and include("FR-6").and include("AC-7.9").and include("FR-9").and include("spec 025")
  end

  it "records spec 025's change to spec 023's revealed-phase step URL in a 1.1.0 changelog row (spec 025 AC-9.1)" do
    spec = File.read(File.expand_path("../../docs/specs/023-order-pickers/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| 1.1.0 |") }

    expect(spec).to match(/\*\*Version:\*\* 1\.(?:[1-9]|\d{2,})\.\d+/) # 1.1.0, or later when a later spec amended it (a patch too: spec 043 moved this one to 1.x.1)
    expect(row).not_to be_nil
    expect(row).to include("AC-2.13").and include("spec 025")
  end

  it "records the catch-up (#105) in spec 024's 1.3.0 row and spec 025's 1.2.0 row, and in the README (spec 024 AC-9.8)" do
    docs = Pathname.new(File.expand_path("../../docs/specs", __dir__))
    text = ->(dir) { File.read(docs.join(dir, "spec.md")) }
    row = ->(dir, version) { text.call(dir).lines.find { |line| line.start_with?("| #{version} |") } }
    version = ->(dir) { Gem::Version.new(text.call(dir)[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1]) }
    mine = row.call("024-live-status", "1.3.0")
    theirs = row.call("025-reveal-results", "1.2.0")

    expect(version.call("024-live-status")).to be >= Gem::Version.new("1.3.0") # the version lines have reached the rows (later amendments may move them on)
    expect(version.call("025-reveal-results")).to be >= Gem::Version.new("1.2.0")

    expect(mine).to include("SeatStatusChannel").and include("ResultsChannel").and include("#105")
    expect(theirs).to include("spec 024").and include("ResultsChannel").and include("AC-9.4")
    expect(File.read(File.expand_path("../../README.md", __dir__))).to include("caught up").and include("ResultsChannel")
  end

  it "records spec 025's changes to spec 024 in a 1.1.0 changelog row (spec 025 AC-9.1)" do
    spec = File.read(File.expand_path("../../docs/specs/024-live-status/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| 1.1.0 |") }

    expect(spec).to match(/\*\*Version:\*\* 1\.(?:[1-9]|\d{2,})\.\d+/) # 1.1.0, or later when a later spec amended it (a patch too: spec 043 moved this one to 1.x.1)
    expect(row).not_to be_nil
    expect(row).to include("AC-2.7").and include("AC-4.1").and include("AC-4.5").and include("half stale").and include("spec 025")
  end

  # The row that mentions spec 029, and its version, which the spec's version line must have reached (the row is found by text, not by number).
  def amendment_row(path)
    spec = File.read(File.expand_path("../../docs/specs/#{path}/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 029") }
    expect(row).not_to be_nil
    version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
    expect(version).not_to be_nil
    current = spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1]
    expect(Gem::Version.new(current)).to be >= Gem::Version.new(version) # a later amendment (spec 027) moves the version line on; the row stays
    [ spec, row, version ]
  end

  # The row that mentions spec 045 (gem 0.3.0, #45), and its version, which the spec's version line must have reached.
  def row_of_045(path)
    spec = File.read(File.expand_path("../../docs/specs/#{path}/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 045") }
    expect(row).not_to be_nil
    version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
    expect(version).not_to be_nil
    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
    [ spec, row, version ]
  end

  it "records spec 045's nine order classes in spec 019's changelog (spec 045 AC-5.1)" do
    _, row, version = row_of_045("019-adjudicator-boundary")
    expect(version).to eq("1.4.0")
    expect(row).to include("AC-2.5").and include("AC-4.2").and include("nine")
  end

  it "records spec 045's reading of the next-phase notes in spec 022's changelog (spec 045 AC-5.2)" do
    _, row, version = row_of_045("022-phase-lifecycle")
    expect(version).to eq("1.11.0")
    expect(row).to include("AC-5.6").and include("D3").and include("next_movement_position").and include("#46").and include("next_phase")
  end

  it "records spec 045's paradox sentence and eleven symbols in spec 025's changelog (spec 045 AC-5.3)" do
    _, row, version = row_of_045("025-reveal-results")
    expect(version).to eq("1.4.0")
    expect(row).to include("D6").and include("AC-7.4").and include("AC-1.4").and include("AC-8.1").and include("eleven").and include("Dislodged")
  end

  it "records spec 045's reading of spec 029's Known limits in its changelog (spec 045 AC-5.4)" do
    _, row, version = row_of_045("029-gem-0.2.0")
    expect(version).to eq("1.0.2")
    expect(row).to include("Known limits").and include("0.2.0").and include("0.3.0")
  end

  it "records spec 045's reading of the six order shapes in spec 023, and of the other six kinds in spec 082 and the design system (spec 045 AC-5.5)" do
    _, row23, version23 = row_of_045("023-order-pickers")
    expect(version23).to eq("1.3.0")
    expect(row23).to include("six order shapes").and include("nine").and include("#46")

    spec82, row82, version82 = row_of_045("082-ui-glyphs")
    expect(version82).to eq("1.1.2")
    expect(row82).to include("other six kinds").and include("eight")
    expect(spec82).not_to include("The other six kinds")
    expect(spec82).to include("The other eight kinds")

    design = File.read(File.expand_path("../../docs/design-system.md", __dir__))
    expect(design).to include("the other eight kinds")
    expect(design).not_to include("the other six kinds")
  end

  it "records spec 029's retirement of the stand-in in spec 019's changelog (spec 029 AC-5.1)" do
    _, row, version = amendment_row("019-adjudicator-boundary")
    expect(version).to match(/\A1\.(?:[3-9]|\d{2,})\.0\z/) # 1.3.0, or later if another amendment came first
    expect(row).to include("FR-3").and include("AC-5.1").and include("test double").and include("RulesEngine.adjudicate").and include("load_adjudication")
  end

  it "records spec 029's reading of spec 022 in its changelog (spec 029 AC-5.2)" do
    _, row, version = amendment_row("022-phase-lifecycle")
    expect(version).to match(/\A1\.(?:[6-9]|\d{2,})\.0\z/) # the next free minor after 1.5.0
    expect(row).to include("AC-5.2").and include("next_movement_position").and include("real engine")
  end

  it "records spec 029's retirement of the practice note in spec 025's changelog (spec 029 AC-5.3)" do
    _, row, version = amendment_row("025-reveal-results")
    expect(version).to match(/\A1\.(?:[1-9]|\d{2,})\.0\z/) # 1.1.0, or 1.2.0 if the results catch-up (#105) amended spec 025 first
    expect(row).to include("D6").and include("AC-7.1").and include("AC-7.3").and include("AC-8.1").and include("AC-8.4").and include("stand_in?")
  end

  # The row that mentions spec 027, and its version, which the spec's version line must have reached (a later amendment may move it on).
  def position_editor_row(path)
    spec = File.read(File.expand_path("../../docs/specs/#{path}/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| ") && line.include?("Amended by spec 027") }
    expect(row).not_to be_nil
    version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
    [ spec, row ]
  end

  it "records spec 027's decision about saved orders in spec 022's changelog (spec 027 AC-10.1)" do
    spec, row = position_editor_row("022-phase-lifecycle")

    expect(row).to include("AC-5.1").and include("clears every seat's saved orders").and include("AC-7.13")
    expect(spec).not_to include("This spec doesn't decide that")
  end

  it "records spec 027's decision in spec 023's changelog (spec 027 AC-10.2)" do
    _, row = position_editor_row("023-order-pickers")

    expect(row).to include("AC-5.1").and include("spec 022 D4")
  end

  it "records spec 027's third caller of the status broadcast in spec 024's changelog (spec 027 AC-10.3)" do
    _, row = position_editor_row("024-live-status")

    expect(row).to include("AC-2.7(b)").and include("edit_position!").and include("AC-7.9")
  end

  it "records spec 027's position edits in spec 026's changelog (spec 027 AC-10.4)" do
    spec, row = position_editor_row("026-step-in")

    expect(row).to include("position edit").and include("Seat history")
    expect(spec).to include("spec 027")
  end

  # The row that mentions spec 028, its version, and the spec's version line, which a later amendment may have moved on.
  def resume_row(path)
    spec = File.read(File.expand_path("../../docs/specs/#{path}/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 028") }
    expect(row).not_to be_nil
    version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
    [ spec, row ]
  end

  it "records spec 028's changes to spec 021 in its changelog (spec 028 AC-8.5)" do
    spec, row = resume_row("021-create-game-join-qr")

    expect(row).to include("AC-2.1").and include("home page").and include("stranger page")
    expect(spec).to include("and the lost-seat line of spec 028")
  end

  it "records spec 028's change to spec 022's route table in its changelog (spec 028 AC-8.6)" do
    spec, row = resume_row("022-phase-lifecycle")

    expect(row).to include("FR-9").and include("GET /")
    expect(spec).to include("No order. Lists the games the request's cookies verify for")
    expect(spec).not_to include("`GET /up`, `GET /`, `GET /styleguide` | No. Static, no game data")
  end

  it "records spec 051's route in spec 022's changelog and route table (spec 051 AC-8.5)" do
    spec = File.read(File.expand_path("../../docs/specs/022-phase-lifecycle/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| 1.9.0 |") }

    expect(row).not_to be_nil
    expect(row).to include("FR-9").and include("GET /about").and include("spec 051")
    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new("1.9.0")
    expect(spec.lines.find { |line| line.start_with?("| `GET /about`") }).to include("No game data")
  end

  it "has a README section for coming back to a game (spec 028 AC-8.4)" do
    readme = File.read(File.expand_path("../../README.md", __dir__))
    section = readme[/## Coming back to a game.*?(?=\n## |\z)/m].to_s

    expect(section).to include("signed").and include("reissu").and include("TRUCEBEARER_TIME_ZONE")
  end

  # The row that mentions spec 046 (retreats, builds and disbands, #46), and its version, which the spec's version line must have reached.
  # The rows of that spec say "spec 046" and never name the older amendments by number, so the finders above keep finding their own rows.
  def row_of_046(path)
    spec = File.read(File.expand_path("../../docs/specs/#{path}/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 046") }
    expect(row).not_to be_nil
    version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
    expect(version).not_to be_nil
    expect(row).not_to include("spec 045") # the older finders pick the first row with those words, so these rows never carry them
    expect(row).not_to include("spec 029")
    expect(row).not_to include("Amended by spec 027")
    expect(row).not_to include("spec 121")
    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
    [ spec, row, version ]
  end

  it "records spec 046's replacement of the playtest's next-phase rule in spec 022's changelog (spec 046 AC-8.3)" do
    spec, row, version = row_of_046("022-phase-lifecycle")
    expect(version).to eq("1.12.0")
    expect(row).to include("D3").and include("FR-8").and include("AC-5.4").and include("next_movement_position").and include("RulesEngine.next_phase")
    expect(row).to include("retreat").and include("adjustment").and include("winner").and include("Settle it by hand")
    expect(spec).to include("Replaced by the gem's next-phase step (spec 046)")
  end

  it "records spec 046's picker for retreats, builds and disbands in spec 023's changelog (spec 046 AC-8.3)" do
    _, row, version = row_of_046("023-order-pickers")
    expect(version).to eq("1.4.0")
    expect(row).to include("D1").and include("AC-1.2").and include("AC-1.4").and include("retreats").and include("builds").and include("disbands")
    expect(row).to include("BuildChoices").and include("Duties")
  end

  it "records spec 046's third state in spec 024's changelog (spec 046 AC-8.3)" do
    _, row, version = row_of_046("024-live-status")
    expect(version).to eq("1.4.0")
    expect(row).to include("Nothing to do").and include("D2").and include("AC-2.5").and include("AC-3.2").and include("seat_statuses")
    expect(row).to include("position").and include("never an order")
  end

  it "records spec 046's row words and dislodged banner in spec 025's changelog (spec 046 AC-8.3)" do
    _, row, version = row_of_046("025-reveal-results")
    expect(version).to eq("1.5.0")
    expect(row).to include("AC-2.2").and include("D8").and include("AC-1.3").and include("AC-1.6")
    expect(row).to include("dislodged").and include("Settle it by hand").and include("Removed (no order given)")
  end

  it "records spec 046's two editor changes in spec 027's changelog (spec 046 AC-8.3)" do
    _, row, version = row_of_046("027-position-editor")
    expect(version).to eq("1.1.0")
    expect(row).to include("D3").and include("AC-5.2").and include("AC-5.5").and include("adjustment phase").and include("retreat")
    expect(row).to include("status list")
  end

  it "records spec 046's over game in spec 028's changelog (spec 046 AC-8.3)" do
    _, row, version = row_of_046("028-resume-game")
    expect(version).to eq("1.2.0")
    expect(row).to include("D1").and include("AC-7.6").and include("over").and include("last phase")
  end

  it "records spec 046's state word with no glyph in spec 082 and the design system (spec 046 AC-8.3)" do
    _, row, version = row_of_046("082-ui-glyphs")
    expect(version).to eq("1.1.3")
    expect(row).to include("Nothing to do").and include("no glyph").and include("fourteen")
  end

  # The row that mentions spec 121 (an optional game name), its version, and the spec's version line, which a later amendment may have moved on.
  def name_row(path, at_least)
    spec = File.read(File.expand_path("../../docs/specs/#{path}/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 121") }
    expect(row).not_to be_nil
    version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
    expect(Gem::Version.new(version)).to be >= Gem::Version.new(at_least)
    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
    [ spec, row ]
  end

  it "records spec 121's changes to spec 021 in its changelog (spec 121 AC-6.4)" do
    spec, row = name_row("021-create-game-join-qr", "1.6.0")

    %w[D1 AC-1.1 AC-1.4 AC-1.9 FR-9 Non-Goals].each { |item| expect(row).to include(item) }
    expect(spec).to match(/^- \[ \] \*\*AC-1\.9\*\*/)
    expect(spec).to include("| `name` | string, null |")
    expect(spec).not_to include("Add a phases table, a position column, a game name,")
  end

  it "records spec 121's changes to spec 028 in its changelog (spec 121 AC-6.4)" do
    spec, row = name_row("028-resume-game", "1.1.0")

    %w[D3 D4 D9 FR-2 AC-1.1 AC-3.2 AC-8.1].each { |item| expect(row).to include(item) }
    expect(spec).to include("#121 builds it")
    expect(spec).not_to include("A game name chosen by the host (D4). The card shows when the game started; a name is a follow-up.")
  end

  it "records spec 121's addition to the host page row of spec 022's route table in its changelog (spec 121 AC-6.4)" do
    spec, row = name_row("022-phase-lifecycle", "1.10.0")

    expect(row).to include("FR-9").and include("host page")
    expect(spec).to match(%r{`GET /games/:id/host` \| No orders\. The game's name or start date,})
  end

  it "says in the README that a game can be named when it is created (spec 121 AC-6.5)" do
    readme = File.read(File.expand_path("../../README.md", __dir__))
    section = readme[/## Coming back to a game.*?(?=\n## |\z)/m].to_s

    expect(section).to include("named when it is created").and include("shows when it started")
  end

  # The row that mentions spec 048 (absent players, #48), its version, and the spec's version line, which a later amendment may have moved on.
  # The rows say "spec 048" and never name an older amendment by number, so the finders above keep finding their own rows.
  def row_of_048(path)
    spec = File.read(File.expand_path("../../docs/specs/#{path}/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 048") }
    expect(row).not_to be_nil
    version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
    expect(version).not_to be_nil
    %w[spec\ 029 spec\ 045 spec\ 046 spec\ 121].each { |older| expect(row).not_to include(older) }
    expect(row).not_to include("Amended by spec 027")
    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
    expect(spec[/\*\*Last Updated:\*\* (\S+)/, 1]).to be >= "2026-12-01"
    [ spec, row, version ]
  end

  it "records spec 048's nullable token and held_since in spec 021's changelog (spec 048 AC-6.6)" do
    _, row, version = row_of_048("021-create-game-join-qr")
    expect(version).to eq("1.7.0")
    expect(row).to include("D1").and include("FR-2").and include("token").and include("nullable").and include("held_since").and include("unheld seat")
  end

  it "records spec 048's absent wording and the two invariants in spec 022's changelog (spec 048 AC-6.6)" do
    _, row, version = row_of_048("022-phase-lifecycle")
    expect(version).to eq("1.15.0")
    expect(row).to include("AC-1.2").and include("AC-4.13").and include("no one has joined").and include("Absent: nobody holds it")
  end

  it "records spec 048's Absent state and the snapshot on a join in spec 024's changelog (spec 048 AC-6.6)" do
    _, row, version = row_of_048("024-live-status")
    expect(version).to eq("1.6.0")
    expect(row).to include("Absent").and include("D3").and include("AC-1.5").and include("snapshot").and include("take_seat!")
  end

  it "records spec 048's notes in spec 025's changelog (spec 048 AC-6.6)" do
    _, row, version = row_of_048("025-reveal-results")
    expect(version).to eq("1.7.0")
    expect(row).to include("D6").and include("D8").and include("note").and include("Entered by the host").and include("absent")
  end

  it "records spec 048's step-in into a power nobody holds in spec 026's changelog, with AC-8.6's writers (spec 048 AC-6.6)" do
    _, row, version = row_of_048("026-step-in")
    expect(version).to eq("1.5.0")
    expect(row).to include("D7").and include("AC-1.5").and include("stranger response").and include("reissue").and include("unheld")
    expect(row).to include("AC-8.6").and include("app/models/step_in.rb").and include("app/models/game.rb").and include("app/controllers/concerns/game_access.rb")
    expect(row).to include("allowed").and include("not required")
  end

  it "records spec 048's reading of AC-5.1 and Known limits in spec 046's changelog (spec 048 AC-6.6)" do
    _, row, version = row_of_048("046-retreats-adjustments")
    expect(version).to eq("1.2.0")
    expect(row).to include("AC-5.1").and include("Known limits").and include("Absent").and include("Not submitted")
  end

  it "records spec 048's drawing of the absent glyph in spec 082's changelog (spec 048 AC-6.6)" do
    _, row, version = row_of_048("082-ui-glyphs")
    expect(version).to eq("1.2.0")
    expect(row).to include("AC-4.3").and include("AC-5.5").and include("absent").and include("shared/_seat_status")
  end

  it "has an Unreleased entry for absent players (#48) in the CHANGELOG (spec 048 AC-6.8)" do
    changelog = File.read(File.expand_path("../../CHANGELOG.md", __dir__))
    unreleased = changelog[/^## Unreleased\n.*?(?=^## )/m].to_s

    expect(unreleased).to include("#48")
    expect(unreleased.lines.grep(/#48/).size).to be >= 2 # an Added entry and a Changed line, each in its own lines
  end

  # Spec 042 (sign-in) amends three specs and the design-system catalog (spec 042 AC-11.1).
  def sign_in_row(path, at_least)
    spec = File.read(File.expand_path("../../docs/specs/#{path}/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 042") }
    expect(row).not_to be_nil
    version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
    expect(Gem::Version.new(version)).to be >= Gem::Version.new(at_least)
    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
    [ spec, row ]
  end

  it "records spec 042's header link and its stylesheet limit in spec 020's changelog (spec 042 AC-11.1, AC-9.5)" do
    spec, row = sign_in_row("020-base-stylesheet", "2.2.0")

    expect(row).to include("FR-1").and include("header").and include("34 KB").and include("34,816")
    expect(spec).to include("Weigh at most 34 KB (34,816 bytes)")
    expect(spec).to include("Total stylesheet weight at most 34 KB uncompressed (FR-1).")
  end

  it "records spec 042's new routes in spec 022's route table and changelog (spec 042 AC-11.1)" do
    spec, row = sign_in_row("022-phase-lifecycle", "1.13.0")

    expect(row).to include("FR-9").and include("/sign-in").and include("/account")
    expect(spec).to match(%r{`GET /sign-in`, `GET /account`.*\| No game data})
  end

  it "records that spec 121's name cleaning now lives in CleanName, in its changelog (spec 042 AC-11.1, AC-11.3)" do
    spec, row = sign_in_row("121-game-name", "1.0.2")

    expect(row).to include("CleanName").and include("clean_name")
    expect(spec).to include("CleanName")
  end

  # Spec 047 AC-9.3: each older spec this feature changes has a changelog row naming it and the criteria it changed. The row is found by
  # the text "spec 047", and the spec's version line has reached it.
  {
    "022-phase-lifecycle" => %w[D3 AC-4.12 AC-4.3 AC-2.12 FR-9 AC-7.8 AC-6.4],
    "024-live-status" => %w[D3 AC-2.7b D10 FR-7 AC-9.4],
    "025-reveal-results" => %w[D2 AC-1.8 AC-4.6 D8],
    "026-step-in" => %w[D1 D2 D10 AC-5.1 D11],
    "027-position-editor" => %w[D4 D1],
    "046-retreats-adjustments" => %w[D11 AC-7.5 D3]
  }.each do |dir, items|
    it "records spec 047's changes to #{dir} in its changelog (spec 047 AC-9.3)" do
      spec = File.read(File.expand_path("../../docs/specs/#{dir}/spec.md", __dir__))
      row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 047") }

      expect(row).not_to be_nil
      items.each { |item| expect(row).to include(item) }
      version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
      expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
    end
  end

  # Spec 050 AC-9.3: each older spec this feature changes has a changelog row naming it and the criteria it changed. The row is found by the text "spec 050",
  # and the spec's version line has reached it. The rows say "spec 050" and never name an older amendment by number, so the finders above keep finding
  # their own rows (they take the first row that holds their words, and this row is the newest).
  def row_of_050(path)
    spec = File.read(File.expand_path("../../docs/specs/#{path}/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 050") }
    expect(row).not_to be_nil
    version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
    expect(version).not_to be_nil
    [ "spec 028", "spec 029", "spec 042", "spec 045", "spec 046", "spec 047", "spec 048", "spec 121", "Amended by spec 027" ].each { |older| expect(row).not_to include(older) }
    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
    expect(spec[/\*\*Last Updated:\*\* (\S+)/, 1]).to be >= "2026-12-01"
    [ spec, row, version ]
  end

  it "records spec 050's draw and its four routes in spec 022's changelog and route table (spec 050 AC-9.3)" do
    spec, row, version = row_of_050("022-phase-lifecycle")

    expect(version).to eq("1.17.0")
    %w[D1 FR-9 AC-4.12].each { |item| expect(row).to include(item) }
    expect(row).to include("draw").and include("history")
    expect(spec.lines.find { |line| line.start_with?("| `GET /games/:id/history`") }).to include("No order")
    expect(spec.lines.find { |line| line.start_with?("| `GET /games/:id/phases/:n/replaced/:reopening`") }).to include("No order")
    expect(spec.lines.find { |line| line.start_with?("| `GET` and `POST /games/:id/host/phases/:n/draw`") }).to include("count")
    expect(spec).to include("An open phase is also removed, with everything in it, when the host declares a draw")
  end

  it "records spec 050's third caller of the results broadcast in spec 024's changelog and AC-2.7 (spec 050 AC-9.3)" do
    spec, row, version = row_of_050("024-live-status")

    expect(version).to eq("1.7.0")
    %w[AC-2.7 AC-9.7].each { |item| expect(row).to include(item) }
    expect(row).to include("broadcast_results_refresh").and include("declare_draw!")
    expect(spec.lines.find { |line| line.start_with?("- [ ] **AC-2.7**") }).to include("declare_draw!")
  end

  it "records spec 050's link back to the history and its third caller in spec 025's changelog (spec 050 AC-9.3)" do
    spec, row, version = row_of_050("025-reveal-results")

    expect(version).to eq("1.8.0")
    %w[D7 D3 AC-4.6 AC-6.4].each { |item| expect(row).to include(item) }
    expect(row).to include("history").and include("declare_draw!")
    expect(spec[/^\*\*D7\..*$/]).to include("link back to the game's history")
    expect(spec[/^\*\*D3\..*$/]).to include("Game#declare_draw!")
    expect(spec.lines.find { |line| line.start_with?("- [ ] **AC-4.6**") }).to include("declare_draw!")
  end

  it "records spec 050's move of the host page's History and the draw's rows in spec 026's changelog (spec 050 AC-9.3)" do
    spec, row, version = row_of_050("026-step-in")

    expect(version).to eq("1.6.0")
    %w[D6 D11 AC-11.1].each { |item| expect(row).to include(item) }
    expect(row).to include("never deleted").and include("draw").and include("history page")
    expect(spec[/^\*\*D11\..*$/]).to include("moved to the game's history page")
    expect(spec.lines.find { |line| line.start_with?("| `step_ins`") }).to include("a draw")
  end

  it "records spec 050's move of the host page's History in spec 027's changelog (spec 050 AC-9.3)" do
    spec, row, version = row_of_050("027-position-editor")

    expect(version).to eq("1.4.0")
    expect(row).to include("D4").and include("history page").and include("host-only")
    expect(spec).to include("Since 1.3.0 the list is on the game's history page")
  end

  it "records spec 050's standings and draw as built in the game-end spec's changelog (spec 050 AC-9.3)" do
    spec, row, version = row_of_050("046-retreats-adjustments")

    expect(version).to eq("1.3.0")
    %w[D11 AC-7.5 Non-Goals].each { |item| expect(row).to include(item) }
    expect(row).to include("#50").and include("playing on after a win").and include("the table agreed a draw")
    expect(spec[/^\*\*D11\..*$/]).to include("the host's draw are built")
    expect(spec.lines.find { |line| line.start_with?("- [ ] **AC-7.5**") }).to include("a game ended by a draw")
  end

  it "records spec 050's draw, replaced results and history page in the reopening spec's changelog (spec 050 AC-9.3)" do
    spec, row, version = row_of_050("047-reopen-phase")

    expect(version).to eq("1.2.0")
    %w[D2 D4 D9 D10 D12 FR-3 AC-3.9 AC-3.10 AC-5.3 AC-6.5 AC-8.1].each { |item| expect(row).to include(item) }
    expect(row).to include("Known limits").and include("two pages").and include("draw")
    expect(spec[/^\*\*D2\..*$/]).to include("A draw removes the open phase the same way")
    expect(spec[/^\*\*D4\..*$/]).to include("two pages")
    expect(spec[/^\*\*D9\..*$/]).to include("The table agreed a draw after this phase")
    expect(spec[/^\*\*D12\..*$/]).to include("history page")
    expect(spec.lines.find { |line| line.start_with?("- [ ] **AC-3.10**") }).to include("the draw")
    expect(spec.lines.find { |line| line.start_with?("- [ ] **AC-6.5**") }).to include("replaced results page")
    expect(spec.lines.find { |line| line.start_with?("- [ ] **AC-5.3**") }).to include("history page")
    expect(spec.lines.find { |line| line.start_with?("- [ ] **AC-8.1**") }).to include("history page")
  end

  it "says in the code comments that a draw also moves the rows of a removed phase (spec 050 AC-9.3)" do
    %w[step_in reissue position_edit].each do |name|
      source = File.read(File.expand_path("../../app/models/#{name}.rb", __dir__))
      expect(source).to match(/reopening[^\n]*or a draw/i), name
    end
  end

  it "records spec 050's own patch after the build in its changelog and text (spec 050 AC-9.3)" do
    spec = File.read(File.expand_path("../../docs/specs/050-history-end-game/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| 1.0.2 |") }

    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new("1.0.2")
    expect(row).to include("AC-4.2").and include("D5").and include("no change of behavior")
    expect(spec.lines.find { |line| line.start_with?("- [ ] **AC-4.2**") }).to include("It holds 2 saved orders and 1 step-in.")
    expect(spec[/^\*\*D5\..*$/]).to include("can be taken back by opening the latest revealed phase again")
  end

  it "records spec 050's patch after board drift merged in its changelog, text and plan (spec 050 D4, AC-2.7)" do
    dir = File.expand_path("../../docs/specs/050-history-end-game", __dir__)
    spec = File.read(File.join(dir, "spec.md"))
    plan = File.read(File.join(dir, "plan.md"))
    row = spec.lines.find { |line| line.start_with?("| 1.0.3 |") }

    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new("1.0.3") # later patches move the version on
    expect(row).to include("#49").and include(":board_flag").and include("no note").and include("host-only lines")
    expect(spec[/^- \*The merge point\..*$/]).to include(":board_flag").and include("no note")
    expect(plan).to include("board_flag: 2, position_edit: 3, reveal: 4, reopening: 5, draw: 5").and include("board_flag_history")
    expect(plan).not_to include("position_edit: 2, reveal: 3")
  end

  it "says in the CHANGELOG's #50 entry that board flags are listed in the history (spec 050)" do
    changelog = File.read(File.expand_path("../../CHANGELOG.md", __dir__))
    entry = changelog.lines.find { |line| line.include?("The game history and ending a game (#50)") }

    expect(entry).to include("board flag")
  end

  it "says in the history route's secrecy note that a flag shows as a power, a time and how it ended, and never a note (spec 050)" do
    why = File.read(File.expand_path("../support/secrecy_routes.rb", __dir__))[/"GET \/games\/:public_id\/history" =>.*$/]

    expect(why).to include("board flag").and include("never a note")
  end

  it "has the game history and ending a game under Unreleased in the CHANGELOG, in its own lines (spec 050 AC-9.4)" do
    changelog = File.read(File.expand_path("../../CHANGELOG.md", __dir__))
    unreleased = changelog[/## Unreleased.*?(?=\n## \d)/m].to_s

    expect(unreleased).to include("The game history and ending a game (#50)")
    expect(unreleased).to include("history page").and include("draw")
    expect(unreleased[/^### Changed.*?(?=\n### |\z)/m].to_s).to include("History").and include("#50")
  end

  it "records the reopening in the CHANGELOG under Unreleased, in its own lines (spec 047 AC-9.4)" do
    changelog = File.read(File.expand_path("../../CHANGELOG.md", __dir__))
    unreleased = changelog[/## Unreleased.*?(?=\n## \d)/m].to_s

    expect(unreleased).to include("#47")
    expect(unreleased).to include("reopen")
  end

  # Spec 049 AC-9.3: each older spec this feature changes has a changelog row naming it and the decisions it changed.
  {
    "022-phase-lifecycle" => %w[FR-9 board-flag],
    "027-position-editor" => %w[D3],
    "047-reopen-phase" => %w[D2 D5 D12 drift_flags]
  }.each do |dir, items|
    it "records spec 049's changes to #{dir} in its changelog (spec 049 AC-9.3)" do
      spec = File.read(File.expand_path("../../docs/specs/#{dir}/spec.md", __dir__))
      row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 049") }

      expect(row).not_to be_nil
      items.each { |item| expect(row).to include(item) }
      version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
      expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
    end
  end

  it "adds spec 049's two routes to spec 022's route table (spec 049 AC-9.3)" do
    spec = File.read(File.expand_path("../../docs/specs/022-phase-lifecycle/spec.md", __dir__))

    expect(spec).to match(%r{`POST /games/:id/phases/:n/board-flag`, `POST /games/:id/host/phases/:n/board-flags/:id/dismiss` \| No orders})
  end

  it "records the board check in the CHANGELOG under Unreleased, in its own lines (spec 049 AC-9.4)" do
    changelog = File.read(File.expand_path("../../CHANGELOG.md", __dir__))
    unreleased = changelog[/## Unreleased.*?(?=\n## \d)/m].to_s

    expect(unreleased).to include("#49")
    expect(unreleased).to include("doesn't match the table")
  end

  it "records spec 044's changes to specs 042, 022, 026, 028 and 048 in changelog rows, and its route in spec 022's table (spec 044 AC-10.4)" do
    docs = Pathname.new(File.expand_path("../../docs/specs", __dir__))
    text = ->(dir) { File.read(docs.join(dir, "spec.md")) }
    row = ->(dir) { text.call(dir).lines.find { |line| line.start_with?("| ") && line.include?("spec 044") } }
    version = ->(dir) { Gem::Version.new(text.call(dir)[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1]) }
    rows = { "042-sign-in" => %w[D1 D7 D14 AC-8.5], "022-phase-lifecycle" => %w[D9 reissue], "026-step-in" => %w[D5 D6 step-in],
             "028-resume-game" => %w[D2 seat_of], "048-absent-players" => %w[D7 D9 held_since] }

    rows.each do |dir, mentions|
      line = row.call(dir)
      expect(line).not_to be_nil, dir
      mentions.each { |item| expect(line).to include(item), "#{dir}: #{item}" }
      expect(version.call(dir)).to be >= Gem::Version.new(line[/\A\| (\d+\.\d+\.\d+) \|/, 1]), dir
    end
    expect(text.call("022-phase-lifecycle")).to include("`POST /games/:id/seat/claim` | No orders")
  end

  it "records claiming a seat in the CHANGELOG under Unreleased, in its own lines (spec 044 AC-10.5)" do
    changelog = File.read(File.expand_path("../../CHANGELOG.md", __dir__))
    unreleased = changelog[/## Unreleased.*?(?=\n## \d)/m].to_s

    expect(unreleased).to include("#44").and include("claim")
    expect(File.read(File.expand_path("../../README.md", __dir__))).to include("Claiming a seat")
  end

  # Spec 181 AC-6.1: claimed seats are listed on the home page without a cookie. Specs 044, 028 and 043 each carry one row for it, found by the text
  # "spec 181", the old sentences are gone from the body of spec 044 and 028, and the README and CHANGELOG say it. The rows never name an older
  # amendment by number, so the finders above keep finding their own rows.
  it "records claimed seats on the home page in specs 044, 028 and 043, the README and the CHANGELOG (spec 181 AC-6.1)" do
    docs = Pathname.new(File.expand_path("../../docs/specs", __dir__))
    text = ->(dir) { File.read(docs.join(dir, "spec.md")) }
    rows = { "044-claim-seat" => [ "1.1.0", %w[D12 AC-8.1 FR-5 #181] ], "028-resume-game" => [ "1.5.0", %w[D2 AC-3.7 seat_of #181] ],
             "043-host-accounts" => [ "1.1.1", %w[D6 D10 #181] ] }

    rows.each do |dir, (version, mentions)|
      line = text.call(dir).lines.find { |l| l.start_with?("| #{version} |") }
      expect(line).not_to be_nil, dir
      expect(line).to include("Amended by spec 181"), dir
      mentions.each { |item| expect(line).to include(item), "#{dir}: #{item}" }
      expect(text.call(dir).lines.count { |l| l.start_with?("| ") && l.include?("spec 181") }).to eq(1), dir
      expect(Gem::Version.new(text.call(dir)[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version), dir
    end
    [ "Then that game is not listed", "A game the browser has no cookie of is never listed by the account", "left to a later Issue", "`ResumableGames` is not edited",
     "The home page lists a claimed seat only for a game a cookie", "Claimed seats on the home page (D12).", "on the home page or anywhere" ].each do |old|
      expect(text.call("044-claim-seat")).not_to include(old), old
    end
    expect(text.call("028-resume-game")).not_to include("is never listed by the account")

    changelog = File.read(File.expand_path("../../CHANGELOG.md", __dir__))
    expect(changelog[/## Unreleased.*?(?=\n## \d)/m].to_s).to include("#181")
    readme = File.read(File.expand_path("../../README.md", __dir__))
    expect(readme[/## Coming back to a game.*?(?=\n## )/m].to_s).to include("claimed seat")
    expect(readme[/\*\*Claiming a seat\.\*\*.*$/].to_s).to include("home page")
  end

  # The bug fixes of #168 and #175 amend one spec each. The rows are found by their Issue number, so the finders above that look for "spec 049" or
  # "spec 050" keep finding their own rows, and each spec's version line has reached its row.
  def row_of_issue(dir, issue)
    spec = File.read(File.expand_path("../../docs/specs/#{dir}/spec.md", __dir__))
    row = spec.lines.find { |line| line.start_with?("| ") && line.include?(issue) }
    expect(row).not_to be_nil
    version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
    expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
    [ spec, row ]
  end

  it "records in spec 047's changelog and D10 that the checks under the reopening's lock read uncached (#168)" do
    spec, row = row_of_issue("047-reopen-phase", "#168")

    expect(row).to include("D10").and include("uncached")
    expect(spec).to match(/\*\*D10\.[^\n]*read uncached/)
  end

  it "records in spec 050's changelog and D7 that a draw in a retreat phase counts the capture, and drops the limit that said it did not (#175)" do
    spec, row = row_of_issue("050-history-end-game", "#175")

    expect(row).to include("D7").and include("AC-3.6").and include("Known limit")
    expect(spec[/\*\*D7\..*?(?=\*\*D8\.)/m]).to include("change of ownership")
    expect(spec).to include("**AC-3.6**")
    expect(spec).not_to include("shows the centers as that phase's position holds them")
    expect(spec[/## Known limits.*/m]).to include("retreat that was never played")
  end

  it "records the reveal screen's flag warning in spec 049's and spec 022's changelogs (#171)" do
    spec49, row49 = row_of_issue("049-board-drift", "#171")
    expect(row49).to start_with("| 0.5.0 |")
    expect(row49).to include("Open Question 1").and include("D4").and include("D5").and include("D9").and include("AC-3.4").and include("return_to")
    expect(row49).not_to match(/spec \d{3}/) # no older spec by number: the finders for "spec 043" and the rest keep finding their own rows
    expect(spec49[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1]).to eq("0.5.0")
    expect(spec49).to match(/\*\*AC-3\.4\*\*[^\n]*the host's reveal page/)
    expect(spec49).to include("built by #171")

    spec22, row22 = row_of_issue("022-phase-lifecycle", "#171")
    expect(row22).to start_with("| 1.20.0 |")
    expect(row22).to include("reveal").and include("no-store")
    expect(row22).not_to match(/spec \d{3}/)
    expect(spec22[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1]).to eq("1.20.0")
  end

  it "lists the reveal screen as a place the drift flag is drawn, and notes the flag in the reveal's secrecy classification (#171)" do
    doc = File.read(File.expand_path("../../docs/design-system.md", __dir__))
    row = doc.lines.find { |l| l.include?("`.drift-flag`") && l.include?("#49") && l.match?(/built/i) }
    expect(row).to include("board_flags/_drift_flag").and include("reveal screen").and include("#171")

    routes = File.read(File.expand_path("../support/secrecy_routes.rb", __dir__))
    expect(routes.lines.find { |l| l.include?("GET /games/:public_id/host/phases/:number/reveal") }).to include("spec 171")
    expect(routes.lines.find { |l| l.include?("board-flags/:id/dismiss") }).to include("return_to").and include("spec 171")

    changelog = File.read(File.expand_path("../../CHANGELOG.md", __dir__))
    expect(changelog[/## Unreleased.*?(?=\n## \d)/m].to_s).to include("#171")
  end

  # Spec 043 AC-11.1: the host is an account now, and fourteen older specs say "the host cookie" or "the host link". Each has one changelog row, found by the
  # text "spec 043", at the next free version for it, and the spec's version line has reached it. The rows name the sections they change and no older
  # amendment by number, so the finders above keep finding their own rows.
  {
    "021-create-game-join-qr" => { items: %w[AC-1.7 FR-8 D1], minor: true },
    "022-phase-lifecycle" => { items: %w[FR-9 AC-2.12 AC-4.4], minor: true },
    "023-order-pickers" => { items: %w[AC-1.7] },
    "024-live-status" => { items: %w[no-cache] },
    "026-step-in" => { items: %w[host] },
    "027-position-editor" => { items: %w[host] },
    "028-resume-game" => { items: %w[D5 D6 D10], minor: true },
    "042-sign-in" => { items: %w[D14 AC-8.5 D2 AC-1.2 AC-1.10 AC-4.8 D12], minor: true },
    "046-retreats-adjustments" => { items: %w[AC-7.6] },
    "047-reopen-phase" => { items: %w[host] },
    "048-absent-players" => { items: %w[host] },
    "049-board-drift" => { items: %w[host] },
    "050-history-end-game" => { items: %w[host] },
    "121-game-name" => { items: %w[AC-2.3 AC-4.1 AC-4.2] }
  }.each do |dir, details|
    it "records spec 043's host accounts in #{dir}'s changelog (spec 043 AC-11.1)" do
      spec = File.read(File.expand_path("../../docs/specs/#{dir}/spec.md", __dir__))
      row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 043") }

      expect(row).not_to be_nil
      expect(row).to include("Amended by spec 043 (host accounts, #43)")
      details[:items].each { |item| expect(row).to include(item) }
      expect(spec.lines.count { |line| line.start_with?("| ") && line.include?("spec 043") }).to eq(1)

      version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
      expect(version).not_to be_nil
      expect(version.end_with?(".0")).to eq(details[:minor] ? true : false) # a minor for the specs whose text changes, a patch for the others
      expect(spec.lines.count { |line| line.start_with?("| #{version} |") }).to eq(1)
      expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
      expect(spec[/\*\*Last Updated:\*\* (\S+)/, 1]).to be >= row[/\A\| \S+ \| (\S+) \|/, 1] # ISO dates, so strings compare in order
    end
  end

  it "has an Unreleased entry for host accounts (#43) in the CHANGELOG, in its own lines (spec 043 AC-11.1)" do
    changelog = File.read(File.expand_path("../../CHANGELOG.md", __dir__))
    unreleased = changelog[/## Unreleased.*?(?=\n## \d)/m].to_s

    expect(unreleased.lines.grep(/#43/).size).to be >= 2 # an Added entry and a Changed line
    expect(unreleased).to include("games:assign").and include(".empty-state")
    expect(unreleased).to include("TRUCEBEARER_PASSPHRASE").and include("optional")
  end
end

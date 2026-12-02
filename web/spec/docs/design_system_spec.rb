require "spec_helper"
require_relative "../support/stylesheets"

RSpec.describe "The design-system document (AC-9.1, 9.2)" do
  path = File.expand_path("../../docs/design-system.md", __dir__)
  doc = File.exist?(path) ? File.read(path) : ""

  it "exists" do
    expect(File).to exist(path)
  end

  it "has the six parts the screens build to (AC-9.1)" do
    [ "## Palette", "## Power colors", "## Type", "## Units and supply centers", "## Helpers", "## Component catalog" ].each do |heading|
      expect(doc).to include(heading)
    end
  end

  it "names every color token with its hex value on the same line (AC-9.2)" do
    Stylesheets.color_tokens.each do |name, hex|
      line = doc.lines.find { |l| l.include?("`#{name}`") && l.downcase.include?(hex.downcase) }
      expect(line).not_to be_nil, "#{name} #{hex} is not on one line of docs/design-system.md"
    end
  end

  it "says the power values are fixed and that no edition was consulted (AC-4.6)" do
    expect(doc).to include("decision 42")
    expect(doc).to match(/fixed/i)
    expect(doc).to include("sampled, traced or looked up")
    expect(doc).to match(/no edition was consulted/i)
  end

  it "lists the four components of Issue 21 as built, with their classes and helpers (AC-9.6)" do
    %w[.join-code .qr-card .power-tile .host-section].each do |klass|
      line = doc.lines.find { |l| l.include?("`#{klass}`") && l.include?("#21") && l.match?(/built/i) }
      expect(line).not_to be_nil, "no catalog line names #{klass} with #21 and built"
    end
    %w[join_code_text qr_card power_tiles].each { |helper| expect(doc).to include(helper) }
  end

  it "lists the three components of Issue 22 as built, with their classes and partials (spec 022 AC-8.5)" do
    %w[.phase-header .banner .confirm].each do |klass|
      line = doc.lines.find { |l| l.include?("`#{klass}`") && l.include?("#22") && l.match?(/built/i) }
      expect(line).not_to be_nil, "no catalog line names #{klass} with #22 and built"
    end
    %w[phases/_header shared/_banner shared/_confirm].each { |partial| expect(doc).to include(partial) }
  end

  it "lists the parts of Issue 51 as built, with their classes and partials (spec 051 AC-6.2)" do
    { ".prose" => nil, ".key-value" => nil, ".app-footer" => "shared/_footer" }.each do |klass, partial|
      line = doc.lines.find { |l| l.include?("`#{klass}`") && l.include?("#51") && l.match?(/built/i) }
      expect(line).not_to be_nil, "no catalog line names #{klass} with #51 and built"
      expect(line).to include(partial) if partial
    end
  end

  it "lists the parts of Issue 23 as built, with their classes and partials (spec 023 AC-6.5)" do
    %w[.unit-row .picker .submit-bar].each do |klass|
      line = doc.lines.find { |l| l.include?("`#{klass}`") && l.include?("#23") && l.match?(/built/i) }
      expect(line).not_to be_nil, "no catalog line names #{klass} with #23 and built"
    end
    expect(doc.lines.find { |l| l.include?("`.picker__draft`") }).not_to be_nil
    expect(doc.lines.find { |l| l.include?("`.save-status`") }).not_to be_nil
    %w[seat_orders/_unit_row order_pickers/_draft seat_orders/_submit_bar shared/_save_status].each { |partial| expect(doc).to include(partial) }
  end

  it "lists the seat status of Issue 24 as built, with its class, helper and partials (spec 024 AC-8.1)" do
    line = doc.lines.find { |l| l.include?("`.seat-status`") && l.include?("#24") && l.match?(/built/i) }

    expect(line).not_to be_nil, "no catalog line names .seat-status with #24 and built"
    expect(line).to include("seat_status").and include("shared/_seat_status").and include("phases/_status")
  end

  it "lists the results parts of Issue 25 as built, with their classes and partials (spec 025 AC-8.1)" do
    %w[.result-row .outcome-tag .result-group].each do |klass|
      line = doc.lines.find { |l| l.include?("`#{klass}`") && l.include?("#25") && l.match?(/built/i) }
      expect(line).not_to be_nil, "no catalog line names #{klass} with #25 and built"
    end
    expect(doc).to include("results/_outcome_tag").and include("results/_row").and include("results/_group").and include("results/_section")
  end

  it "lists the game card of Issue 28 as built, with its class, partial and words" do
    line = doc.lines.find { |l| l.include?("`.game-card`") && l.include?("#28") && l.match?(/built/i) }

    expect(line).not_to be_nil, "no catalog line names .game-card with #28 and built"
    expect(line).to include("home/_game_card").and include("game_started").and include("#121").and include("Name or start date, phase header, your power")
  end

  it "lists the segmented toggle of Issue 27 as built, with its class and partial (spec 027 AC-10.6)" do
    line = doc.lines.find { |l| l.include?("`.segmented`") && l.include?("#27") && l.match?(/built/i) }

    expect(line).not_to be_nil, "no catalog line names .segmented with #27 and built"
    expect(line).to include("shared/_segmented")
  end

  it "lists the notice page as built by #42, names the account link in the header, and answers the manifest's revisit note (spec 042 AC-11.2)" do
    row = doc.lines.find { |line| line.start_with?('| "Check your email" page |') }
    expect(row).to include("#42").and include("(built)")
    expect(doc).to include("`.app-header__link`")
    expect(doc).to match(/revisited when sign-in \(#42\) landed/)
    expect(doc).not_to include("Revisit it when sign-in (#42) lands")
  end

  it "lists the adjustment counter of Issue 46 as built, and the parts it shares as used by retreats, builds and disbands (spec 046 AC-8.2)" do
    line = doc.lines.find { |l| l.include?("`.adjust-count`") && l.include?("#46") && l.match?(/built/i) }

    expect(line).not_to be_nil, "no catalog line names .adjust-count with #46 and built"
    expect(line).to include("seat_orders/_adjust_count").and include("Build 2").and include("Disband 1")
    expect(doc.lines.find { |l| l.include?("`.adjust-count`") && l.match?(/\| #46\s*\|\s*$/) }).to be_nil # no longer a row of the 1.0 table

    %w[.unit-row .picker].each do |klass|
      row = doc.lines.find { |l| l.include?("`#{klass}`") && l.include?("#23") }
      expect(row).to include("retreats, builds and disbands"), "the #{klass} row does not say retreats, builds and disbands use it"
    end
  end

  it "lists the changed marker of Issue 47 as built, with its partial (spec 047 AC-9.2)" do
    line = doc.lines.find { |l| l.include?("`.changed-marker`") && l.include?("#47") && l.match?(/built/i) }

    expect(line).not_to be_nil, "no catalog line names .changed-marker with #47 and built"
    expect(line).to include("results/_changed_marker")
    expect(doc.lines.find { |l| l.include?("`.changed-marker`") && l.match?(/\| #47\s*\|\s*$/) }).to be_nil # no longer a row of the 1.0 table
  end

  it "lists the timeline, the event log and the supply-center table of Issue 50 as built, with their partials (spec 050 AC-9.2)" do
    {
      "`.timeline`" => "histories/_timeline", "`.event-log`" => "histories/_event_log", "`.sc-table`" => "shared/_standings"
    }.each do |klass, partial|
      line = doc.lines.find { |l| l.start_with?("|") && l.include?(klass) && l.include?("#50") && l.match?(/built/i) }

      expect(line).not_to be_nil, "no catalog line names #{klass} with #50 and built"
      expect(line).to include(partial)
      expect(doc.lines.find { |l| l.include?(klass) && l.match?(/\| #50\s*\|\s*$/) }).to be_nil # no longer a row of the 1.0 table
    end
  end

  it "lists the board check and the drift flag of Issue 49 as built, with their partials, and the 1.0 table no longer holds the drift row (spec 049 AC-9.1)" do
    check = doc.lines.find { |l| l.include?("`.board-check`") && l.include?("#49") && l.match?(/built/i) }
    flag = doc.lines.find { |l| l.include?("`.drift-flag`") && l.include?("#49") && l.match?(/built/i) }
    static = doc.lines.find { |l| l.include?("`.unit-row--static`") && l.include?("#49") && l.match?(/built/i) }

    expect(check).to include("board_flags/_check").and include("board_flags/_form").and include("BoardCheckHelper")
    expect(flag).to include("board_flags/_drift_flag")
    expect(static).not_to be_nil
    expect(doc.lines.find { |l| l.include?("Drift check") && l.include?("designed with decision #35") }).to be_nil
  end

  it "says the seat state \"Nothing to do\" is a word with no glyph (spec 046 AC-8.2)" do
    seat_status = doc.lines.find { |l| l.include?("`.seat-status`") && l.include?("#24") }
    expect(seat_status).to include("Nothing to do").and include("no glyph")

    glyphs = doc[/### Glyphs \(#82\).*?(?=\n### |\n## |\z)/m].to_s
    expect(glyphs).to include("Nothing to do").and include("no glyph")
  end

  it "lists the absent seat state of Issue 48 as built, with four states in the seat status row, and says where the absent glyph is drawn (spec 048 AC-6.2)" do
    line = doc.lines.find { |l| l.include?("`.seat-status__absent`") && l.include?("#48") && l.match?(/built/i) }

    expect(line).not_to be_nil, "no catalog line names .seat-status__absent with #48 and built"
    expect(line).to include("Absent").and include("shared/_seat_status")
    expect(doc[/### 1\.0 screens.*?(?=\n### |\n## |\z)/m].to_s).not_to include("seat-status__absent") # it moved out of the 1.0 table

    seat_status = doc.lines.find { |l| l.include?("`.seat-status`") && l.include?("#24") }
    expect(seat_status).to include("four states").and include("Absent")

    glyphs = doc[/### Glyphs \(#82\).*?(?=\n### |\n## |\z)/m].to_s
    absent = glyphs.lines.find { |l| l.start_with?("| `absent`") }
    expect(absent).to include("shared/_seat_status").and include("style guide")
    expect(absent).not_to include("no page draws it yet")
  end

  it "lists the absence note of Issue 48 as built markup with no rule of its own (spec 048 D6)" do
    line = doc.lines.find { |l| l.include?("`.absence-note`") && l.include?("#48") && l.match?(/built/i) }

    expect(line).not_to be_nil, "no catalog line names .absence-note with #48 and built"
    expect(line).to include("results/_absence_note").and include("Markup only").and include("text-muted")
  end

  it "lists the empty state of #43 as built, and describes it as a muted sentence in the game card's box with no glyph (spec 043 AC-11.1, D7)" do
    row = doc.lines.find { |l| l.start_with?("| Empty state |") }
    expect(row).to include("`.empty-state`").and include("#43 (built)")
    expect(row).not_to match(/\| #43 \|/)

    paragraph = doc.lines.find { |l| l.start_with?("**Empty state (#43):**") }
    expect(paragraph).not_to be_nil, "no paragraph describes .empty-state"
    expect(paragraph).to include("`.empty-state`").and include("muted sentence").and include("game card's box")
    expect(paragraph).to include("no glyph").and include("home page")
    expect(doc.index("**Account link (#42):**")).to be < doc.index("**Empty state (#43):**")
    expect(doc.index("**Empty state (#43):**")).to be < doc.index("### Playtest screens")
  end

  it "names the page frame's parts and the style guide's App frame section in the shell line (#83)" do
    shell = doc.lines.find { |l| l.start_with?("**Already built, restyled by the re-theme:**") }

    expect(shell).to include("`.app-column`", "`.app-header__name`", "`.app-header__link`", "`.app-actions__inner`", "App frame")
  end

  it "marks the choices and the field error as base parts that no screen uses yet (#83)" do
    line = doc.lines.find { |l| l.start_with?("**Base parts no screen uses yet (#83):**") }

    expect(line).not_to be_nil, "no paragraph marks the unused base parts"
    expect(line).to include("`.choices`", "`.choice`", "`.choice--disabled`", "`.field__error`")
  end

  it "folds the game cards list and the claim card into the game card row (#83)" do
    line = doc.lines.find { |l| l.include?("`.game-card`") && l.include?("#28") }

    expect(line).to include("`.game-cards`").and include("#181").and include("Claim it to keep hosting it.")
  end

  it "says the absence note is shown in the Results section, and that the notes-only partials add no component (#83)" do
    note = doc.lines.find { |l| l.include?("`.absence-note`") && l.include?("#48") }
    expect(note).to include("Results section")

    paragraph = doc.lines.find { |l| l.start_with?("**Built from catalogued parts (#83):**") }
    expect(paragraph).not_to be_nil, "no paragraph names the partials that add no component"
    expect(paragraph).to include("shared/_game_over", "shared/_lost_seat", "hosts/_seat_row", "step_ins/_entry", "histories/_removed_lines")
  end

  it "describes the glyph kinds that follow the four with an outcome, as the other eight kinds" do
    expect(doc).to include("the other eight kinds")
    expect(doc).not_to include("the other six kinds")
  end

  it "lists the reveal screen as a place the drift flag is drawn" do
    row = doc.lines.find { |l| l.include?("`.drift-flag`") && l.include?("#49") && l.match?(/built/i) }
    expect(row).to include("board_flags/_drift_flag").and include("reveal screen").and include("#171")
  end
end

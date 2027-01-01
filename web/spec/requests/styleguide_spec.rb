require "rails_helper"
require_relative "../support/stylesheets"

RSpec.describe "Style guide", type: :request do
  components = %w[button link list field choice power-badge heading-text unit-icon supply-center-icon mono-text
                join-code qr-card power-tile host-section callout turn-block phase-header banner confirm adjust-count unit-row picker submit-bar seat-status results segmented game-card prose key-value app-footer board-check drift-flag notice-page glyph changed-marker timeline event-log sc-table empty-state app-frame board-map board-words fold]
  # The documented pairs other than the power pairs.
  non_power_pair_count = Contrast::DOCUMENTED_PAIRS.size

  def flag = Rails.configuration.x.styleguide

  around do |example|
    original = flag
    example.run
  ensure
    Rails.configuration.x.styleguide = original
  end

  describe "where it is available" do
    before { get "/styleguide" }

    let(:page) { Nokogiri::HTML5(response.body) }

    it "responds with 200 and one section for each component" do
      expect(response).to have_http_status(:ok)
      expect(page.css("section[data-component]").map { |s| s["data-component"] }).to match_array(components)
    end

    it "shows the notice page with a form built from .field and .button" do
      section = page.at_css("section[data-component=notice-page]")

      expect(section.at_css(".notice-page h3, .notice-page h1, .notice-page h2")).to be_present
      expect(section.at_css(".notice-page .field input.control")).to be_present
      expect(section.at_css(".notice-page .button")).to be_present
    end

    it "shows every glyph, grouped, with its Tabler file" do
      section = page.at_css("section[data-component=glyph]")
      names = GlyphHelper::GLYPH_FILES.keys

      expect(section.css("svg.glyph").map { |svg| svg["class"].split.last }).to include(*names.map { |n| "glyph--#{n.tr('_', '-')}" })
      expect(section.css("li").map(&:text).join(" ")).to include(*GlyphHelper::GLYPH_FILES.values.map { |file| "#{file}.svg" })
      expect(section.css("li.sg-glyph").size).to eq(14)
      expect(section.css("li.sg-glyph").map { |li| li.text[/\A(\w+(?: \w+)?):/, 1] }.chunk_while { |a, b| a == b }.map(&:first))
        .to eq(StyleguideHelper::GLYPH_GROUPS.keys) # grouped, in the order the design system names them
      expect(section.css("ul.seat-status")).to be_empty # the three components are not drawn again here
      expect(page.css("[id]").map { |node| node["id"] }.tally.values.max).to eq(1)
      expect(page.css("section[data-component=banner] .banner svg.glyph").size).to eq(3)
      expect(page.css("section[data-component=seat-status] .seat-status__state svg.glyph").size).to eq(40) # three lists of seven, five of the fourth ("Nothing to do" has none), then seven each of the fifth and sixth
      expect(page.css("section[data-component=results] .outcome-tag svg.glyph")).not_to be_empty
    end

    it "shows the callout in each of its five states, with unique ids, one writer and at most one control" do
      boxes = page.css("section[data-component=callout] section.callout")

      expect(boxes.map { |box| box.at_css("h2").text }).to eq([ "Keep this seat", "Keep this seat", "Your account holds this seat", "An account holds this seat", "Keep this seat" ])
      expect(boxes.map { |box| box.css("button, a").size }).to eq([ 1, 1, 0, 0, 1 ])
      expect(boxes.first.text).to include("ann@example.org")
      expect(boxes.map(&:text).join).to include("Your account already holds Italy in this game")
      expect(page.css("[id]").map { |node| node["id"] }.tally.values.max).to eq(1)
    end

    it "shows the segmented toggle: a legend and exactly one checked radio in each sample" do
      samples = page.css("section[data-component=segmented] fieldset.segmented")

      expect(samples.size).to be >= 2
      samples.each do |sample|
        expect(sample.at_css("legend").text).to be_present
        expect(sample.css("input[type=radio][checked]").size).to eq(1)
        expect(sample.css("input[type=radio]").size).to be >= 2
      end
    end

    it "shows the game card in five forms: the fourth with a name, the fifth the claim card of #181 (#83)" do
      cards = page.css("section[data-component=game-card] a.game-card")

      expect(cards.size).to eq(5)
      expect(cards.map { |card| card.text.squish }.join(" ")).to include("You host this game")
      expect(cards.count { |card| card.at_css(".power-badge") }).to eq(3)
      expect(cards.map { |card| card.at_css(".game-card__title").text.squish }).to eq([ "Started 21 Nov 2026" ] * 3 + [ "Friday group", "Started 21 Nov 2026" ])
      expect(cards[3].at_css(".game-card__note").text.squish).to eq("Started 21 Nov 2026")
      expect(cards.last.css(".game-card__note").map { |note| note.text.squish }).to eq([ "Claim it to keep hosting it." ])
      expect(page.css("section[data-component=game-card] ul.game-cards").size).to eq(1) # the list wrapper the home page uses
    end

    it "shows the page frame: a header copy that is not a landmark, with the name link and the account link (#83)" do
      section = page.at_css("section[data-component=app-frame]")
      frame = section.at_css("div.app-header")

      expect(frame).to be_present
      expect(section.css("header")).to be_empty # one banner landmark on the page, the real one
      expect(frame.css(".app-column > a.app-header__name").map { |link| link.text.strip }).to eq([ "Trucebearer" ])
      expect(frame.css(".app-column > a.app-header__link").map { |link| link.text.strip }).to eq([ "Sign in" ])
    end

    it "says the choices and the field error are base parts that no screen uses yet (#83)" do
      expect(page.at_css("section[data-component=choice]").text.squish).to include("no screen uses")
      expect(page.at_css("section[data-component=field]").text.squish).to include("no screen uses")
    end

    it "shows the empty state as one muted sentence in a paragraph, with no link and no glyph" do
      sample = page.css("section[data-component=empty-state] p.empty-state")

      expect(sample.size).to eq(1)
      expect(sample.first.text.squish).to be_present
      expect(sample.first.css("a, svg, img")).to be_empty
    end

    it "shows the prose, key-value and footer samples" do
      prose = page.css("section[data-component=prose] .prose")
      pairs = page.css("section[data-component=key-value] .key-value")

      expect(prose.size).to be >= 2
      expect(prose.first.css("ul li").size).to be >= 2
      expect(prose.map { |sample| sample.css("a").size }.sum).to be >= 1
      expect(pairs.size).to be >= 2
      expect(pairs.flat_map { |pair| pair.css("dd").map { |dd| dd.text.strip.size } }.max).to be >= 40
      expect(page.css("section[data-component=app-footer] .app-footer").size).to be >= 1
      expect(page.css("footer.app-footer").size).to eq(1) # the layout's own; the sample is a div
    end

    it "shows static variants: each button variant, disabled, invalid, a disabled choice" do
      expect(page.css(".button").size).to be >= 8
      expect(page.css(".button--secondary, .button--danger").size).to be >= 4
      expect(page.css(".button[disabled], .button[aria-disabled=true]").size).to be >= 2
      expect(page.css(".control[aria-invalid=true]").size).to be >= 1
      expect(page.css(".field__error").map(&:text)).to all(start_with("Error:"))
      expect(page.css(".choice--disabled input[disabled]").size).to be >= 1
    end

    it "ties every error to its control" do
      page.css(".control[aria-invalid=true]").each do |control|
        described = control["aria-describedby"].to_s.split
        expect(described.any? { |id| page.at_css("##{id}.field__error") }).to be(true)
      end
    end

    it "shows each color token other than the power tokens as a labelled swatch" do
      expected = Stylesheets.color_tokens.keys.reject { |n| n.match?(/\A--color-power-/) }
      shown = page.css(".sg-swatch__name").map(&:text)
      expect(shown).to match_array(expected)
    end

    it "shows each non-power pair as a sample with its token names and minimum" do
      samples = page.css(".sg-sample")
      expect(samples.size).to eq(non_power_pair_count)
      expect(samples.map { |s| s.at_css(".sg-sample__meta").text }).to all(match(/\S+ on \S+ \(min \d(\.\d)?\)/))
    end

    it "shows exactly the documented pairs, and every class it uses exists" do
      shown = StyleguideHelper::PAIRS.map { |fg, bg, min| [ fg, bg, min.to_f ] }
      expect(shown).to eq(Contrast::DOCUMENTED_PAIRS)
      css = File.read(File.join(Stylesheets::DIR, "styleguide.css"))
      used = page.css("[class*=sg-]").flat_map { |e| e["class"].split }.grep(/\Asg-(?:bg|fg)-/).uniq
      missing = used.reject { |klass| css.include?(".#{klass} ") }
      expect(missing).to be_empty, "styleguide.css lacks: #{missing.join(', ')}"
    end

    it "shows the type scale and the spacing scale" do
      expect(page.css(".sg-type-step").size).to eq(5)
      expect(page.css(".sg-space-step").size).to eq(8)
    end

    it "shows seven power badges, each with its name and token name beside it" do
      badges = page.css("section[data-component=power-badge] .power-badge")
      expect(badges.map(&:text)).to match_array(%w[Austria England France Germany Italy Russia Turkey])
      expect(page.css(".sg-power__token").map(&:text)).to match_array(
        %w[austria england france germany italy russia turkey].map { |id| "--color-power-#{id}" }
      )
    end

    it "shows every power's army and fleet at 20, 32 and 48 pixels, one row on ice-pale" do
      icons = page.css(".sg-units .unit-icon")
      expect(icons.size).to eq(42)
      expect(icons.map { |i| [ i["width"], i["class"][/unit-icon--(\w+)/, 1] ] }.tally.values.uniq).to eq([ 2 ])
      expect(icons.map { |i| i["width"] }.tally).to eq("20" => 14, "32" => 14, "48" => 14)
      expect(page.css(".sg-units .sg-bg-ice-pale").size).to eq(1)
      expect(page.css(".sg-unit__name").map(&:text)).to match_array(%w[Austria England France Germany Italy Russia Turkey])
      # Each row names the power whose icons it holds.
      page.css(".sg-unit").each do |row|
        classes = row.css(".unit-icon").map { |i| i["class"][/unit-icon--(\w+)/, 1] }.uniq
        expect(classes.size).to eq(1)
        expect(row.at_css(".sg-unit__name").text.downcase).to eq(classes.first)
      end
    end

    it "shows the join code, two QR cards and the host section on their own" do
      expect(page.css("section[data-component=join-code] .join-code.mono").map { |e| e.text.strip }).to eq([ "ACD EFG" ])
      cards = page.css("section[data-component=qr-card] .qr-card")
      expect(cards.size).to eq(2)
      expect(cards.map { |c| c.at_css("svg.qr-card__code")["aria-label"] }).to all(be_present)
      expect(cards.map { |c| c.at_css(".qr-card__link").text }).to all(start_with("https://"))
      host = page.css("section[data-component=host-section] .host-section")
      expect(host.size).to eq(1)
      expect(host.first.css(".button, a").size).to be >= 4
    end

    it "shows results: a player group, a reading group with a dislodged row, a retreat and adjustment group, and every tag, and no practice note" do
      section = page.at_css("section[data-component=results]")

      expect(section.css(".result-group").size).to eq(3)
      expect(section.css(".result-group--reading").size).to eq(1)
      expect(section.css(".result-group--reading .result-row--dislodged")).not_to be_empty
      shown = section.css(".outcome-tag").map(&:text).uniq
      expect(shown).to include("Succeeded", "Bounced", "Support cut", "Dislodged", "Not a legal order", "Disbanded")
      expect(OutcomeHelper::OUTCOME_WORDS.values).to include(*shown) # every tag shown is a word of the table
      expect(section.at_css(".practice-note")).to be_nil
    end

    it "shows the absence note at the head of a result group, through its partial (#83)" do
      notes = page.css("section[data-component=results] .result-group > .absence-note")

      expect(notes.size).to eq(1)
      expect(notes.first.next_element.name).to eq("ul") # it leads the group's rows
      expect(notes.first.text.squish).to be_present
    end

    it "shows each note a row can carry, and a move whose convoy is ordered" do
      notes = page.css("section[data-component=results] .result-row__note").map(&:text)

      expect(notes).to include("No order, so it held", "No order given", "Not a legal order, so it held", "Not a legal order",
                               "Removed (no order given)", "Removed (nowhere to retreat)", "Removed (not a legal order)")
      expect(page.css("section[data-component=unit-row] .unit-row__order").map { |order| order.text.squish })
        .to include("Move to Norway (NWY), convoy ordered")
    end

    it "shows a bounced retreat with its note, a build and an implied disband in the results" do
      rows = page.css("section[data-component=results] .result-group[data-power=russia] .result-row")
      shown = rows.map { |row| [ row.at_css(".result-row__unit").text.squish, row.at_css(".result-row__order").text.squish, row.at_css(".result-row__note")&.text ] }

      expect(shown).to eq([
        [ "Army in Warsaw (WAR)", "Retreat to Galicia (GAL)", "Bounced, so it was disbanded" ],
        [ "Build in St Petersburg (STP)", "Build a fleet, south coast", nil ],
        [ "Fleet in Sevastopol (SEV)", "Disband", "Removed (no order given)" ],
        [ "Army in Ukraine (UKR)", "Disband", "Removed (nowhere to retreat)" ],
        [ "Army in Livonia (LVN)", "Disband", "Removed (not a legal order)" ]
      ])
      expect(rows.map { |row| row.css(".outcome-tag").map(&:text) }).to eq([ [ "Bounced" ], [ "Succeeded" ], [ "Disbanded" ], [ "Disbanded" ], [ "Disbanded" ] ])
      expect(rows[1].at_css(".unit-icon")).to be_present # a build has no unit yet, so it draws the type that was ordered
    end

    it "shows the changed marker as a section sentence and as a row word, through its partial, and the confirmation's count sentence" do
      section = page.at_css("section[data-component=changed-marker]")

      expect(section.css(".changed-marker").map { |marker| marker.text.squish }).to eq([
        "The host reopened this phase at 8:47 PM UTC and revealed it again at 8:52 PM UTC. 2 results changed. 1 order was taken out.", "Changed"
      ])
      expect(section.text).to include("It holds 3 saved orders, 1 step-in and 2 board changes.")
    end

    it "shows the timeline: newest phase first, each a link row with its own event log under it, through the partials that own them" do
      timeline = page.at_css("section[data-component=timeline] ol.timeline")

      expect(timeline.css("> li > a.list__row").map { |link| link.text.squish }).to eq([
        "Spring 1902 \u00B7 Movement revealed 9:30 PM UTC", "Fall 1901 \u00B7 Retreat revealed 9:10 PM UTC"
      ])
      expect(timeline.css("> li > a.list__row").map { |link| link["href"] }).to all(start_with("/games/sample/"))
      expect(timeline.css("> li > ul.event-log").size).to eq(2)
      expect(page.css("section[data-component=timeline] ol.timeline.list")).to be_empty # the timeline has its own class, not the list's
    end

    it "shows the event log with its kinds, a power badge or none, and a nested host-only list that only the host's view draws" do
      section = page.at_css("section[data-component=event-log]")
      logs = section.css("ul.event-log")

      expect(logs.size).to be >= 1
      rows = logs.flat_map { |log| log.css("> li.event-log__row") }
      expect(rows.map { |row| reading_text(row) }.join(" ")).to include("The host stepped in for England").and include("The host reissued France's seat")
        .and include("The host changed the board:").and include("The host reopened").and include("Results it replaced")
      expect(rows.count { |row| row.at_css(".power-badge") }).to be >= 2
      expect(rows.count { |row| row.at_css(".power-badge").nil? }).to be >= 1
      host_only = section.css("ul.event-log li.event-log__row ul[data-removed]")
      expect(host_only.size).to eq(1)
      expect(host_only.first.css("> li").map { |line| reading_text(line) }.join(" ")).to include("stepped in").and include("The host changed the board:")
      expect(section.css("ul.event-log ul.event-log")).to be_empty
    end

    it "shows the standings table with a caption, three columns and an Out row" do
      table = page.at_css("section[data-component=sc-table] table.sc-table")

      expect(table.at_css("caption").text.squish).to eq("Final standings")
      expect(table.css("thead th").map { |cell| cell.text.squish }).to eq([ "Power", "Supply centers", "Units" ])
      expect(table.css("tbody tr").size).to eq(7)
      expect(table.css("tbody tr").first.css("th, td").map { |cell| cell.text.squish }).to eq([ "Germany", "9", "8" ])
      expect(table.css("tbody tr").last.css("th, td").map { |cell| cell.text.squish }).to eq([ "Turkey", "Out" ])
    end

    it "draws the timeline, the event log and the standings only through their partials: no other file writes their classes" do
      root = Rails.root
      files = Dir.glob(root.join("app/**/*")).select { |path| File.file?(path) && !path.match?(/\.(png|svg|woff2?|ico|enc)\z/) }
      writers = lambda do |name|
        pattern = /class(?:="|:\s*")[^"]*(?<![\w-])#{Regexp.escape(name)}(?![\w-])/
        files.select { |path| File.binread(path).force_encoding("UTF-8").scrub.match?(pattern) }.map { |path| path.delete_prefix("#{root}/") }
      end

      expect(writers.call("timeline")).to eq([ "app/views/histories/_timeline.html.erb" ])
      expect(writers.call("event-log")).to eq([ "app/views/histories/_event_log.html.erb" ])
      expect(writers.call("sc-table")).to eq([ "app/views/shared/_standings.html.erb" ])
      expect(writers.call("event-log__row")).to eq([ "app/views/histories/_event_log.html.erb" ]) # the row's li is written by the log alone
    end

    it "shows the board check as the form, an open flag, one ended by an edit and one dismissed, through its partials" do
      section = page.at_css("section[data-component=board-check]")
      samples = section.css("section.board-check")

      expect(samples.size).to eq(4)
      expect(samples.map { |sample| sample.at_css("h2").text }.uniq).to eq([ "Check the board" ])
      expect(samples[0].at_css("form button").text.squish).to eq("This doesn't match the table")
      expect(samples[0].css(".unit-row--static").size).to eq(3)
      expect(samples[1].text.squish).to include("You told the host at 8:42 PM UTC that this doesn't match the table.").and include('Your note: "My fleet is in Gascony"')
      expect(samples[1].at_css("form")).to be_nil
      expect(samples[2].text.squish).to include("The host changed the board at 8:50 PM UTC, after your flag. Check the list again.")
      expect(samples[2].at_css("form")).not_to be_nil
      expect(samples[3].text.squish).to include("The host looked at your flag at 8:50 PM UTC and left the board as it is. If it still doesn't match, tell the host.")
      expect(samples[3].at_css("form")).not_to be_nil
    end

    it "shows the drift flag with a note and without one, through its partial" do
      blocks = page.css("section[data-component=drift-flag] .drift-flag")

      expect(blocks.size).to eq(2)
      expect(blocks[0].at_css(".banner--warning").text.squish).to include("France says the board doesn't match the table (flagged at 8:42 PM UTC).")
      expect(blocks[0].text).to include('Note: "My fleet is in Gascony"')
      expect(blocks[1].text).not_to include("Note:")
      blocks.each do |block|
        expect(block.text).to include("Fixing a unit or supply center of France clears this flag. Dismiss it if the board is right.")
        expect(block.at_css("a.button").text).to eq("Edit the board")
        expect(block.at_css("form button").text.squish).to eq("Dismiss")
      end
    end

    it "shows the adjustment count as Build 2 and Disband 1, through its partial" do
      counts = page.css("section[data-component=adjust-count] .adjust-count")

      expect(counts.map { |count| count.at_css(".adjust-count__kind").text }).to eq([ "Build 2", "Disband 1" ])
      expect(counts.map { |count| count.at_css(".adjust-count__chosen").text }).to eq([ "1 chosen", "0 chosen" ])
    end

    it "shows the unit row for a hold, a retreat that disbands, a build and a disband" do
      rows = page.css("section[data-component=unit-row] .unit-row").map do |row|
        [ row.at_css(".unit-row__unit").text.squish, row.at_css(".unit-row__order").text.squish ]
      end

      expect(rows).to include(
        [ "Army in Berlin (BER)", "holds" ],
        [ "Army in Vienna (VIE)", "disbands" ],
        [ "Build in St Petersburg (STP)", "Build a fleet, south coast" ],
        [ "Build in Warsaw (WAR)", "no build" ],
        [ "Army in Moscow (MOS)", "Disband" ],
        [ "Army in Liverpool (LVP)", "Move to Norway (NWY), convoy ordered" ]
      )
      expect(page.css("section[data-component=unit-row] .unit-row").size).to eq(7)
    end

    it "shows the picker for a first screen, a support step, a retreat and a build" do
      picker = page.at_css("section[data-component=picker]")
      drafts = picker.css(".picker__draft")

      # The unit's icon carries its power's initial as text, so the first word is cut off.
      expect(drafts.map { |draft| draft.css("p").map { |p| p.text.squish.sub(/\A[A-Z] (?=\w+ in )/, "") } }).to eq([
        [ "Army in London (LON)" ], [ "Fleet in Kiel (KIE)", "Support" ], [ "Army in Vienna (VIE)" ], [ "Build in St Petersburg (STP)" ]
      ])
      expect(picker.css("h2.result-group__title").map(&:text)).to eq([ "Move to", "Needs a convoy", "Retreat to" ])
      expect(picker.css(".confirm__actions a.button .picker__choice").map { |choice| choice.text.squish })
        .to eq([ "Hold", "Support", "No order (holds)", "Disband" ])
      words = picker.css("ul.list").map { |list| list.css(".picker__choice").map { |choice| choice.text.squish } }
      expect(words.first).to include("Yorkshire (YOR)", "Yorkshire (YOR) by convoy")
      expect(words[-2]).to eq([ "Budapest (BUD)", "Galicia (GAL)", "Trieste (TRI)", "Tyrolia (TYR)" ])
      expect(words.last).to eq([ "Army", "Fleet, north coast", "Fleet, south coast" ])
    end

    it "shows the seat status with all submitted, none submitted, a mix, a list with nothing to do, and lists with absent and not joined powers, each with an id of its own" do
      section = page.at_css("section[data-component=seat-status]")
      lists = section.css("ul.seat-status")
      states = lists.map { |list| list.css(".seat-status__state").map(&:text).uniq.sort }

      expect(lists.size).to eq(6)
      expect(lists.map { |list| list[:id] }.uniq.size).to eq(6)
      expect(lists.map { |list| list[:id] }).to include("sg-seat-status-idle", "sg-seat-status-absent", "sg-seat-status-not-joined")
      expect(states).to contain_exactly([ "Submitted" ], [ "Not submitted" ], [ "Not submitted", "Submitted" ], [ "Not submitted", "Nothing to do", "Submitted" ], [ "Absent", "Not submitted" ], [ "Not joined", "Not submitted" ])
      expect(lists.map { |list| list.css("li").size }).to eq([ 7, 7, 7, 7, 7, 7 ])
      expect(section.css("#sg-seat-status-idle .seat-status__state").select { |state| state.text == "Nothing to do" }.map { |state| state.css("svg") }).to all(be_empty)
    end

    it "shows an Absent row with its glyph before the word and the class of the state, and no other row with either" do
      list = page.at_css("section[data-component=seat-status] #sg-seat-status-absent")
      absent = list.css(".seat-status__state").select { |state| state.text == "Absent" }

      expect(absent).not_to be_empty
      absent.each do |state|
        expect(state["class"]).to eq("seat-status__state seat-status__absent")
        expect(state.children.map(&:name)).to eq([ "svg", "text" ])
        expect(state.at_css("svg.glyph--absent")).to be_present
      end
      expect(list.css(".seat-status__state").reject { |state| state.text == "Absent" }.map { |state| state["class"] }.uniq).to eq([ "seat-status__state" ])
      expect(page.css("svg.glyph--absent").map { |svg| svg.parent["class"] }.uniq).to include("seat-status__state seat-status__absent")
    end

    it "shows a Not joined row with the glyph and class of an Absent one" do
      states = page.css("section[data-component=seat-status] #sg-seat-status-not-joined .seat-status__state").select { |state| state.text == "Not joined" }

      expect(states).not_to be_empty
      states.each do |state|
        expect(state["class"]).to eq("seat-status__state seat-status__absent")
        expect(state.at_css("svg.glyph--absent")).to be_present
      end
    end

    it "shows open power tiles as buttons and taken ones as plain text, each with a power name" do
      names = %w[Austria England France Germany Italy Russia Turkey]
      section = page.at_css("section[data-component=power-tile]")
      open = section.css("button.power-tile")
      taken = section.css(".power-tile--taken")
      expect(open.size + taken.size).to eq(7)
      expect(taken.size).to eq(2)
      expect((open + taken).flat_map { |t| t.css(".power-badge").map(&:text) }).to match_array(names)
      expect(taken.map(&:name)).to all(eq("div"))
      expect(taken.map { |t| t.text }).to all(include("Taken"))
      expect(taken.flat_map { |t| t.css("button, a, input").to_a }).to be_empty
      expect(open.map { |t| t.text }).to all(satisfy { |text| names.any? { |n| text.include?(n) } && !text.include?("Taken") })
    end

    it "shows each owner and the unowned look, named beside each" do
      expect(page.css(".sg-supply .supply-center-icon").map { |i| i["class"][/--(\w+)\z/, 1] })
        .to match_array(%w[austria england france germany italy russia turkey unowned])
      expect(page.css(".sg-supply__name").map(&:text)).to match_array(%w[Austria England France Germany Italy Russia Turkey Unowned])
      page.css(".sg-supply__item").each do |item|
        owner = item.at_css(".supply-center-icon")["class"][/--(\w+)\z/, 1]
        expect(item.at_css(".sg-supply__name").text.downcase).to eq(owner)
      end
    end

    it "shows a line of mono text" do
      expect(page.css("section[data-component=mono-text] .mono").size).to be >= 1
    end

    it "shows an action area with two buttons inside the real layout" do
      expect(page.css("header").size).to eq(1)
      expect(page.css("main").size).to eq(1)
      expect(page.css(".app-actions .button").size).to eq(2)
    end

    it "uses no inline styles (the stylesheet rules forbid them)" do
      expect(page.css("[style]")).to be_empty
      expect(page.css("style")).to be_empty
    end
  end

  describe "where it is not available" do
    it "responds with 404 when the flag is off, as in production" do
      Rails.configuration.x.styleguide = false
      get "/styleguide"
      expect(response).to have_http_status(:not_found)
    end

    it "is switched off by default and only switched on in development and test" do
      root = Rails.root
      expect(File.read(root.join("config/application.rb"))).to include("config.x.styleguide = false")
      expect(File.read(root.join("config/environments/development.rb"))).to include("config.x.styleguide = true")
      expect(File.read(root.join("config/environments/test.rb"))).to include("config.x.styleguide = true")
      expect(File.read(root.join("config/environments/production.rb"))).not_to include("styleguide")
    end
  end
end

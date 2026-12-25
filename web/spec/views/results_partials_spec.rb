require "rails_helper"
require_relative "../support/results_fixtures"

# The results partials, drawn from the one fixture builder.
RSpec.describe "results partials", type: :view do
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "england").game }

  def order(type, power, at, **rest) = { "format" => 1, "type" => type, "power" => power, "at" => at }.merge(rest.transform_keys(&:to_s))
  def move_to(power, at, to) = order("move", power, at, destination: { "province" => to, "coast" => nil })

  def draw(phase, kind: :seat, banners: false, skip: false)
    html = render(partial: "results/section", locals: { results: PhaseResults.new(phase), kind: kind, game: game, earlier: [], banners: banners, skip: skip })
    Nokogiri::HTML5.fragment(html)
  end

  def rows_by_key(fragment) = fragment.css(".result-row").to_h { |row| [ [ row["data-power"], row["data-province"] ], row ] }

  it "draws one row of every order kind, in words with full names, and 'Order for LON' for a unit that is not the power's own or not on the board" do
    phase = revealed_phase_with(game, outcomes: [
      [ order("hold", "england", "edi"), :held, true, false ],
      [ move_to("england", "lon", "nth"), :succeeded, true, false ],
      [ order("move_via_convoy", "england", "lvp", to: "nwy"), :no_route, true, false ],
      [ order("support_move", "england", "yor", from: "lvp", to: "wal"), :unmatched, true, false ],
      [ order("convoy", "england", "nth", from: "lvp", to: "nwy"), :given, true, false ],
      [ order("support_hold", "england", "wal", target: "lvp"), :given, true, false ],
      [ move_to("france", "lon", "eng"), :void, true, false ],
      [ move_to("germany", "ruh", "bel"), :void, true, false ] ])
    rows = rows_by_key(draw(phase))

    expect(rows[%w[england edi]].text).to include("Hold")
    expect(rows[%w[england lon]].text).to include("Move to North Sea (NTH)")
    expect(rows[%w[england lvp]].text).to include("Move to Norway (NWY)").and include("by convoy")
    expect(rows[%w[england yor]].text).to include("Support Liverpool (LVP) to Wales (WAL)")
    expect(rows[%w[england nth]].text).to include("Convoy Liverpool (LVP) to Norway (NWY)")
    expect(rows[%w[england wal]].text).to include("Support hold in Liverpool (LVP)")
    expect(rows[%w[france lon]].text).to include("Order for London (LON)") # London holds England's fleet, not France's
    expect(rows[%w[germany ruh]].text).to include("Order for Ruhr (RUH)") # no unit stands there: a plain move never meets a missing unit type
    expect(rows[%w[france lon]].at_css(".unit-icon")).to be_nil
    expect(rows[%w[england lon]].at_css(".unit-icon")).to be_present
  end

  it "tags each symbol and the dislodged flag, row by row" do
    phase = revealed_phase_with(game, dislodged: [ %w[england fleet lon], %w[england fleet edi], %w[england army lvp] ], outcomes: [
      [ order("convoy", "england", "lon", from: "lvp", to: "nwy"), :disrupted, true, true ],
      [ order("hold", "england", "edi"), :held, true, true ],
      [ move_to("england", "lvp", "yor"), :bounced, true, true ],
      [ move_to("france", "par", "bur"), :succeeded, true, false ],
      [ order("support_move", "france", "bre", from: "par", to: "bur"), :cut, true, false ],
      [ order("support_hold", "france", "mar", target: "par"), :given, true, false ],
      [ order("convoy", "germany", "kie", from: "ber", to: "swe"), :unmatched, true, false ],
      [ order("move_via_convoy", "germany", "ber", to: "swe"), :no_route, true, false ],
      [ order("hold", "austria", "vie"), :void, true, false ] ])
    tags = rows_by_key(draw(phase)).transform_values { |row| row.css(".outcome-tag").map(&:text) }

    expect(tags[%w[england lon]]).to eq([ "Dislodged", "Convoy disrupted" ])
    expect(tags[%w[england edi]]).to eq([ "Dislodged" ]) # its Held tag is dropped beside Dislodged
    expect(tags[%w[england lvp]]).to eq([ "Dislodged", "Bounced" ])
    expect(tags[%w[france par]]).to eq([ "Succeeded" ])
    expect(tags[%w[france bre]]).to eq([ "Support cut" ])
    expect(tags[%w[france mar]]).to eq([ "Given" ])
    expect(tags[%w[germany kie]]).to eq([ "Not used" ])
    expect(tags[%w[germany ber]]).to eq([ "No route" ])
    expect(tags[%w[austria vie]]).to eq([ "Not a legal order" ])
  end

  it "notes an implied hold's cause, and drops 'so it held' when it was dislodged; a void order and its implied hold are two rows" do
    # England's own void move is in EDI; no order was given for LON.
    phase = revealed_phase_with(game, dislodged: [ %w[england fleet lon] ], outcomes: [
      [ move_to("england", "edi", "wal"), :void, true, false ],
      [ order("hold", "england", "edi"), :held, false, false ], [ order("hold", "england", "lon"), :held, false, true ] ]) # implied holds, by province
    fragment = draw(phase)
    notes = fragment.css(".result-row").filter_map { |row| [ row["data-province"], row.at_css(".result-row__note")&.text ] if row.at_css(".result-row__note") }.to_h

    expect(notes).to eq("lon" => "No order given", "edi" => "Not a legal order, so it held")
    expect(fragment.css(".result-row[data-province=edi]").map { |row| row.css(".outcome-tag").map(&:text) }).to eq([ [ "Not a legal order" ], [ "Held" ] ])
  end

  it "shows the paradox banner only when the stored result says so, and no practice note" do
    clean = revealed_phase_with(game, outcomes: [])
    expect(draw(clean).css("[data-paradox]")).to be_empty
    expect(draw(clean).at_css(".practice-note")).to be_nil

    odd = revealed_phase_with(Game.start!(host: host_account, power: "england").game, outcomes: [], paradox: true)
    expect(draw(odd).css("[data-paradox].banner--warning").size).to eq(1)

    # The engine settles a paradox now, so the banner says what it did and no longer calls the outcomes untrustworthy.
    paradox_sentence = "Warning: The rules engine found a convoy paradox in this phase and settled it with the Szykman rule: each convoying fleet caught in it counts as holding. If your table settles paradoxes another way, settle this phase by hand."
    banner = draw(odd).at_css("[data-paradox].banner--warning")
    expect(banner.text.squish).to eq(paradox_sentence)
    expect(banner.text).not_to include("can't be trusted")
  end

  it "has one banner for each dislodged unit, equal to the Dislodged tags, and none when banners is false" do
    phase = revealed_phase_with(game, dislodged: [ %w[england fleet lon] ], outcomes: [ [ order("hold", "england", "lon"), :held, true, true ] ])

    expect(draw(phase, kind: :host, banners: true).css("[data-dislodged]").size).to eq(draw(phase, kind: :host).css(".outcome-tag--dislodged").size)
    expect(draw(phase, kind: :host, banners: true).at_css("[data-dislodged]").text).to eq("Warning: England's fleet in LON was dislodged. It retreats or disbands in the next phase.")
    expect(draw(phase, kind: :host, banners: false).css("[data-dislodged]")).to be_empty
  end

  it "uses the reading variant for the host and puts groups with a dislodged unit first" do
    phase = revealed_phase_with(game, dislodged: [ %w[france army par] ], outcomes: [
      [ order("hold", "england", "lon"), :held, true, false ], [ order("hold", "france", "par"), :held, true, true ] ])
    host = draw(phase, kind: :host, banners: true)
    seat = draw(phase, kind: :seat)

    expect(host.css(".result-group").map { |group| group["data-power"] }).to eq(%w[france england])
    expect(host.css(".result-group--reading").size).to eq(2)
    expect(seat.css(".result-group").map { |group| group["data-power"] }).to eq(%w[england france])
    expect(seat.css(".result-group--reading")).to be_empty
  end

  it "heads the section with the phase title and offers a skip link only when asked" do
    phase = revealed_phase_with(game, outcomes: [])

    expect(draw(phase, skip: true).at_css("h2").text).to eq("Results: Spring 1901 · Movement")
    expect(draw(phase, skip: true).at_css("a[href='#enter-orders']").text).to eq("Skip to orders")
    expect(draw(phase).at_css("a[href='#enter-orders']")).to be_nil
  end

  # Over the real engine: a retreat phase's rows say who retreated, where, and what became of it.
  describe "a retreat phase's rows" do
    def retreat_rows(orders:, dislodged:, units:)
      phase = reveal_position!(game, units: units, orders: orders, phase: "retreat", dislodged: dislodged)
      rows_by_key(draw(phase))
    end

    def retreat(power, at, to, coast = nil) = [ :retreat, power, at, { destination: { "province" => to.to_s, "coast" => coast } } ]

    it "heads a retreat with the dislodged unit, its order line and its tag, and notes nothing" do
      rows = retreat_rows(units: [ %i[germany army vie] ], dislodged: [ %i[austria army vie boh] ], orders: [ retreat(:austria, :vie, :gal) ])
      row = rows[%w[austria vie]]

      expect(row.at_css(".result-row__unit").text.squish).to eq("Army in Vienna (VIE)")
      expect(row.at_css(".result-row__order").text).to eq("Retreat to Galicia (GAL)")
      expect(row.css(".outcome-tag").map(&:text)).to eq([ "Succeeded" ])
      expect(row.at_css(".unit-icon")).to be_present
      expect(row.at_css(".result-row__note")).to be_nil
    end

    it "names a fleet's coast in words, and draws the fleet that was dislodged and not the army that took its province" do
      rows = retreat_rows(units: [ %i[germany army bre] ], dislodged: [ [ :france, :fleet, :mao, :bre ] ], orders: [ retreat(:france, :mao, :spa, "sc") ])
      row = rows[%w[france mao]]

      expect(row.at_css(".result-row__unit").text.squish).to eq("Fleet in Mid-Atlantic Ocean (MAO)")
      expect(row.at_css(".result-row__order").text).to eq("Retreat to Spain (SPA), south coast")
    end

    it "says a unit with nowhere to retreat had nowhere, and one that could have retreated was given no order" do
      rows = retreat_rows(units: [ %i[germany army vie], %i[germany army bud], %i[germany army gal], %i[germany army tri], %i[germany army tyr],
                                   %i[germany army war] ],
                          dislodged: [ %i[austria army vie boh], %i[russia army war pru] ], orders: [])

      expect(rows[%w[austria vie]].at_css(".result-row__note").text).to eq("Removed (nowhere to retreat)")
      expect(rows[%w[russia war]].at_css(".result-row__note").text).to eq("Removed (no order given)")
    end

    it "tags a bounced retreat and says the unit was disbanded" do
      rows = retreat_rows(units: [ %i[germany army vie], %i[germany army war] ], dislodged: [ %i[austria army vie boh], %i[russia army war pru] ],
                          orders: [ retreat(:austria, :vie, :gal), retreat(:russia, :war, :gal) ])

      %w[vie war].zip(%w[austria russia]).each do |province, power|
        row = rows[[ power, province ]]
        expect(row.css(".outcome-tag").map(&:text)).to eq([ "Bounced" ]), province
        expect(row.at_css(".result-row__note").text).to eq("Bounced, so it was disbanded"), province
      end
    end

    it "reads a disband as one, and an implied disband as removed because no order was given" do
      rows = retreat_rows(units: [ %i[germany army vie], %i[germany army war] ], dislodged: [ %i[austria army vie boh], %i[russia army war pru] ],
                          orders: [ [ :disband, :austria, :vie, {} ] ])
      given, implied = rows[%w[austria vie]], rows[%w[russia war]]

      expect(given.at_css(".result-row__order").text).to eq("Disband")
      expect(given.css(".outcome-tag").map(&:text)).to eq([ "Disbanded" ])
      expect(given.at_css(".result-row__note")).to be_nil
      expect(implied.at_css(".result-row__order").text).to eq("Disband")
      expect(implied.css(".outcome-tag").map(&:text)).to eq([ "Disbanded" ])
      expect(implied.at_css(".result-row__note").text).to eq("Removed (no order given)")
    end

    it "reads an implied hold of a movement phase as holding by default" do
      phase = revealed_phase_with(game, outcomes: [ [ order("hold", "england", "lon"), :held, false, false ] ])
      expect(draw(phase).at_css(".result-row__note").text).to eq("No order, so it held")
    end
  end

  # A void order cannot be saved through a seat, which checks every order, so it is handed to the engine directly.
  describe "a void order and the unit it left" do
    def revealed_with(position, orders)
      revealed_phase_with_result(game, RulesEngine.adjudicate(position, orders), position: position)
    end

    def note_rows(phase) = rows_by_key(draw(phase)).transform_values { |row| row.at_css(".result-row__note")&.text }

    it "marks the implied hold of a power's own void order, and not the void row itself" do
      position = rules_position(units: [ %i[england army lon] ])
      phase = revealed_with(position, [ move(:england, :lon, :mos) ])

      expect(draw(phase).css(".result-row__note").map(&:text)).to eq([ "Not a legal order, so it held" ])
    end

    it "says so of a dislodged unit too, without 'so it held'" do
      position = rules_position(units: [ %i[england army bur], %i[germany army mun], %i[germany army ruh] ])
      phase = revealed_with(position, [ move(:england, :bur, :mos), move(:germany, :mun, :bur),
                                        rules_order(:support_move, :germany, :ruh, from: "mun", to: "bur") ])
      notes = draw(phase).css(".result-group[data-power=england] .result-row__note").map(&:text)

      expect(notes).to eq([ "Not a legal order" ])
    end

    it "leaves the owner's note as no order when another power's order for the unit was void" do
      position = rules_position(units: [ %i[england army lon] ])
      phase = revealed_with(position, [ move(:france, :lon, :yor) ])

      expect(draw(phase).css(".result-row__note").map(&:text)).to eq([ "No order, so it held" ])
    end

    it "says a void retreat order was not legal, and leaves another power's void order out of it" do
      position = rules_position(units: [ %i[germany army vie] ], phase: "retreat", dislodged: [ %i[austria army vie boh] ])
      own = revealed_with(position, [ rules_order(:retreat, :austria, :vie, destination: { "province" => "mos", "coast" => nil }) ])
      expect(note_rows(own)[%w[austria vie]]).to eq("Removed (not a legal order)")

      other = Game.start!(host: host_account, power: "england").game
      foreign = rules_order(:retreat, :france, :vie, destination: { "province" => "gal", "coast" => nil })
      phase = revealed_phase_with_result(other, RulesEngine.adjudicate(position, [ foreign ]), position: position)
      expect(draw(phase).css(".result-group[data-power=austria] .result-row__note").map(&:text)).to eq([ "Removed (no order given)" ])
    end

    it "never reads an adjustment removal as void" do
      position = rules_position(units: [ %i[england army lon], %i[england army lvp] ], ownership: { lon: :england }, season: "fall", phase: "adjustment")
      phase = revealed_with(position, [ rules_order(:build, :england, :lvp, unit_type: "army", coast: nil) ])
      removed = draw(phase).css(".result-row").find { |row| row.at_css(".result-row__order").text == "Disband" }

      expect(removed["data-province"]).to eq("lvp") # the void build's own province
      expect(removed.at_css(".result-row__note").text).to eq("Removed (no order given)")
    end
  end

  it "words the banner of a dislodged unit as one that retreats or disbands in the next phase" do
    phase = revealed_phase_with(game, dislodged: [ %w[england fleet lon] ], outcomes: [ [ order("hold", "england", "lon"), :held, true, true ] ])
    text = draw(phase, kind: :host, banners: true).at_css("[data-dislodged]").text

    expect(text).to eq("Warning: England's fleet in LON was dislodged. It retreats or disbands in the next phase.")
    expect(text).not_to include("by hand")
  end
end

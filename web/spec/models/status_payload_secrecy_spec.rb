require "rails_helper"
require_relative "../support/rules_helpers"

# A broadcast carries the seven submitted states and nothing else, whatever the orders are. The same proof covers what SeatStatusChannel transmits to a subscriber as it arrives, after each step.
RSpec.describe "The status payload", type: :channel do
  include RulesHelpers

  tests SeatStatusChannel

  before do
    @game_ids = []
    stub_connection
  end

  def hold(province) = json_of(rules_order(:hold, :england, province.to_sym))

  # Subscribes the way a woken phone does, and returns the one message it was sent.
  def catch_up(game)
    before = transmissions.size
    subscribe(signed_stream_name: Turbo::StreamsChannel.signed_stream_name([ :seat_status, game.public_id ]))
    expect(subscription).to be_confirmed
    expect(transmissions.size).to eq(before + 1) # one subscribe, one message
    transmissions.last.to_str.tap { unsubscribe }
  end

  # Drives the same five flips in a game whatever the orders are, and returns the decoded payloads of its stream (broadcasts) and,
  # after each of the six steps, what a subscriber is sent (catch_ups, each with the latest broadcast at that moment). The
  # step marked "no flip" changes England's orders while it stays submitted, in the second game, and changes nothing in the first.
  def run_flips(england_first:, england_edit:, england_resubmit:, france_orders:)
    game = Game.start!(host: host_account, power: "england").game
    @game_ids << game.public_id
    england = game.seats.find_by(power: "england")
    france = game.take_seat!("france").first
    phase = game.current_phase
    stream = "seat_status:#{game.public_id}"
    broadcasts = -> { ActionCable.server.pubsub.broadcasts(stream).map { |raw| JSON.parse(raw) } }
    catch_ups = []
    caught = -> { catch_ups << [ catch_up(game), broadcasts.call.last ] }
    england.save_orders!(phase, england_first) unless england_first.empty?
    england.save_orders!(phase, {}, submit: true)                    # flip 1
    caught.call
    england.save_orders!(phase, england_edit)                        # flip 2: an edit clears the submission
    caught.call
    england.save_orders!(phase, {}, submit: true)                    # flip 3
    caught.call
    france.save_orders!(phase, france_orders, submit: true)          # flip 4
    caught.call
    england.save_orders!(phase, england_resubmit, submit: true)      # no flip: still submitted, orders changed or not
    caught.call
    game.reissue_seat!(england)                                      # flip 5
    caught.call
    { broadcasts: broadcasts.call, catch_ups: catch_ups }
  end

  let(:quiet_run) do
    run_flips(england_first: {}, england_edit: { "lon" => hold("lon") }, england_resubmit: { "lon" => hold("lon") }, france_orders: {})
  end
  let(:busy_run) do
    run_flips(england_first: { "edi" => hold("edi"), "lvp" => hold("lvp"), "lon" => hold("lon") },
              england_edit: { "lon" => json_of(move(:england, :lon, :nth)), "edi" => "", "lvp" => "" },
              england_resubmit: { "lon" => json_of(move(:england, :lon, :eng)), "edi" => hold("edi") },
              france_orders: { "par" => json_of(move(:france, :par, :bur)) })
  end

  let(:quiet) { quiet_run[:broadcasts] }
  let(:busy) { busy_run[:broadcasts] }
  let(:catch_ups) { (quiet_run[:catch_ups] + busy_run[:catch_ups]).map(&:first) }

  # The flips above stay in the first turn, where an unheld power reads "Not joined". A game revealed once supplies the "Absent"
  # rows: its broadcast and what a subscriber is then sent.
  let(:later) do
    game = Game.start!(host: host_account, power: "england").game
    @game_ids << game.public_id
    game.open_phase.reveal!
    [ ActionCable.server.pubsub.broadcasts("seat_status:#{game.public_id}").map { |raw| JSON.parse(raw) }.last, catch_up(game) ]
  end

  NOTHING_TO_DO = "Nothing to do".freeze # the third state is a word with no glyph

  def power_ids = %w[austria england france germany italy russia turkey]

  # The one thing a state span may hold besides its word is the glyph for that word, byte for byte as the helper draws it.
  def glyph_by_word
    helpers = ApplicationController.helpers
    { "Submitted" => helpers.glyph(:submitted), "Not submitted" => helpers.glyph(:not_submitted), "Not joined" => helpers.glyph(:absent), "Absent" => helpers.glyph(:absent) }
  end
  def glyph_for(word) = glyph_by_word.fetch(word)

  # Everything wrong with a payload against the exact allowlist; empty means it conforms. Whitespace between
  # elements is allowed, and nothing else that is not an element.
  def violations(payload)
    found = []
    doc = Nokogiri::HTML5.fragment(payload)
    streams = doc.element_children
    found << "not exactly one element at the top" unless streams.size == 1 && streams.first.name == "turbo-stream"
    return found unless found.empty?

    # Compared in the raw string, before any parse: the state span is the glyph for its word, then the word, and nothing else.
    inners = payload.scan(%r{<span class="seat-status__state(?: seat-status__absent)?">(.*?)</span>}m).flatten
    found << "state spans not all glyph-checked" unless inners.size == 7 # a span written another way would otherwise skip the check
    inners.each do |inner|
      found << "state span is not a glyph and its word" unless glyph_by_word.any? { |word, svg| inner == "#{svg}#{word}" } || inner == NOTHING_TO_DO
    end

    stream = streams.first
    found << "turbo-stream attributes" unless stream.attributes.transform_values(&:value) == { "action" => "update", "method" => "morph", "target" => "seat-status" }
    found << "turbo-stream children" unless stream.element_children.map(&:name) == [ "template" ]
    found << "text beside the template" unless stream.children.all? { |node| node.element? || node.text.strip.empty? }
    template = stream.at_css("template")
    return found << "no template" unless template

    found << "template attributes" unless template.attributes.empty?
    found << "text outside the rows" unless template.children.all? { |node| node.element? || node.text.strip.empty? }
    rows = template.element_children
    found << "rows are not seven li in power order" unless rows.map(&:name) == [ "li" ] * 7 && rows.map { |row| row["data-power"] } == power_ids
    rows.each do |row|
      found << "row attributes" unless row.attributes.keys.sort == %w[class data-power] && row["class"] == "seat-status__row"
      found << "text directly in a row" unless row.children.all? { |node| node.element? || node.text.strip.empty? }
      badge, state = row.element_children
      found << "row children" unless row.element_children.size == 2
      next unless badge && state

      found << "badge" unless badge.name == "span" && badge["class"] == "power-badge power-badge--#{row['data-power']}" &&
                              badge.attributes.keys == [ "class" ] && badge.text == row["data-power"].capitalize && badge.element_children.empty?
      # The class marks a power nobody holds, under either of its words and no other: the glyph is that of the word, so the class, the glyph and the word agree.
      found << "state" unless state.name == "span" && state.attributes.keys == [ "class" ] &&
                              (([ "Submitted", "Not submitted" ].include?(state.text) && state["class"] == "seat-status__state" && state.element_children.map(&:name) == [ "svg" ]) ||
                               ([ "Not joined", "Absent" ].include?(state.text) && state["class"] == "seat-status__state seat-status__absent" && state.element_children.map { |node| node["class"].split.last } == [ "glyph--absent" ]) ||
                               (state.text == NOTHING_TO_DO && state["class"] == "seat-status__state" && state.element_children.empty?))
    end
    found
  end

  it "has the same payloads, in the same count and order, whatever the orders are" do
    expect(quiet.size).to eq(6) # a join sends a snapshot too
    expect(busy).to eq(quiet)
  end

  it "matches an exact allowlist of elements, attributes and text" do
    (quiet + busy + catch_ups + later).each { |payload| expect(violations(payload)).to be_empty }
  end

  it "says only five states, with the absent glyph and class only on an Absent or Not joined row, and no order, count or digit in any row" do
    allowed = [ "Absent", "Not joined", "Submitted", "Not submitted", NOTHING_TO_DO ]
    seen = []

    (quiet + busy + catch_ups + later).each do |payload|
      Nokogiri::HTML5.fragment(payload).css("li.seat-status__row").each do |row|
        state = row.at_css(".seat-status__state")
        seen << state.text
        absent = [ "Absent", "Not joined" ].include?(state.text)
        expect(allowed).to include(state.text)
        expect(state["class"].split.include?("seat-status__absent")).to eq(absent)
        expect(state.css("svg.glyph--absent").any?).to eq(absent)
        expect(state.element_children.size).to be <= 1
        expect(row.text.gsub(/\s+/, " ")).not_to match(/\d/)
      end
    end

    expect(seen.uniq).to include("Absent", "Not joined", "Not submitted", "Submitted") # the games above have powers nobody holds
  end

  it "sends a subscriber, byte for byte, the latest broadcast for the same state, and the same in both games" do
    expect(quiet_run[:catch_ups].size).to eq(6)
    (quiet_run[:catch_ups] + busy_run[:catch_ups]).each { |sent, latest| expect(sent).to eq(latest) }
    expect(busy_run[:catch_ups].map(&:first)).to eq(quiet_run[:catch_ups].map(&:first))
  end

  it "broadcasts nothing when a subscriber arrives" do
    game = Game.start!(host: host_account, power: "england").game
    stream = "seat_status:#{game.public_id}"
    expect(ActionCable.server).not_to receive(:broadcast)

    expect { catch_up(game) }.not_to(change { ActionCable.server.pubsub.broadcasts(stream).size })
  end

  it "has no province, order word, count, phase title or game id in its text, and no digit anywhere" do
    named = %w[lon nth eng edi lvp par bur yor] # every province the orders above name, by abbreviation
    provinces = named + named.map { |id| RulesEngine.province_name(id) }
    words = [ "Move", "Hold", "Support", "Convoy", "by convoy", "ordered", "units", "Spring", "Fall", "Movement" ]

    (quiet + busy + catch_ups).each do |payload|
      @game_ids.each { |id| expect(payload).not_to include(id) } # an all-letter public id has no digit to give it away
      text = Nokogiri::HTML5.fragment(payload).at_css("template").text.gsub(/\s+/, " ")
      (provinces + words).each { |word| expect(text).not_to match(/\b#{Regexp.escape(word)}\b/i), word }
      # The two glyph drawings hold digits (a size, path data) and are the only place any may be.
      expect(glyph_by_word.values.reduce(payload) { |text, svg| text.gsub(svg, "") }).not_to match(/\d/)
    end
  end

  # Two games, one retreat position, the same seats and submissions, and different saved orders. "Nothing to do" is read
  # from the position alone, so the broadcast and the catch-up are the same in both. The orders are written straight to the table:
  # what is saved is the one thing that must not matter.
  describe "with a retreat phase" do
    let(:position) do
      rules_position(units: [ [ :germany, :army, :par ], [ :russia, :army, :mos ] ], phase: "retreat",
                     dislodged: [ [ :england, :army, :lon, :nth ], [ :france, :army, :bre, :eng ] ])
    end

    def retreat_game(orders:)
      game = Game.start!(host: host_account, power: "england").game
      @game_ids << game.public_id
      france = game.take_seat!("france").first
      phase = game.open_phase
      phase.update_columns(position: position)
      england = game.seats.find_by(power: "england")
      orders.each do |seat_power, order|
        seat = seat_power == "england" ? england : france
        SavedOrder.create!(phase: phase, seat: seat, province: order.to_h["at"], content: order)
      end
      Submission.create!(phase: phase, seat: england)
      game.broadcast_seat_status
      stream = "seat_status:#{game.public_id}"
      [ ActionCable.server.pubsub.broadcasts(stream).map { |raw| JSON.parse(raw) }.last, catch_up(game) ]
    end

    let(:plain) { retreat_game(orders: []) }
    let(:busy_retreat) do
      retreat_game(orders: [ [ "england", rules_order(:retreat, :england, :lon, destination: { "province" => "wal", "coast" => nil }) ],
                             [ "france", rules_order(:disband, :france, :bre) ] ])
    end

    it "sends the same broadcast and the same catch-up whatever is saved" do
      expect(busy_retreat).to eq(plain)
    end

    it "reads Nothing to do for the five powers with nothing to order, and the other two as submitted and not submitted" do
      broadcast, caught = plain
      [ broadcast, caught ].each do |payload|
        expect(violations(payload)).to be_empty
        states = Nokogiri::HTML5.fragment(payload).at_css("template").css("li").to_h { |row| [ row["data-power"], row.at_css(".seat-status__state").text ] }
        expect(states).to eq("austria" => NOTHING_TO_DO, "england" => "Submitted", "france" => "Not submitted", "germany" => NOTHING_TO_DO,
                             "italy" => NOTHING_TO_DO, "russia" => NOTHING_TO_DO, "turkey" => NOTHING_TO_DO)
      end
      expect(caught).to eq(broadcast)
    end

    it "control: a glyph or an extra word beside Nothing to do is caught" do
      good = plain.first

      expect(violations(good.sub("Nothing to do", "Nothing to do, 2 ordered"))).not_to be_empty
      expect(violations(good.sub("Nothing to do", "#{glyph_for('Submitted')}Nothing to do"))).not_to be_empty
    end
  end

  it "control: the allowlist catches a leak on a row nobody holds, under either word" do
    { "Not joined" => quiet.first, "Absent" => later.first }.each do |word, good|
      expect(violations(good)).to be_empty, word
      leaks = [ good.sub(glyph_for(word), glyph_for("Not submitted")), good.sub(word, "#{word}, 2 ordered") ]
      leaks.each do |payload|
        expect(payload).not_to eq(good), "#{word}: the substitution changed nothing"
        expect(violations(payload)).not_to be_empty, word
      end
    end
  end

  it "control: the allowlist catches each kind of leak, so it is not vacuous" do
    good = quiet.first
    leaks = {
      "an order word beside a state" => good.sub("Not submitted", "Not submitted, 3 ordered"),
      "a word between the spans" => good.sub("</span> <span class=\"seat-status__state\">", "</span> Holds <span class=\"seat-status__state\">"),
      "an extra attribute" => good.sub('<li class="seat-status__row"', '<li data-orders="3" class="seat-status__row"'),
      "a different state word" => good.sub("Not submitted", "Moved"),
      "a different method" => good.sub("morph", "replace"),
      "text in the template" => good.sub("<template>", "<template>Hold "),
      "the glyph of the other word" => good.sub(glyph_for("Not submitted"), glyph_for("Submitted")),
      "a second child in the state span" => good.sub(%r{(<span class="seat-status__state">.*?)</span>}m) { "#{$1}<i></i></span>" },
      "the absent class on a row that is not Absent" => good.sub('<span class="seat-status__state"><svg', '<span class="seat-status__state seat-status__absent"><svg'),
      "a glyph that differs by a byte" => good.sub(glyph_for("Not submitted"), glyph_for("Not submitted").sub('stroke-width="2"', 'stroke-width="3"')),
      "a span written another way, with an extra attribute on its svg" => good.sub(%r{<span class="seat-status__state">(<svg )}) { %(<span class='seat-status__state'>#{$1}data-x="many" ) }
    }

    expect(violations(good)).to be_empty
    leaks.each do |name, payload|
      expect(payload).not_to eq(good), "#{name}: the substitution changed nothing"
      expect(violations(payload)).not_to be_empty, name
    end
  end
end

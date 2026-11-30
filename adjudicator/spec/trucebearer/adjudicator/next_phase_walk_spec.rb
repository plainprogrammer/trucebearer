# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/next_phase_reference"
require_relative "../../support/next_phase_walks"

# Whole years on random boards, against an independent reference (Story 9 of spec 038).
RSpec.describe "TA.next_phase on whole years" do
  threshold = TA::Map.classic.supply_centers.size / 2 + 1
  walks = NextPhaseWalks.walks(count: 150, seed: 3810) # each: an array of [given, step, from] (from: the phase adjudicated)
  odd = NextPhaseWalks.odd_positions(count: 100, seed: 3811)

  it "gives, at every step, what the reference gives (AC-9.1)" do
    expect(walks.size).to eq(150)
    walks.each_with_index do |triples, index|
      triples.each_with_index do |(given, step, _), at|
        expected = NextPhaseReference.step(given)
        expect(step.position.to_h).to eq(expected[:position]), "walk #{index} step #{at}"
        expect(step.winner).to eq(expected[:winner]), "walk #{index} step #{at}"
        expect(step.skipped).to eq(expected[:skipped]), "walk #{index} step #{at}"
      end
    end
  end

  it "keeps the invariants of a year (AC-9.2)" do
    walks.each_with_index do |triples, index|
      triples.each do |given, step, _|
        after = step.position
        fall_end = given.season == :fall && given.phase == :retreat && given.dislodged_units.empty?
        expect(after.units).to eq(given.units), "walk #{index}"
        expect(after.ownership.values.tally.count { |_, n| n >= threshold }).to be <= 1, "walk #{index}"
        if fall_end
          changed = after.ownership.reject { |center, power| given.ownership[center] == power }
          expect(changed).to all(satisfy { |center, power| given.units.any? { |u| u.power == power && u.location.province == center } }), "walk #{index}"
        else
          expect(after.ownership).to eq(given.ownership), "ownership changed outside the end of a fall, walk #{index}"
        end
        expect(after.year - given.year).to eq(given.phase == :adjustment || step.skipped == :adjustment ? 1 : 0), "walk #{index}"
        expect(TA::NextPhase.from_h(step.to_h)).to eq(step)
        expect(TA::Position.from_h(after.to_h)).to eq(after)
        expect(TA.next_phase(after)).to eq(step) if step.winner
      end
    end
  end

  it "takes the phases and seasons only as D3 allows, and goes on to the spring of 1903 unless a power wins (AC-9.2)" do
    walks.each_with_index do |triples, index|
      triples.each do |given, step, _|
        shape = [step.position.season, step.position.phase]
        ok = if given.phase == :adjustment then shape == [:spring, :movement]
             elsif !given.dislodged_units.empty? then step.position == given
             elsif given.season == :spring then shape == [:fall, :movement]
             else [[:fall, :retreat], [:fall, :adjustment], [:spring, :movement]].include?(shape)
             end
        expect(ok).to be(true), "walk #{index}: #{given.season} #{given.phase} to #{shape.inspect}"
      end
      last = triples.last[1]
      expect(last.winner || (last.position.year >= 1903)).to be_truthy, "walk #{index}"
    end
  end

  it "reaches every kind of step at least five times (AC-9.3)" do
    seen = NextPhaseWalks.kinds(walks.flatten(1))
    %i[retreat_pending retreat_unneeded adjustment_played skipped_nothing_due skipped_no_free_home winner seventeen_after_capture].each do |kind|
      expect(seen[kind]).to be >= 5, "#{kind}: #{seen[kind]}"
    end
  end

  it "steps an adjudicated adjustment phase on to the spring of the next year (AC-9.4)" do
    played = walks.select { |triples| triples.any? { |_, step, _| step.position.phase == :adjustment } }
    expect(played.size).to be >= 20
    played.each do |triples|
      given = triples.find { |_, step, _| step.position.phase == :adjustment }[1].position
      adjudicated = TA.adjudicate(given, [])
      over = TA.next_phase(adjudicated.position)
      expect([over.position.season, over.position.year, over.position.phase]).to eq([:spring, given.year + 1, :movement])
      expect(over.position.units).to eq(adjudicated.position.units)
    end
  end

  it "answers each odd hand-made position as the reference does, and raises only for a movement position (AC-9.5, AC-6.3)" do
    expect(odd.size).to eq(100)
    expect(odd.count { |p| p.phase == :retreat && p.season == :fall && p.dislodged_units.empty? }).to be >= 5
    expect(odd.count { |p| p.phase == :retreat && p.dislodged_units.empty? && !p.standoffs.empty? }).to be >= 3
    expect(odd.count { |p| p.phase == :adjustment && !p.dislodged_units.empty? }).to be >= 10
    odd.each_with_index do |position, index|
      if position.phase == :movement
        expect { TA.next_phase(position) }.to raise_error(TA::InvalidInput), "odd #{index}"
      else
        step = TA.next_phase(position)
        expected = NextPhaseReference.step(position)
        expect([step.position.to_h, step.winner, step.skipped]).to eq([expected[:position], expected[:winner], expected[:skipped]]), "odd #{index}"
      end
    end
  end
end

# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/next_phase_fixtures"

# The hand-written scenarios of the step between phases (docs/testing.md, "DATC fixtures"). The DATC has no cases for the step between phases.
RSpec.describe "spec/next_phase fixtures" do
  it "holds the 25 scenarios, each named by a number and a slug" do
    expect(NextPhaseFixtures.files.size).to eq(25)
    expect(NextPhaseFixtures.files.map { File.basename(_1) }).to all(match(/\A\d\d-[a-z0-9-]+\.yml\z/))
    expect(NextPhaseFixtures.files.map { File.basename(_1)[0, 2].to_i }).to eq((1..25).to_a)
  end

  NextPhaseFixtures.load_all.each do |scenario|
    it "gives the expected next position, winner and skipped phase: #{scenario.name}" do
      step = TA.next_phase(scenario.given)
      expect(step.position.to_h).to eq(scenario.expected_position.to_h)
      expect(step.winner).to eq(scenario.winner)
      expect(step.skipped).to eq(scenario.skipped)
    end
  end

  describe "the loader" do
    good = { "summary" => "s", "given" => { "season" => "spring", "year" => 1901, "phase" => "retreat", "units" => [], "ownership" => {} },
             "expect" => { "position" => "same", "winner" => nil, "skipped" => nil } }

    it "accepts a well-formed scenario" do
      expect(NextPhaseFixtures.parse(good, "01-ok").name).to eq("01-ok")
    end

    it "rejects a missing or unknown key, at each level" do
      expect { NextPhaseFixtures.parse(good.reject { |k, _| k == "given" }, "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /given/)
      expect { NextPhaseFixtures.parse(good.merge("extra" => 1), "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /extra/)
      expect { NextPhaseFixtures.parse(good.merge("given" => good["given"].merge("colour" => 1)), "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /colour/)
      expect { NextPhaseFixtures.parse(good.merge("given" => good["given"].reject { |k, _| k == "year" }), "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /year/)
      expect { NextPhaseFixtures.parse(good.merge("expect" => { "position" => "same", "winner" => nil }), "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /skipped/)
      expect { NextPhaseFixtures.parse(good.merge("expect" => good["expect"].merge("position" => { "season" => "fall" })), "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /year|phase|units/)
    end

    it "rejects a center given to two powers, and an unreadable position" do
      twice = good.merge("given" => good["given"].merge("ownership" => { "par" => "france" }, "owners" => { "germany" => ["par"] }))
      expect { NextPhaseFixtures.parse(twice, "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /par/)
      bad_unit = good.merge("given" => good["given"].merge("units" => [{ "power" => "france", "type" => "army", "at" => "xyz" }]))
      expect { NextPhaseFixtures.parse(bad_unit, "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /bad position/)
    end
  end
end

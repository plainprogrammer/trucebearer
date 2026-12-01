require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 046 D9, AC-3.2: the one step of a build. Every choice is a build the gem lists for that province.
RSpec.describe BuildChoices do
  include RulesHelpers

  # Russia owns its four home centers and has no units, so it is owed four builds and every home center is free.
  let(:position) { rules_position(units: [], ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia }, phase: "adjustment", season: "fall") }

  def choices_for(province, ordered: false, pos: position) = described_class.new(pos, "russia", province, ordered: ordered)

  def legal_at(province, pos: position) = RulesEngine.legal_builds(pos, "russia").map(&:to_h).select { |h| h["at"] == province }

  it "offers exactly the builds the gem lists for the province, an army, a fleet and each coast of a split coast, in the gem's order" do
    step = choices_for("stp").step({})

    expect(step.title).to eq("What to build?")
    expect(step.trail).to be_empty
    expect(step.back).to be_nil
    expect(step.choices.map(&:words)).to eq([ "Army", "Fleet, north coast", "Fleet, south coast" ])
    expect(step.choices.map { |choice| JSON.parse(choice.save) }).to eq(legal_at("stp"))
    expect(step.choices.map(&:draft)).to all(be_nil)
  end

  it "offers an army and a fleet on a coastal province with one coast, and only an army inland" do
    expect(choices_for("sev").step({}).choices.map(&:words)).to eq([ "Army", "Fleet" ])
    expect(choices_for("mos").step({}).choices.map(&:words)).to eq([ "Army" ])
    expect(choices_for("mos").step({}).choices.map { |choice| JSON.parse(choice.save) }).to eq(legal_at("mos"))
  end

  it "offers No build here, saving a blank, only when a build is saved" do
    expect(choices_for("war").step({}).choices.map(&:words)).not_to include("No build here")

    clear = choices_for("war", ordered: true).step({}).choices.last
    expect([ clear.words, clear.save ]).to eq([ "No build here", "" ])
  end

  it "gives nil for any draft, since a build is one step" do
    [ { "kind" => "build" }, { "bad" => "1" }, { "kind" => 1 } ].each do |draft|
      expect(choices_for("stp").step(draft)).to be_nil, draft.inspect
    end
  end

  it "gives nil for a province the gem lists no build for, whether not a home center, occupied or not owned" do
    occupied = rules_position(units: [ [ :russia, :army, :mos ] ], ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia, nwy: :russia },
                              phase: "adjustment", season: "fall")

    expect(choices_for("nwy").step({})).to be_nil
    expect(choices_for("mos", pos: occupied).step({})).to be_nil
    expect(choices_for("xyz").step({})).to be_nil
  end

  it "gives nil in a position where the power has no build due" do
    none = rules_position(units: [ [ :russia, :army, :mos ] ], ownership: { mos: :russia }, phase: "adjustment", season: "fall")

    expect(choices_for("stp", pos: none).step({})).to be_nil
  end
end

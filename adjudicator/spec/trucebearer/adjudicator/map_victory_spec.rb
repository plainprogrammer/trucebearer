# frozen_string_literal: true

require "tmpdir"
require "yaml"
require "trucebearer/adjudicator"

# The solo-victory threshold is map data (spec 038, D4).
RSpec.describe "Map#victory_centers" do
  TA = Trucebearer::Adjudicator unless defined?(TA)
  data_path = File.expand_path("../../../data/maps/classic.yml", __dir__)

  it "is 18, more than half of the 34 supply centers (AC-5.7)" do
    map = TA::Map.classic
    expect(map.victory_centers).to eq(18)
    expect(map.supply_centers.size).to eq(34)
    expect(map.victory_centers * 2).to be > map.supply_centers.size
  end

  # Loads a copy of the data file with the key changed, through the private loader (AC-5.8).
  def load_with(path, value, drop: false)
    raw = YAML.safe_load_file(File.expand_path("../../../data/maps/classic.yml", __dir__), permitted_classes: [], aliases: false)
    drop ? raw.delete("victory_centers") : raw["victory_centers"] = value
    File.write(path, YAML.dump(raw))
    TA::Map.send(:from_file, path)
  end

  it "loads a copy that says 18, and refuses a missing, non-integer, too small or too large value (AC-5.8)" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "map.yml")
      expect(load_with(path, 18).victory_centers).to eq(18)
      expect { load_with(path, nil, drop: true) }.to raise_error(TA::InvalidInput, /victory_centers/)
      ["18", 18.0, 0, 17, 35, -1].each do |bad|
        expect { load_with(path, bad) }.to raise_error(TA::InvalidInput, /victory_centers/), "value #{bad.inspect}"
      end
    end
  end

  it "keeps the data file's key where the loader reads it" do
    expect(YAML.safe_load_file(data_path, permitted_classes: [], aliases: false)["victory_centers"]).to eq(18)
  end
end

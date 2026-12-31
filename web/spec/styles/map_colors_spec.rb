require "rails_helper"
require_relative "../support/stylesheets"

# The board map's own colors: a supply center's province is tinted with a pale form of its owner's color, and every unit has a
# white outline (docs/architecture.md, "Reference map").
RSpec.describe "The board map's colors" do
  let(:colors) { Stylesheets.color_tokens }

  %w[austria england france germany italy russia turkey].each do |power|
    it "keeps the labels, the #{power} drawings and the outline readable on its tint" do
      tint = BoardMap.tint(power)
      color = colors.fetch("--color-power-#{power}")

      expect(Contrast.ratio(colors.fetch("--color-text"), tint)).to be >= 4.5
      expect(Contrast.ratio(color, tint)).to be >= 3.0
      expect(Contrast.ratio(color, colors.fetch("--color-on-power"))).to be >= 4.5
    end
  end

  it "keeps the abbreviations readable on their outline, on every fill of the map and on every tint" do
    base = Rails.root.join("app/assets/images/map/classic-realistic.svg").read
    fills = %w[map-frame map-neutral map-area--land map-area--sea map-area--impassable].map { |name| base[/\.#{name}\)\{fill:(#\h{6})/, 1] }
    tints = %w[austria england france germany italy russia turkey].map { BoardMap.tint(_1) }

    expect(fills).to all(be_present)
    [ colors.fetch("--color-on-power"), *fills, *tints ].each do |ground|
      expect(Contrast.ratio(colors.fetch("--color-text"), ground)).to be >= 4.5, ground
    end
  end

  it "tints with a fifth of the owner's color and the rest of the land color" do
    owner, land = [ "--color-power-france", "--color-ice-pale" ].map { |name| Contrast.rgb(colors.fetch(name)) }
    mixed = owner.zip(land).map { |o, l| format("%02x", ((0.2 * o) + (0.8 * l)).round) }.join

    expect(BoardMap.tint("france")).to eq("##{mixed}")
  end

  it "takes the base map's land color from the token it mixes" do
    base = Rails.root.join("app/assets/images/map/classic-realistic.svg").read

    expect(base).to include(".map-area--land){fill:#{colors.fetch('--color-ice-pale')};")
  end
end

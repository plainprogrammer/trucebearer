require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 046 D14: .adjust-count is a block of text, written by one partial, and a count of zero draws nothing.
RSpec.describe AdjustCountHelper, type: :helper do
  include RulesHelpers

  def page(html) = Nokogiri::HTML5.fragment(html)

  def duties(units:, ownership:, power: "england", **rest)
    Duties.for(rules_position(units: units, ownership: ownership, phase: "adjustment", season: "fall", **rest), power)
  end

  let(:two_builds) { duties(units: [ [ :england, :army, :yor ], [ :england, :fleet, :nth ] ], ownership: { lon: :england, edi: :england, lvp: :england, nwy: :england }) }
  let(:one_disband) { duties(units: [ [ :england, :army, :lon ], [ :england, :army, :yor ] ], ownership: { lon: :england }) }

  it "says Build, the number due and how many are chosen" do
    line = page(helper.adjust_count(two_builds, 1)).at_css("p.adjust-count")

    expect(line.at_css(".adjust-count__kind").text).to eq("Build 2")
    expect(line.at_css(".adjust-count__chosen").text).to eq("1 chosen")
    expect(line.text.squish).to eq("Build 2 1 chosen")
  end

  it "says Disband when disbands are due" do
    expect(page(helper.adjust_count(one_disband, 0)).at_css(".adjust-count").text.squish).to eq("Disband 1 0 chosen")
  end

  it "draws nothing when nothing is due, and nothing outside an adjustment phase" do
    balanced = duties(units: [ [ :england, :army, :lon ] ], ownership: { lon: :england })
    movement = Duties.for(RulesEngine.starting_position, "england")

    expect(helper.adjust_count(balanced, 0)).to be_blank
    expect(helper.adjust_count(movement, 0)).to be_blank
  end

  it "adds no color or typeface of its own: it is body text, and the number is not in the mono face" do
    css = File.read(Rails.root.join("app/assets/stylesheets/components.css"))
    block = css.scan(/\.adjust-count[\w-]*\s*\{[^}]*\}/m).join

    expect(block).not_to be_empty
    expect(block).not_to match(/font-family|--font-mono|#[0-9a-f]{3,6}|rgb\(|oklch\(/i)
    expect(helper.adjust_count(two_builds, 0)).not_to include("mono")
  end

  it "is written only by its partial: no other view, helper, model or controller names the class" do
    root = Rails.root
    files = Dir.glob(root.join("app/{views,helpers,models,controllers}/**/*")).select { |path| File.file?(path) }
    writers = files.select { |path| File.read(path).include?("adjust-count") }.map { |path| path.delete_prefix("#{root}/") }

    expect(writers).to eq([ "app/views/seat_orders/_adjust_count.html.erb" ])
  end
end

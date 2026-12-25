require "rails_helper"
require_relative "../support/rules_helpers"

# The two sentences about a dislodged unit: the line for one with nowhere to retreat, and the banner on the host's results.
RSpec.describe DislodgedWordsHelper, type: :helper do
  include RulesHelpers

  def text(html) = Nokogiri::HTML5.fragment(html).text

  def banner(type, province, coast = nil) = PhaseResults::Banner.new(power: "france", unit_type: type, province: province, coast: coast)

  def stuck(*dislodged, others: %i[vie bud gal tri tyr])
    position = rules_position(units: others.map { |province| [ :germany, :army, province ] }, phase: "retreat", dislodged: dislodged)
    Duties.for(position, "austria")
  end

  it "words an army's nowhere-to-retreat line with the province's abbreviation" do
    duties = stuck([ :austria, :army, :vie, :boh ])

    expect(helper.disband_notes(duties).map { |note| text(note) }).to eq([ "Your army in VIE has nowhere to retreat, so it will be disbanded." ])
  end

  it "gives an idle retreating power its lines as its reasons" do
    duties = stuck([ :austria, :army, :vie, :boh ])

    expect(helper.duty_reasons(duties).map { |note| text(note) }).to eq([ "Your army in VIE has nowhere to retreat, so it will be disbanded." ])
  end

  it "gives a power with no dislodged unit the reason Duties has" do
    expect(helper.duty_reasons(stuck)).to eq([ "None of your units was dislodged." ])
  end

  it "words the banner for an army" do
    expect(text(helper.dislodged_banner_words(banner("army", "par")))).to eq("France's army in PAR was dislodged. It retreats or disbands in the next phase.")
  end
end

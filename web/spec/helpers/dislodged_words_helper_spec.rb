require "rails_helper"
require_relative "../support/rules_helpers"

# The two sentences about a dislodged unit: the line for one with nowhere to retreat, and the banner on the host's results.
RSpec.describe DislodgedWordsHelper, type: :helper do
  include RulesHelpers

  def text(html) = Nokogiri::HTML5.fragment(html).text

  def banner(type, province, coast = nil) = PhaseResults::Banner.new(power: "france", unit_type: type, province: province, coast: coast)

  # armies and fleets: the provinces held, which is what leaves a dislodged unit nowhere to go.
  def stuck(*dislodged, armies: %i[vie bud gal tri tyr], fleets: [])
    units = armies.map { |province| [ :germany, :army, province ] } + fleets.map { |province| [ :germany, :fleet, province ] }
    position = rules_position(units: units, phase: "retreat", dislodged: dislodged)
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

  { "nc" => "north coast", "sc" => "south coast" }.each do |coast, word|
    it "words a stuck fleet on Spain's #{word} with its coast, the abbreviation staying markup" do
      duties = stuck([ :austria, :fleet, :spa, :mao, coast ], armies: %i[gas por mar], fleets: %i[gol wes])
      line = helper.disband_notes(duties).first

      expect(text(line)).to eq("Your fleet in Spain (SPA), #{word}, has nowhere to retreat, so it will be disbanded.")
      expect(line).to be_html_safe
      expect(line).to include('<span class="mono">SPA</span>')
    end

    it "words the banner for a fleet on Spain's #{word}" do
      expect(text(helper.dislodged_banner_words(banner("fleet", "spa", coast))))
        .to eq("France's fleet in Spain (SPA), #{word}, was dislodged. It retreats or disbands in the next phase.")
    end
  end

  it "keeps a stuck army's line on a split-coast province as it was" do
    duties = stuck([ :austria, :army, :spa, :mar ], armies: %i[mar gas por])

    expect(text(helper.disband_notes(duties).first)).to eq("Your army in SPA has nowhere to retreat, so it will be disbanded.")
  end

  it "words the banner for an army" do
    expect(text(helper.dislodged_banner_words(banner("army", "par")))).to eq("France's army in PAR was dislodged. It retreats or disbands in the next phase.")
  end
end

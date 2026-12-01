require "rails_helper"
require_relative "../support/secrecy_routes"
require_relative "../support/results_fixtures"

# Spec 082 AC-4.3, AC-4.7: no swept page but the style guide draws the absent glyph, and a banner written through the layout's flash carries its glyph.
RSpec.describe "Glyphs on the pages", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let!(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }

  it "draws the absent glyph on no swept page but inside an Absent state of the seat list, and the style guide's elsewhere (AC-4.3, spec 048 AC-6.3)" do
    context = SecrecyRoutes::Context.new(id: id, code: game.join_code, host_token: created.host_token, france_token: "unused")
    checked = 0
    drawn_on = []

    SecrecyRoutes.sweeps(context).each do |label, sweep|
      next if sweep[:path] == "/styleguide"

      created.session.get sweep[:path]
      page = Nokogiri::HTML5(created.session.response.body)
      expect(page.css("svg.glyph--absent").map { |svg| [ svg.parent["class"], svg.parent.text ] }.uniq).to all(eq([ "seat-status__state seat-status__absent", "Absent" ])), "#{label} #{sweep[:path]}"
      drawn_on << sweep[:path] if page.at_css("svg.glyph--absent")
      checked += 1
    end

    expect(checked).to be >= 12
    expect(drawn_on).to include("/games/#{id}") # six powers nobody holds
  end

  it "draws the style guide's absent glyph there, and only there (AC-7.1)" do
    get "/styleguide"

    expect(response.body).to include("glyph--absent")
  end

  it "shows the seat list's glyphs on the seat page and the host page (AC-4.1)" do
    [ "/games/#{id}", "/games/#{id}/host" ].each do |path|
      created.session.get path
      page = Nokogiri::HTML5(created.session.response.body)

      expect(page.css("#seat-status .seat-status__state svg.glyph").size).to eq(7), path
    end
  end

  it "draws each outcome tag of a revealed phase with the glyph of its kind, on a seat's results and the host's reading view (AC-3.4)" do
    england = game.seats.find_by(power: "england") || game.take_seat!("england").first
    england.save_orders!(game.current_phase, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
    created.session.post "/games/#{id}/host/phases/1/reveal"

    [ "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results" ].each do |path|
      created.session.get path
      tags = Nokogiri::HTML5(created.session.response.body).css(".outcome-tag")

      expect(tags).not_to be_empty, path
      tags.each do |tag|
        kind = tag["class"][/outcome-tag--(\w+)/, 1]
        expected = OutcomeHelper::OUTCOME_GLYPHS[kind]
        glyph = tag.at_css("svg.glyph")

        expect(glyph && glyph["class"].split.last).to eq(expected && "glyph--#{expected}"), "#{path} #{kind}"
      end
      expect(tags.map { |tag| tag["class"] }.join).to include("outcome-tag--succeeded")
    end
  end

  it "draws a banner that a redirect put in the flash with its glyph (AC-4.7)" do
    phase = game.current_phase
    phase.update_columns(adjudication: RulesEngine.adjudicate(RulesEngine.starting_position, []), revealed_at: Time.current)
    game.phases.create!(number: 2, position: RulesEngine.starting_position)

    created.session.get "/games/#{id}/host/phases/1/reveal"
    created.session.follow_redirect!
    banner = Nokogiri::HTML5(created.session.response.body).at_css(".banner--info")

    expect(banner).not_to be_nil
    expect(banner.element_children.first["class"].split).to include("glyph", "glyph--info")
    expect(banner.text).to eq("That phase was already revealed.")
  end
end

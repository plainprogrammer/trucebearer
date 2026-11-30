require "rails_helper"
require_relative "../support/secrecy_routes"

# Spec 082 AC-4.3, AC-4.7: no swept page but the style guide draws the absent glyph, and a banner written through the layout's flash carries its glyph.
RSpec.describe "Glyphs on the pages", type: :request do
  around { |example| with_passphrase { example.run } }

  let!(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }

  it "draws no absent glyph on any page the invariance sweep requests, the style guide excepted (AC-4.3)" do
    context = SecrecyRoutes::Context.new(id: id, code: game.join_code, host_token: created.host_token, france_token: "unused")
    checked = 0

    SecrecyRoutes.sweeps(context).each do |label, sweep|
      next if sweep[:path] == "/styleguide"

      created.session.get sweep[:path]
      expect(created.session.response.body).not_to include("glyph--absent"), "#{label} #{sweep[:path]}"
      checked += 1
    end

    expect(checked).to be >= 12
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

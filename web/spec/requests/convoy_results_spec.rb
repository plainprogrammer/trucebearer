require "rails_helper"
require_relative "../support/results_fixtures"

# What a result row says about an army's move across the sea, over HTTP, on every page that draws results
# (docs/behavior/results-and-history.md, "Results"). The real engine adjudicates each board.
RSpec.describe "Convoyed moves in result rows", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:phone) { created.session }

  let(:carried) { "Move to Norway (NWY) by convoy" }
  let(:army) { %i[england army lon] }
  let(:to_norway) { [ :move, :england, :lon, { destination: { "province" => "nwy", "coast" => nil } } ] }

  def convoy(power) = [ :convoy, power, :nth, { from: "lon", to: "nwy" } ]

  def pages = [ "/games/#{id}", "/games/#{id}/host", "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results" ]

  # The words, tags and note of each row for one power and province on one page.
  def rows_at(path, power: "england", province: "lon")
    phone.get path
    expect(phone.response).to have_http_status(:ok), path
    Nokogiri::HTML5(phone.response.body).css(".result-row[data-power=#{power}][data-province=#{province}]").map do |row|
      { words: row.at_css(".result-row__order").text, tags: row.css(".outcome-tag").map { |tag| tag.text.strip },
        note: row.at_css(".result-row__note")&.text }
    end
  end

  def expect_on_every_page(words:, tags:, power: "england", province: "lon")
    pages.each do |path|
      row = rows_at(path, power: power, province: province).first
      expect([ path, *row.values_at(:words, :tags) ]).to eq([ path, words, tags ])
    end
  end

  it "says by convoy when the mover's own fleet carried the army" do
    reveal_position!(game, units: [ army, %i[england fleet nth] ], orders: [ to_norway, convoy(:england) ])

    expect_on_every_page(words: carried, tags: [ "Succeeded" ])
  end

  it "says by convoy when another power's fleet carried the army" do
    reveal_position!(game, units: [ army, %i[france fleet nth] ], orders: [ to_norway, convoy(:france) ])

    expect_on_every_page(words: carried, tags: [ "Succeeded" ])
  end

  it "says by convoy beside Bounced" do
    reveal_position!(game, units: [ army, %i[england fleet nth], %i[russia army nwy] ], orders: [ to_norway, convoy(:england) ])

    expect_on_every_page(words: carried, tags: [ "Bounced" ])
  end

  it "says by convoy beside Bounced for an army that was dislodged" do
    attack = [ [ :move, :germany, :eng, { destination: { "province" => "lon", "coast" => nil } } ],
               [ :support_move, :germany, :wal, { from: "eng", to: "lon" } ] ]
    reveal_position!(game, units: [ army, %i[england fleet nth], %i[russia army nwy], %i[germany fleet eng], %i[germany army wal] ],
                           orders: [ to_norway, convoy(:england), *attack ])

    expect_on_every_page(words: carried, tags: [ "Dislodged", "Bounced" ])
  end

  it "says by convoy beside No route when no convoy was ordered" do
    reveal_position!(game, units: [ army, %i[england fleet nth] ], orders: [ to_norway ])

    expect_on_every_page(words: carried, tags: [ "No route" ])
  end

  it "says by convoy beside No route when the convoy was disrupted" do
    attack = [ [ :move, :germany, :hel, { destination: { "province" => "nth", "coast" => nil } } ],
               [ :support_move, :germany, :ska, { from: "hel", to: "nth" } ] ]
    reveal_position!(game, units: [ army, %i[england fleet nth], %i[germany fleet hel], %i[germany fleet ska] ],
                           orders: [ to_norway, convoy(:england), *attack ])

    expect_on_every_page(words: carried, tags: [ "No route" ])
    expect(rows_at("/games/#{id}/phases/1/results", province: "nth").first[:tags]).to eq([ "Dislodged", "Convoy disrupted" ])
  end

  it "says by convoy beside No route when the paradox rule set the fleet aside" do
    to = ->(province) { { "province" => province, "coast" => nil } }
    reveal_position!(game, units: [ %i[england fleet lon], %i[england fleet wal], %i[france army bre], %i[france fleet eng] ],
                           orders: [ [ :support_move, :england, :lon, { from: "wal", to: "eng" } ],
                                     [ :move, :england, :wal, { destination: to.("eng") } ],
                                     [ :move, :france, :bre, { destination: to.("lon") } ],
                                     [ :convoy, :france, :eng, { from: "bre", to: "lon" } ] ])
    expect(game.history.first.adjudication.to_h["paradox"]).to be(true)

    expect_on_every_page(words: "Move to London (LON) by convoy", tags: [ "No route" ], power: "france", province: "bre")
  end

  # A void order cannot be saved through a seat, so it is handed to the engine directly.
  it "keeps needs a convoy on a void move, beside the hold it was given" do
    position = rules_position(units: [ army ])
    revealed_phase_with_result(game, RulesEngine.adjudicate(position, [ move(:england, :lon, :nwy) ]), position: position)

    pages.each do |path|
      rows = rows_at(path)
      expect(rows.map { |row| row[:words] }).to eq([ "Move to Norway (NWY), needs a convoy", "Hold" ]), path
      expect(rows.first[:tags]).to eq([ "Not a legal order" ]), path
      expect(rows.last[:note]).to eq("Not a legal order, so it held"), path
    end
  end

  it "words replaced results from their own outcomes" do
    phase = reveal_position!(game, units: [ army, %i[england fleet nth] ], orders: [ to_norway, convoy(:england) ])
    phone.post "/games/#{id}/host/phases/1/reopen"
    phase.reload.update_columns(position: rules_position(units: [ army ])) # the host takes the fleet off the board
    phase.reload.reveal!

    words = ->(path) { rows_at(path).map { |row| row[:words] } }
    expect(words.call("/games/#{id}/phases/1/results")).to eq([ "Move to Norway (NWY), needs a convoy", "Hold" ])
    expect(words.call("/games/#{id}/phases/1/replaced/1")).to eq([ carried ])
  end
end

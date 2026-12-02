require "rails_helper"
require_relative "../support/results_fixtures"

# Spec 171 Stories 1 and 2: the reveal screen names each open board flag above the reveal button, and the reveal still works.
RSpec.describe "The reveal screen's flag warning", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france_and_token) { game.take_seat!("france") }
  let!(:england_and_token) { game.take_seat!("england") }
  let(:host) { created.session }
  let(:france) { phone(france_and_token.last) }
  let(:england) { phone(england_and_token.last) }

  def phone(token) = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: token } }
  def reveal_path(number = 1) = "/games/#{id}/host/phases/#{number}/reveal"
  def page(session = host) = Nokogiri::HTML5(session.response.body)
  def blocks = page.css(".drift-flag")
  def flag_for(session, note = nil) = session.post("/games/#{id}/phases/1/board-flag", params: { flag: { note: note } })
  def warning_html = page.css(".confirm__body section").map(&:to_html).join

  it "names the flag, the note, the editor and Dismiss, above Reveal orders (AC-1.1)" do
    flag_for(france, "My fleet is in Gascony")

    host.get reveal_path

    expect(page.at_css(".confirm__body h2").text).to eq("The board may not match the table")
    expect(page.at_css(".confirm__body > section > p").text).to include("You can still reveal")
    block = blocks.sole
    expect(block.at_css(".banner--warning").text.squish).to match(/France says the board doesn't match the table \(flagged at \d{1,2}:\d{2} (AM|PM) [A-Z]+\)\./)
    expect(block.text).to include('Note: "My fleet is in Gascony"')
    expect(block.text).to include("Fixing a unit or supply center of France clears this flag. Dismiss it if the board is right.")
    expect(block.at_css("a[href='/games/#{id}/host/phases/1/position']").text).to eq("Edit the board")
    expect(block.at_css("form")["action"]).to eq("/games/#{id}/host/phases/1/board-flags/#{BoardFlag.sole.id}/dismiss")
    expect(block.at_css("form button").text.squish).to eq("Dismiss")
    html = host.response.body
    expect(html.index("drift-flag")).to be < html.index("Reveal orders")
  end

  it "draws one block for each open flag, in power order, under one heading (AC-1.2)" do
    flag_for(france)
    flag_for(england)

    host.get reveal_path

    expect(page.css(".confirm__body h2").map(&:text)).to eq([ "The board may not match the table" ])
    expect(blocks.map { |block| block.at_css(".banner").text.squish[/\AWarning: (\w+)/, 1] }).to eq(%w[England France])
  end

  it "draws nothing with no flag, or with only an ended one (AC-1.3)" do
    host.get reveal_path
    expect(page.css(".confirm__body h2")).to be_empty
    expect(blocks).to be_empty

    flag_for(france)
    BoardFlag.sole.end!("edit", Time.current)
    host.get reveal_path
    expect(page.css(".confirm__body h2")).to be_empty
    expect(blocks).to be_empty

    flag_for(england)
    BoardFlag.order(:id).last.end!("dismissed", Time.current)
    host.get reveal_path
    expect(page.css(".confirm__body h2")).to be_empty
    expect(blocks).to be_empty
  end

  it "escapes a note that holds markup (AC-1.4)" do
    flag_for(france, "<script>alert(1)</script>")

    host.get reveal_path

    expect(host.response.body).not_to include("<script>alert(1)</script>")
    expect(blocks.sole.text).to include("<script>alert(1)</script>")
  end

  it "draws the same section whatever France has ordered (AC-1.5)" do
    flag_for(france, "Check Brest")
    host.get reveal_path
    before = warning_html

    order = rules_order(:hold, :france, :bre)
    france_and_token.first.save_orders!(game.open_phase, { order.to_h["at"] => json_of(order) }, submit: true)
    host.get reveal_path

    expect(before).to include("drift-flag")
    expect(warning_html).to eq(before)
  end

  it "sends no-store and the Turbo no-cache meta to the host, and the stranger response to anyone else (AC-1.6)" do
    flag_for(france, "my-secret-note")

    host.get reveal_path
    expect(host.response.headers["Cache-Control"]).to include("no-store")
    expect(page.css("meta[name='turbo-cache-control']").map { |meta| meta["content"] }).to eq([ "no-cache" ])

    stranger = open_session
    other = create_game(power: "germany")
    [ stranger, france, england, other.session ].each do |session|
      session.get reveal_path
      expect(session.response.status).to eq(404)
      expect(session.response.body).not_to include("my-secret-note")
    end
  end

  it "reveals with a flag open, writes no ending, and shows the next phase no flag (AC-2.1)" do
    flag_for(france, "Check Brest")

    host.post reveal_path

    expect(host.response.status).to eq(303)
    expect(URI(host.response.location).path).to eq("/games/#{id}/host")
    host.follow_redirect!
    expect(page.css(".banner").map { |banner| banner.text.squish }.join).to include("was revealed. It is now")
    expect(game.reload.phases.find_by(number: 1)).not_to be_open
    expect(BoardFlag.sole.cleared_at).to be_nil
    expect(BoardFlag.sole.cleared_by).to be_nil
    host.get reveal_path(2)
    expect(blocks).to be_empty
    host.get "/games/#{id}/host"
    expect(blocks).to be_empty
  end

  it "keeps the reveal form as it is with a flag open (AC-2.2)" do
    host.get reveal_path
    plain = page.at_css(".confirm__actions form")
    plain_fields = plain.css("input, button").map { |el| el["name"] || el.text.squish }

    flag_for(france)
    host.get reveal_path
    flagged = page.at_css(".confirm__actions form")

    expect(flagged["action"]).to eq(plain["action"])
    expect(flagged.css("input, button").map { |el| el["name"] || el.text.squish }).to eq(plain_fields)
    expect(flagged.at_css("button").text.squish).to eq("Reveal orders")
  end
end

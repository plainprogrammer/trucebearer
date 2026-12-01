require "rails_helper"

# Spec 049 Story 4 over HTTP: what the host and the flagging seat see after the host fixes the board through the editor.
RSpec.describe "Fixing the board ends the flag", type: :request do
  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france_and_token) { game.take_seat!("france") }
  let!(:england_and_token) { game.take_seat!("england") }
  let(:host) { created.session }
  let(:france) { phone(france_and_token.last) }
  let(:england) { phone(england_and_token.last) }
  let(:base) { "/games/#{id}/host/phases/1/position" }

  def phone(token) = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: token } }
  def page(session) = Nokogiri::HTML5(session.response.body)
  def flag_for(session) = session.post("/games/#{id}/phases/1/board-flag", params: { flag: { note: "x" } })
  def add(power, province) = host.post("#{base}/units", params: { unit: { power: power, type: "army", province: province, coast: "" } })

  it "removes the banner, says so on the seat's page and brings the form back (AC-4.1)" do
    flag_for(france)
    host.get "/games/#{id}/host"
    expect(page(host).css(".drift-flag").size).to eq(1)

    add("france", "bur")

    host.get "/games/#{id}/host"
    expect(page(host).css(".drift-flag")).to be_empty
    france.get "/games/#{id}"
    text = page(france).text.squish
    expect(text).to match(/The host changed the board at \d{1,2}:\d{2} (AM|PM) [A-Z]+, after your flag\. Check the list again\./)
    expect(page(france).at_css("section.board-check form")).not_to be_nil
    expect(page(france).text).to include("Army in Burgundy (BUR)")
    expect(BoardFlag.sole.cleared_at).to eq(PositionEdit.sole.created_at)
  end

  it "keeps the banner and the open state when the edit touches another power, or only the date (AC-4.3)" do
    flag_for(france)

    add("england", "wal")
    host.put "#{base}/date", params: { date: { season: "fall", year: "1901" } }

    host.get "/games/#{id}/host"
    expect(page(host).css(".drift-flag").size).to eq(1)
    france.get "/games/#{id}"
    expect(page(france).text).to include("You told the host at")
    expect(page(france).at_css("section.board-check form")).to be_nil
  end

  it "ends only the flags of the powers touched by an owner edit (AC-4.2)" do
    flag_for(france)
    flag_for(england)

    host.put "#{base}/owners", params: { owner: { center: "bel", power: "france" } } # unowned before: touches France only

    host.get "/games/#{id}/host"
    expect(page(host).css(".drift-flag .banner").map { |banner| banner.text.squish[/\AWarning: (\w+)/, 1] }).to eq([ "England" ])
  end

  it "keeps the flag when the edit is refused (AC-4.4)" do
    flag_for(france)

    add("france", "par") # Paris already holds a unit

    expect(host.response).to have_http_status(:unprocessable_content)
    expect(BoardFlag.sole.cleared_at).to be_nil
  end
end

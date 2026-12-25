require "rails_helper"
require_relative "../support/rules_helpers"

# The order screen's way back to the seat page, in every state that has orders to give (docs/behavior/orders.md, "Order pickers").
RSpec.describe "The order screen's link to the seat page", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:phone) { created.session }
  let(:path) { "/games/#{id}/phases/1/orders" }
  let(:own) { [ [ "Back to your seat", "/games/#{id}" ] ] }

  def page(session = phone) = Nokogiri::HTML5(session.response.body)
  def links(session = phone) = page(session).css(".app-actions a").map { |a| [ a.text.strip, a["href"] ] }

  it "links to the seat page after Submit orders, before submitting" do
    phone.get path

    expect(links).to eq(own)
    expect(page.css(".app-actions button, .app-actions a").map(&:name)).to eq(%w[button a])
    expect(page.at_css(".app-actions a")["class"]).to eq("button button--secondary")
  end

  it "keeps the link on a refused save" do
    phone.put path, params: { orders: { "mun" => "not an order" } }

    expect(phone.response).to have_http_status(:unprocessable_content)
    expect(links).to eq(own)
  end

  it "draws one link once submitted" do
    phone.put path, params: { submit: "1" }
    phone.get path

    expect(links).to eq(own)
    expect(page.css(".app-actions button")).to be_empty
  end

  it "draws the same link in a native shell" do
    headers = { "User-Agent" => NativeAgents::IOS }
    phone.get path, headers: headers
    expect(links).to eq(own)
    expect(page.css(".app-header")).to be_empty

    phone.put path, params: { submit: "1" }, headers: headers
    phone.get path, headers: headers
    expect(links).to eq(own)
  end

  describe "for a stepped-in host" do
    let(:screen) { "/games/#{id}/host/seats/france/phases/1/orders" }

    before { game.take_seat!("france") }

    def step_in(session) = session.post("/games/#{id}/host/seats/france/phases/1/step-in")

    it "links a stepped-in host to the host's own seat" do
      step_in(phone)
      phone.get screen

      expect(links).to eq([ [ "Your own seat", "/games/#{id}" ] ])
      expect(page.css(".app-actions button").size).to eq(1)
    end

    it "links a stepped-in host to the host's own seat when the power has nothing to order" do
      game.open_phase.update_columns(position: rules_position(units: [ %i[germany army vie] ], dislodged: [ %i[austria army vie boh] ],
                                                             season: "spring", phase: "retreat"))
      step_in(phone)
      phone.get screen

      expect(links).to eq([ [ "Your own seat", "/games/#{id}" ] ])
      expect(page.css(".app-actions button, .submit-bar")).to be_empty
    end

    it "links a stepped-in host to the host page when the browser holds no seat" do
      second = sign_in_session(created.account).first
      step_in(second)
      second.get screen

      expect(links(second)).to eq([ [ "Your own seat", "/games/#{id}/host" ] ])
    end
  end
end

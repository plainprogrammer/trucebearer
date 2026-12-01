require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 047 Story 6 (AC-6.1 to AC-6.4): every view of a revealed phase's results carries the changed-marker after a reopening, and none
# carries it for a phase that was never reopened.
RSpec.describe "Results revealed again", type: :request do
  include RulesHelpers
  include ActiveSupport::Testing::TimeHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let(:england) { game.seats.find_by(power: "england") }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:phase1) { game.phases.find_by(number: 1) }

  def page(session) = Nokogiri::HTML5(session.response.body)

  def phone = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france_and_token.last } }

  def reveal_reopen_reveal!(changed: true)
    france_and_token.first.save_orders!(phase1, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
    england.save_orders!(phase1, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
    travel_to(Time.utc(2026, 12, 1, 20, 41)) { phase1.reveal! }
    travel_to(Time.utc(2026, 12, 1, 20, 47)) { host.post "/games/#{id}/host/phases/1/reopen" }
    england.save_orders!(phase1.reload, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true) if changed
    travel_to(Time.utc(2026, 12, 1, 20, 52)) { phase1.reload.reveal! }
  end

  def views
    france = phone
    {
      "the seat page" => [ france, "/games/#{id}" ], "the seat's results page" => [ france, "/games/#{id}/phases/1/results" ],
      "the host page" => [ host, "/games/#{id}/host" ], "the host's results page" => [ host, "/games/#{id}/host/phases/1/results" ]
    }
  end

  it "shows the section marker and exactly one row marked on every view, and the other rows unmarked (AC-6.1)" do
    reveal_reopen_reveal!

    views.each do |label, (session, path)|
      session.get path
      doc = page(session)
      markers = doc.css(".changed-marker")
      expect(markers.size).to eq(2), label # the section's and one row's
      expect(markers.first.text.squish).to eq("The host reopened this phase at 8:47 PM UTC and revealed it again at 8:52 PM UTC. 1 result changed."), label
      row = doc.css(".result-row").select { |r| r.at_css(".changed-marker") }
      expect(row.size).to eq(1), label
      expect(row.first["data-power"]).to eq("england"), label
      expect(row.first.at_css(".changed-marker").text).to eq("Changed"), label
      expect(doc.css(".result-row").size).to be > 1, label
    end
  end

  it "says nothing changed, and marks no row, when every outcome is the same (AC-6.2)" do
    reveal_reopen_reveal!(changed: false)

    views.each do |label, (session, path)|
      session.get path
      doc = page(session)
      expect(doc.css(".changed-marker").map { |m| m.text.squish }).to eq([ "The host reopened this phase at 8:47 PM UTC and revealed it again at 8:52 PM UTC. Nothing changed." ]), label
    end
  end

  it "shows no marker for a phase that was never reopened (AC-6.3)" do
    france_and_token.first.save_orders!(phase1, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
    phase1.reveal!

    views.each do |label, (session, path)|
      session.get path
      expect(page(session).css(".changed-marker")).to be_empty, label
    end
  end

  it "shows no results, and so no marker, while the phase is open again (AC-6.3)" do
    reveal_reopen_reveal!
    host.post "/games/#{id}/host/phases/1/reopen"
    host.get "/games/#{id}/host"

    expect(page(host).css(".changed-marker, [data-results]")).to be_empty
  end

  it "is drawn only through its partial, and the replaced results are shown nowhere (AC-6.5)" do
    reveal_reopen_reveal!
    host.get "/games/#{id}/host/phases/1/results"
    body = host.response.body

    expect(body).not_to include("Move to North Sea (NTH)") # England's replaced order, which no page shows
    writers = Dir.glob(Rails.root.join("app/**/*")).select { |f| File.file?(f) && File.read(f).include?("changed-marker") }.map { |f| f.delete_prefix("#{Rails.root}/") }
    expect(writers - [ "app/assets/stylesheets/components.css" ]).to eq([ "app/views/results/_changed_marker.html.erb" ]) # the rule itself is in the stylesheet
  end
end

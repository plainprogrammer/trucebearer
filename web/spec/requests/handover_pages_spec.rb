require "rails_helper"
require_relative "../support/rules_helpers"

# What the others are told after a host deletes their account (docs/behavior/access.md, "Deleting an account"): the new
# host on their seat page, everyone in the history, and an admin in the two lists.
RSpec.describe "Pages after a hand-over", type: :request do
  include ActiveSupport::Testing::TimeHelpers
  include RulesHelpers

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:ann) { make_account(email: "ann@example.org") }
  let(:france_taken) { game.take_seat!("france") }
  let(:france) { france_taken.first.tap { |seat| seat.claim_by(ann) }.reload }
  let(:line) { "You host this game now. The last host deleted their account." }
  let(:sign_in_line) { "Your account hosts this game now. Sign in to run it." }

  before do
    france
    game.take_seat!("germany")
  end

  def page(session) = Nokogiri::HTML5(session.response.body)

  def hand_over = AccountDeletion.run!(created.account, choices: { id => "france" })

  # The new host's phone, signed in, with no seat cookie: the account opens France.
  def ann_phone = @ann_phone ||= sign_in_session(ann).first

  # A phone that holds France's seat by its cookie and is signed in as nobody.
  def cookie_phone
    @cookie_phone ||= open_session.tap { |phone| phone.get "/games/#{id}/seat-link", params: { token: france_taken.last } }
  end

  def notice(session)
    session.get "/games/#{id}"
    page(session).at_css("[data-new-host]")&.text&.squish
  end

  def history_rows(session)
    session.get "/games/#{id}/history"
    expect(session.response).to have_http_status(:ok)
    page(session).css("[data-handovers] [data-event-log] > li").map { |row| reading_text(row) }
  end

  describe "the notice on the new host's seat page" do
    it "says so to the signed-in host, with the way to the host page" do
      hand_over

      expect(notice(ann_phone)).to eq(line)
      expect(page(ann_phone).at_css("main [data-new-host] ~ h1")).to be_present # above the page's heading, where it can't be missed
      link = page(ann_phone).css("main a").find { |a| a.text.strip == "Go to the host page" }
      expect(link["href"]).to eq("/games/#{id}/host")
    end

    it "asks a signed-out phone that holds the seat to sign in" do
      cookie_phone
      hand_over

      expect(notice(cookie_phone)).to eq(sign_in_line)
      expect(page(cookie_phone).text).not_to include("Go to the host page")
    end

    it "stays through an open phase and goes with the next reveal, even one taken back" do
      hand_over
      travel_to(1.minute.from_now)
      expect(notice(ann_phone)).to eq(line)

      game.current_phase.reveal!
      expect(notice(ann_phone)).to be_nil

      game.reopen_latest!(1)
      expect(game.current_phase.number).to eq(1)
      expect(notice(ann_phone)).to be_nil
    end

    it "says nothing once the seat is released" do
      cookie_phone
      hand_over
      ann_phone.delete "/account/seats/#{id}"

      expect(notice(cookie_phone)).to be_nil
    end

    it "says nothing on a seat the host has reissued" do
      hand_over
      game.reissue_seat!(france)

      expect(notice(ann_phone)).to be_nil
    end

    it "says nothing on another seat, signed in or out" do
      hand_over
      _seat, token = game.take_seat!("italy")
      other = open_session
      other.get "/games/#{id}/seat-link", params: { token: token }

      expect(notice(other)).to be_nil
    end

    it "says nothing to another account that holds the phone" do
      cookie_phone
      hand_over
      sign_in_session(make_account(email: unique_email), session: cookie_phone)

      expect(notice(cookie_phone)).to be_nil
    end

    it "says nothing in a retired game" do
      hand_over
      expect(game.reload.new_host_notice?(france.reload)).to be(true)

      game.retire!

      expect(game.reload.new_host_notice?(france)).to be(false)
    end

    it "says nothing in a game finished by a draw of a phase revealed before the hand-over" do
      game.current_phase.reveal!
      travel_to(1.minute.from_now)
      hand_over
      game.reload.declare_draw!(1, by: ann.id)

      expect(game.reload).to be_finished
      expect(game.new_host_notice?(france.reload)).to be(false)
    end

    it "says nothing on an earlier hand-over's seat" do
      bob = make_account(email: "bob@example.org")
      germany = game.seats.find_by!(power: "germany").tap { |seat| seat.claim_by(bob) }.reload
      hand_over
      game.reload.hand_to!(germany)

      expect(game.new_host_notice?(france.reload)).to be(false)
      expect(game.new_host_notice?(germany)).to be(true)
    end

    it "is not shown for a game the maintainer assigned" do
      Game.assign_host!(game, ann)

      expect(notice(ann_phone)).to be_nil
    end
  end

  describe "the history" do
    let(:row) { "France took over as host at 12:00 PM UTC on 1 Dec 2026." }

    around { |example| travel_to(Time.utc(2026, 12, 1, 12)) { example.run } }

    it "says who took over and when, to a seat and to the host, while the first phase is open" do
      cookie_phone
      hand_over

      expect(history_rows(cookie_phone)).to eq([ row ])
      expect(history_rows(ann_phone)).to eq([ row ])
      expect(page(ann_phone).at_css("[data-handovers] time")["datetime"]).to eq("2026-12-01T12:00:00Z")
    end

    it "still says it in a retired game and after the maintainer assigns the game to someone else" do
      cookie_phone
      hand_over
      game.reload.retire!
      expect(history_rows(cookie_phone)).to eq([ row ])

      Game.assign_host!(game, make_account(email: unique_email))
      expect(history_rows(cookie_phone)).to eq([ row ])
    end

    it "has no such section in a game that was never handed over" do
      created.session.get "/games/#{id}/history"

      expect(page(created.session).at_css("[data-handovers]")).to be_nil
    end

    it "sits outside the timeline of phases" do
      hand_over
      game.current_phase.reveal!

      history_rows(ann_phone)

      expect(page(ann_phone).css("[data-handovers]").size).to eq(1)
      expect(page(ann_phone).at_css("[data-timeline] [data-handovers]")).to be_nil
      expect(page(ann_phone).css("[data-event-log]").size).to eq(1)
    end
  end

  # The wait before the account's connections are closed is only for the open pages: the server refuses the former host's
  # requests from the commit, whatever a page left open still shows.
  it "refuses the former host's phone from the commit, with no wait and before it reloads anything" do
    former = created.session

    AccountDeletion.run!(created.account, choices: { id => "france" }, settle: 0)

    former.get "/games/#{id}/host"
    expect(former.response).to have_http_status(:not_found)
    former.post "/games/#{id}/host/phases/1/reveal"
    expect(former.response).to have_http_status(:not_found)
    expect(game.phases.pluck(:revealed_at)).to eq([ nil ])
  end

  describe "what the new host can do" do
    let(:base) { "/games/#{id}/host" }

    before { hand_over }

    it "reveals" do
      ann_phone.post "#{base}/phases/1/reveal"

      expect(game.phases.find_by!(number: 1).revealed_at).to be_present
    end

    it "steps into the former host's seat, and it is recorded" do
      expect { ann_phone.post "#{base}/seats/england/phases/1/step-in" }.to change(StepIn, :count).by(1)
      ann_phone.get "#{base}/seats/england/phases/1/orders"

      expect(ann_phone.response).to have_http_status(:ok)
    end

    it "reissues the former host's seat, deleting its saved orders first" do
      england = game.seats.find_by!(power: "england")
      england.save_orders!(game.current_phase, { "lon" => json_of(move(:england, :lon, :nth)) })
      expect(england.orders_for(game.current_phase)).not_to be_empty

      ann_phone.post "#{base}/seats/england/reissue"

      expect(england.reload.orders_for(game.current_phase)).to be_empty
    end

    it "retires the game" do
      ann_phone.post "#{base}/retire"

      expect(game.reload).to be_retired
    end
  end

  describe "the admin lists" do
    let(:admin) { make_account(email: unique_email, admin: true) }
    let(:phone) { sign_in_session(admin).first }

    def host_lines
      phone.get "/admin/games"
      page(phone).css("[data-admin-game]").to_h { |row| [ row["data-admin-game"].to_i, row.at_css("dd").text[/Host: (.*?)\. Created/, 1] ] }
    end

    it "reads No host for a game its host left and No host yet for one nobody claimed" do
      game.current_phase.reveal!
      game.retire!
      legacy = legacy_game
      AccountDeletion.run!(created.account)

      expect(host_lines).to include(game.id => "No host", legacy.game.id => "No host yet")
    end

    it "names a deleted account as the sender of a used invitation" do
      sender = make_account(email: unique_email, admin: true)
      row, _token = Invitation.make!(sent_by: sender)
      row.accept!(make_account(email: "guest@example.org"))
      admin
      AccountDeletion.run!(sender)

      phone.get "/admin/invitations"

      expect(page(phone).at_css("[data-invitation='#{row.id}'] p").text.squish).to include("by guest@example.org. Sent by a deleted account.")
    end
  end
end

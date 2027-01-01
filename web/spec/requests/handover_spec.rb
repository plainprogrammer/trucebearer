require "rails_helper"

# A handed-over game on the phones (docs/behavior/access.md, "Deleting an account"): the new host has what any host who
# plays has, and the former host's phone is a guest's.
RSpec.describe "A handed-over game", type: :request do
  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:ann) { make_account(email: "ann@example.org") }
  let!(:france) { game.take_seat!("france").first.tap { |seat| seat.claim_by(ann) }.reload }

  before { game.take_seat!("germany") } # a held seat, so a step-in into it records without the marker for an unheld one

  def page(session) = Nokogiri::HTML5(session.response.body)

  def step_in(session, power) = session.post("/games/#{id}/host/seats/#{power}/phases/1/step-in")

  def screen(power) = "/games/#{id}/host/seats/#{power}/phases/1/orders"

  # The hand-over with what the deletion does to the former host beside it: their sessions go.
  def hand_over
    game.hand_to!(france)
    created.account.sessions.delete_all
  end

  it "opens the new host's own seat with no step-in, and lists the former host's power to step into" do
    hand_over
    phone = sign_in_session(ann).first

    phone.get "/games/#{id}"
    expect(page(phone).at_css("h1").text).to eq("You hold France")

    phone.get "/games/#{id}/host"
    expect(phone.response).to have_http_status(:ok)
    powers = page(phone).css("[data-step-in-entry] a").map { |link| link["href"][%r{/seats/(\w+)/}, 1] }
    expect(powers).to include("england")
    expect(powers).not_to include("france")
  end

  it "leaves the former host's phone an ordinary guest seat, old step-in cookie and all" do
    step_in(created.session, "germany")
    expect(StepIn.count).to eq(1)
    hand_over

    created.session.get "/games/#{id}"
    expect(page(created.session).at_css("h1").text).to eq("You hold England")
    expect(page(created.session).css("a[href^='/games/#{id}/host'], .banner--warning")).to be_empty

    [ "/games/#{id}/host", screen("germany") ].each do |path|
      created.session.get path
      expect(created.session.response).to have_http_status(:not_found), path
    end
  end

  it "does not carry the former host's step-in to the new host on the same browser" do
    travel_to(1.minute.from_now) # one instant for the step-in and the hand-over, after the seats were taken
    step_in(created.session, "germany")
    created.session.get screen("germany")
    expect(created.session.response).to have_http_status(:ok) # the step-in is live before the hand-over
    hand_over
    sign_in_session(ann, session: created.session)

    created.session.get "/games/#{id}/host"
    expect(created.session.response).to have_http_status(:ok)
    expect(page(created.session).css(".banner--warning")).to be_empty
    created.session.get screen("germany")
    expect(created.session.response).to have_http_status(:not_found)

    travel 1.second
    step_in(created.session, "germany")
    created.session.get screen("germany")
    expect(created.session.response).to have_http_status(:ok)
  end

  it "reads the home page with no more queries for three handed-over games than for one" do
    hand_over
    phone = sign_in_session(ann).first
    phone.get "/"
    one = queries_during { phone.get "/" }

    2.times do
      more = create_game(power: "england")
      seat = more.game.take_seat!("france").first.tap { |taken| taken.claim_by(ann) }.reload
      more.game.hand_to!(seat)
    end

    expect(queries_during { phone.get "/" }).to eq(one)
    games = page(phone).css("a[href^='/games/']").filter_map { |link| link["href"][%r{\A/games/[A-Za-z0-9]{12}}] }
    expect(games.uniq.size).to eq(3)
  end

  include ActiveSupport::Testing::TimeHelpers
end

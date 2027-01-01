require "rails_helper"
require_relative "../support/rules_helpers"

# A hand-over shows nobody an order (docs/behavior/secrecy.md, "Order secrecy"): the new host and the former one read every page the same
# whatever another seat has ordered, until the new host records a step-in. It sweeps the route table as the order
# secrecy spec does.
RSpec.describe "Order secrecy after a hand-over", type: :request do
  include RulesHelpers

  around do |example|
    level = Rails.logger.level
    Rails.logger.level = Logger::WARN # the sweep makes many requests, and no example here reads the log
    example.run
  ensure
    Rails.logger.level = level
  end

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:ann) { make_account(email: "ann@example.org") }
  let!(:france) { game.take_seat!("france") }
  let!(:germany) { game.take_seat!("germany").first }
  let(:england) { game.seats.find_by!(power: "england") }
  let(:context) { SecrecyRoutes::Context.new(id: id, code: game.join_code, host_account: ann, france_token: france.last) }

  # The two the hand-over changes: the account that hosts now, and the phone of the one who left.
  let(:new_host) { sign_in_session(ann).first }
  let(:former_host) { created.session }

  before do
    france.first.claim_by(ann)
    AccountDeletion.run!(created.account, choices: { id => "france" })
    game.reload
  end

  # [ the seat whose orders change, its unit, the two orders ]
  CHANGES = { "england" => [ "lon", :nth, :eng ], "france" => [ "bre", :mao, :eng ], "germany" => [ "kie", :den, :hol ] }.freeze

  def order_seat(power, to)
    seat = game.seats.find_by!(power: power)
    province, = CHANGES.fetch(power)
    seat.save_orders!(game.current_phase, { province => json_of(move(power.to_sym, province.to_sym, to)) })
  end

  def normalized(response)
    status, body, headers, cookies = comparable(response, id)
    body = body.gsub(/(name="csrf-token" content=")[^"]*/, '\1TOKEN').gsub(/(name="authenticity_token" value=")[^"]*/, '\1TOKEN')
    body = "(exception page)" if body.include?("Action Controller: Exception caught") # a missing record in test: it prints the request
    [ status, body, headers, cookies.map { |line| line.sub(/expires=[^;]*/, "expires=TIME") } ]
  end

  def snapshot(session)
    Rails.cache.clear
    SecrecyRoutes.sweeps(context).to_h do |label, item|
      requester = item[:entry][:fresh] ? open_session : session
      requester.get item[:path]
      [ label, normalized(requester.response) ]
    end
  end

  def unchanged_when(power, viewers)
    order_seat(power, CHANGES.fetch(power)[1])
    before = viewers.transform_values { |session| snapshot(session) }
    order_seat(power, CHANGES.fetch(power)[2])
    viewers.each do |name, session|
      changed = snapshot(session).reject { |label, response| response == before.fetch(name).fetch(label) }.keys
      expect(changed).to be_empty, "#{name} saw #{power}'s orders change on #{changed.join('; ')}"
    end
  end

  it "reads real pages, each viewer their own seat" do
    [ new_host, former_host ].each { |session| session.get "/games/#{id}" }

    expect([ new_host, former_host ].map { |session| Nokogiri::HTML5(session.response.body).at_css("h1").text }).to eq([ "You hold France", "You hold England" ])
  end

  it "shows the new host nothing of the former host's orders" do
    unchanged_when("england", "the new host" => new_host)
  end

  it "shows the former host nothing of the new host's orders" do
    unchanged_when("france", "the former host" => former_host)
  end

  it "shows neither of them a third seat's orders" do
    unchanged_when("germany", "the new host" => new_host, "the former host" => former_host)
  end
end

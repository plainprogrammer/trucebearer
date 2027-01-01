require "rails_helper"

# A step-in and a reissue at the same time, on two real database connections. It goes through a request because a request runs with
# the query cache on, and the cache can answer a read made under the lock with what the same request read before it.
RSpec.describe "Stepping into a power while its seat is handed to a player", type: :request do
  # With the fixture transaction on, both threads would share one connection, and the other thread's write would empty the cache.
  self.use_transactional_tests = false

  after { [ StepIn, Reissue, Phase, Seat, Game, Session, Account ].each(&:delete_all) }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:host) { created.session }
  let(:confirmation) { "/games/#{game.public_id}/host/seats/turkey/phases/1/step-in" }

  # Reissues Turkey on another connection, after the page's checks have read the seat and before Game#step_in! runs.
  def reissue_before_the_write
    allow_any_instance_of(Game).to receive(:step_in!).and_wrap_original do |original, *args, **options|
      expect(Game.connection.query_cache_enabled).to be(true) # without the cache this example would prove nothing
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          elsewhere = Game.find(original.receiver.id)
          elsewhere.reissue_seat!(elsewhere.seats.find_by!(power: "turkey"))
        end
      end.join
      original.call(*args, **options)
    end
  end

  it "records no step-in under the words for a power nobody holds, and asks the host to confirm again" do
    game.seats.create!(power: "turkey") # an unheld seat, as an earlier step-in leaves one
    reissue_before_the_write

    expect { host.post confirmation, params: { unheld: "1" } }.not_to change(StepIn, :count)

    expect(Seat.find_by!(game_id: game.id, power: "turkey")).to be_held
    expect(redirect_path(host)).to eq(confirmation)
    expect(cookie_lines(host.response).grep(/step_in_/)).to be_empty
    host.follow_redirect!
    expect(Nokogiri::HTML5(host.response.body).at_css(".banner--info").text).to include("Someone took that seat. Confirm again.")
    expect(Nokogiri::HTML5(host.response.body).at_css(".confirm").text).to include("Turkey will see that the host entered their orders")
  end
end

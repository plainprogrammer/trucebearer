require "rails_helper"

# Creating a game needs a signed-in account. Who may create on an invite-only instance is in invite_only_spec.rb.
RSpec.describe "Creating a game", type: :request do
  let(:account) { make_account }
  let(:phone) { sign_in_session(account).first }

  def game_cookie_lines(response) = cookie_lines(response).grep(/\A(?:host|seat)_/)

  describe "with a signed-in account" do
    it "makes a game hosted by the account, with the host's own seat cookie and no host cookie" do
      expect { phone.post "/games", params: { power: "england" } }
        .to change(Game, :count).by(1).and change(Seat, :count).by(1)

      game = Game.last
      expect(game.host_account).to eq(account)
      expect(redirect_path(phone)).to eq("/games/#{game.public_id}/host")
      expect(cookie_line(phone.response, "host_#{game.public_id}")).to be_nil
      expect(cookie_line(phone.response, "seat_#{game.public_id}")).to be_present

      phone.follow_redirect!
      expect(phone.response).to have_http_status(:ok)
      expect(phone.response.body).not_to include("host-link")
      expect(phone.response.body).not_to include("Your host link")
    end

    it "shows the new-game page with the power tiles" do
      phone.get "/games/new"

      page = Nokogiri::HTML5(phone.response.body)
      expect(phone.response).to have_http_status(:ok)
      expect(page.at_css("h1").text).to eq("Create a game")
      expect(page.css("button.power-tile").map { |tile| tile.text.strip }).to eq(RulesEngine.powers.map(&:name))
      expect(page.css("button.power-tile").map { |tile| tile["value"] }).to eq(RulesEngine.powers.map { |power| power.id.to_s })
    end
  end

  describe "a signed-out browser" do
    it "is sent to sign in from the new-game page, with nothing made" do
      expect { get "/games/new" }.not_to change { [ Game.count, Seat.count ] }

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to("/sign-in")
    end

    it "is sent to sign in by a post with 303, whatever the form holds, and no game or cookie is made" do
      [ { power: "england" }, { power: "narnia" }, {} ].each do |form|
        expect { post "/games", params: form }.not_to change { [ Game.count, Seat.count ] }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to("/sign-in")
        expect(game_cookie_lines(response)).to be_empty
      end
    end
  end

  describe "a game made by an account" do
    it "has no host token, and the old link is a stranger's 404 but the host's redirect" do
      phone.post "/games", params: { power: "england" }
      game = Game.last
      expect(game.host_token_digest).to be_nil
      expect(Game.start!(host: account, power: "france")).not_to respond_to(:host_token)

      link = "/games/#{game.public_id}/host-link"
      stranger = open_session
      stranger.get link, params: { token: "anything" }
      expect(stranger.response).to have_http_status(:not_found)
      other = sign_in_session(make_account(email: "bob@example.org")).first
      other.get link, params: { token: "anything" }
      expect(other.response).to have_http_status(:not_found)

      phone.get link, params: { token: "anything" }
      expect(redirect_path(phone)).to eq("/games/#{game.public_id}")
    end
  end

  describe "a power that is not one of the seven" do
    [ "", nil, "narnia" ].each do |power|
      it "refuses #{power.inspect} and creates nothing" do
        expect { phone.post "/games", params: { power: power }.compact }.not_to change { [ Game.count, Seat.count ] }

        expect(phone.response).to have_http_status(:unprocessable_content)
        expect(phone.response.body).to include("Pick one of the seven powers.")
        expect(game_cookie_lines(phone.response)).to be_empty
      end
    end

    it "refuses a name of 41 characters with 422 and creates nothing" do
      expect { phone.post "/games", params: { power: "england", name: "x" * 41 } }.not_to change { [ Game.count, Seat.count ] }

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(phone.response.body).to include("Keep the name to 40 characters or fewer.")
    end
  end

  describe "the cookies it sets" do
    def create_a_game = phone.post("/games", params: { power: "england" })

    it "marks the seat cookie HttpOnly and SameSite=Lax, and Secure when force_ssl is on" do
      allow(Rails.configuration).to receive(:force_ssl).and_return(true)
      phone.https!
      create_a_game
      line = cookie_line(phone.response, "seat_#{Game.last.public_id}")

      expect(line).to match(/;\s*httponly/i)
      expect(line).to match(/;\s*samesite=lax/i)
      expect(line).to match(/;\s*secure/i)
    end

    it "leaves Secure off when force_ssl is off" do
      allow(Rails.configuration).to receive(:force_ssl).and_return(false)
      create_a_game
      line = cookie_line(phone.response, "seat_#{Game.last.public_id}")

      expect(line).to match(/;\s*httponly/i)
      expect(line).to match(/;\s*samesite=lax/i)
      expect(line).not_to match(/;\s*secure/i)
    end

    it "stores the seat token signed, never in the clear, and sets no host cookie" do
      create_a_game
      game = Game.last
      name = "seat_#{game.public_id}"
      raw = cookie_line(phone.response, name)[/\A#{name}=([^;]*)/, 1]

      # The header holds the value URL-escaped, as a browser would send it back after unescaping.
      jar = ActionDispatch::Cookies::CookieJar.build(ActionDispatch::Request.new(Rails.application.env_config.dup), { name => CGI.unescape(raw) })
      token = jar.signed[name]

      expect(token).to be_present
      expect(raw).not_to include(token)
      expect(Token.match?(token, game.seats.first.token_digest)).to be(true)
      expect(cookie_lines(phone.response).grep(/\Ahost_/)).to be_empty
    end
  end
end

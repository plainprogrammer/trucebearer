require "rails_helper"

# One small link in the header and nothing else (spec 042 D8, D14, AC-8.2, AC-8.5).
RSpec.describe "The header link", type: :request do
  let(:page) { Nokogiri::HTML5(response.body) }
  let(:link) { page.at_css("header a.app-header__link") }

  it "says Sign in, to /sign-in, when nobody is signed in" do
    get "/"

    expect(link.text.strip).to eq("Sign in")
    expect(link["href"]).to eq("/sign-in")
  end

  it "says Account, to /account, when someone is" do
    sign_in_session(make_account).first.then do |browser|
      browser.get "/"
      shown = Nokogiri::HTML5(browser.response.body).at_css("header a.app-header__link")

      expect(shown.text.strip).to eq("Account")
      expect(shown["href"]).to eq("/account")
    end
  end

  it "sends a signed-in browser away from the sign-in page, to the account page" do
    sign_in_session(make_account).first.then do |browser|
      browser.get "/sign-in"

      expect(redirect_path(browser)).to eq("/account")
    end
  end

  it "leaves the sign-in pages themselves out of the browser's cache (AC-6.5)" do
    get "/sign-in"
    expect(response.headers["Cache-Control"]).to include("no-store")
    expect(page.at_css("meta[name='turbo-cache-control'][content='no-cache']")).to be_present

    get "/account"
    expect(response.headers["Cache-Control"]).to include("no-store") # the redirect carries it too
  end

  describe "a signed-in and a signed-out browser that hold the same game cookies (AC-8.2, AC-8.5)" do
    around { |example| with_passphrase { example.run } }

    def body_without_link(response)
      page = Nokogiri::HTML5(response.body)
      page.css("header a.app-header__link").each(&:remove)
      page.css("main a.button[href='/games/new'], main a.button[href='/sign-in']").each(&:remove) # the home page's host button (spec 043 D6)
      page.css("section.callout").each(&:remove) # the seat page's offer differs by design: it names the account (spec 044 D3, D16)
      page.to_html.gsub(/\s+/, " ")
    end

    it "get the same game pages, apart from the header link, the home page's host button and the claim callout" do
      created = create_game(power: "england")
      id = created.game.public_id
      paths = [ "/", "/games/#{id}", "/games/#{id}/host", "/about", "/join", "/games/#{id}/phases/1/orders" ]

      seat_cookie = created.session.cookies["seat_#{id}"] # the host's own seat, as a guest holds it; neither browser is the host account
      signed_out = open_session.tap { |session| session.cookies["seat_#{id}"] = seat_cookie }
      signed_in = open_session.tap { |session| session.cookies["seat_#{id}"] = seat_cookie }
      signed_in.cookies["account_session"] = sign_in_session(make_account).first.cookies["account_session"]

      paths.each do |path|
        signed_out.get path
        signed_in.get path
        expect(signed_in.response.status).to eq(signed_out.response.status), path
        expect(body_without_link(signed_in.response)).to eq(body_without_link(signed_out.response)), path
      end
    end

    it "differ on the seat page only by the claim callout: the signed-in offer names the account, the signed-out offer does not (spec 044 D3)" do
      created = create_game(power: "england")
      id = created.game.public_id
      seat_cookie = created.session.cookies["seat_#{id}"] # the host's own seat, as a guest holds it; neither browser is the host account
      signed_out = open_session.tap { |session| session.cookies["seat_#{id}"] = seat_cookie }
      signed_in = open_session.tap { |session| session.cookies["seat_#{id}"] = seat_cookie }
      signed_in.cookies["account_session"] = sign_in_session(make_account(email: "ann@example.org")).first.cookies["account_session"]

      signed_out.get "/games/#{id}"
      signed_in.get "/games/#{id}"
      out_box = Nokogiri::HTML5(signed_out.response.body).at_css("section.callout")
      in_box = Nokogiri::HTML5(signed_in.response.body).at_css("section.callout")

      expect(out_box.text).not_to include("ann@example.org")
      expect(out_box.at_css("button").text.strip).to eq("Sign in to claim this seat")
      expect(in_box.text).to include("ann@example.org")
      expect(in_box.at_css("button").text.strip).to eq("Claim this seat")
    end

    it "mentions no account on a stranger response" do
      get "/games/zzzzzzzzzzzz"

      expect(response.body.downcase).not_to include("account")
    end
  end
end

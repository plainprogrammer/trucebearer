require "rails_helper"

# Spec 044 D3, D7, D11, D14: the one callout on the seat page, in five states, and the sentence on the reissue confirmation.
RSpec.describe "The claim callout", type: :request do
  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") } # the host holds Germany
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }

  def page(session) = Nokogiri::HTML5(session.response.body)
  def callout(session) = page(session).at_css("section.callout")

  def france_phone(account = nil)
    phone = account ? sign_in_session(account).first : open_session
    phone.get "/games/#{id}/seat-link", params: { token: france_and_token.last }
    phone
  end

  def seat_page(phone)
    phone.get "/games/#{id}"
    phone
  end

  describe "the offer, signed in (AC-1.1)" do
    it "names the account's email and has one Claim button, after the board check and before the host section" do
      phone = seat_page(france_phone(ann))
      box = callout(phone)

      expect(box.at_css("h2").text).to eq("Keep this seat")
      expect(box.text.squish).to include("Claim it with your account, ann@example.org, to open it on any phone you sign in on. This phone keeps working too.")
      expect(box.css("button, a.button").map { |c| c.text.strip }).to eq([ "Claim this seat" ])
      expect(box.at_css("form")["action"]).to eq("/games/#{id}/seat/claim")
      expect(box["aria-labelledby"]).to eq(box.at_css("h2")["id"])
      expect(box.ancestors(".app-actions")).to be_empty
      expect(box.ancestors("main")).not_to be_empty
      html = phone.response.body
      expect(html.index("Check the board")).to be < html.index('class="callout')
    end

    it "sits before the host section on the host's own seat page" do
      host = created.session
      host.cookies["account_session"] = sign_in_session(bob).first.cookies["account_session"]
      host.get "/games/#{id}"
      html = host.response.body

      expect(html.index('class="callout')).to be < html.index("host-section")
    end
  end

  describe "the offer, signed out (AC-6.1)" do
    it "has a Sign in to claim button that posts to the claim route, no Claim button and no email" do
      box = callout(seat_page(france_phone))

      expect(box.at_css("h2").text).to eq("Keep this seat")
      expect(box.css("button").map { |c| c.text.strip }).to eq([ "Sign in to claim this seat" ])
      expect(box.at_css("form")["action"]).to eq("/games/#{id}/seat/claim")
      expect(box.text).not_to include("@")
      expect(box.text.squish).to include("Claim it with your account to open it on any phone you sign in on. This phone keeps working too.")
    end
  end

  describe "a claimed seat (AC-1.2, AC-1.3, AC-6.3, D11)" do
    before { france.claim_by(ann) }

    it "tells the account that holds it so, with no button" do
      box = callout(seat_page(france_phone(ann)))

      expect(box.at_css("h2").text).to eq("Your account holds this seat")
      expect(box.text.squish).to include("Sign in on another phone to open it there.")
      expect(box.css("button, a")).to be_empty
    end

    it "shows the same state on a browser with no cookie, opened by the account alone (AC-1.3)" do
      phone = sign_in_session(ann).first
      phone.get "/games/#{id}"

      expect(callout(phone).at_css("h2").text).to eq("Your account holds this seat")
      expect(callout(phone).css("button, a")).to be_empty
    end

    it "tells a signed-out cookie holder and another account only that an account holds it, never a name or an email" do
      [ seat_page(france_phone), seat_page(france_phone(bob)) ].each do |phone|
        box = callout(phone)

        expect(box.at_css("h2").text).to eq("An account holds this seat")
        expect(box.text.squish).to include("Sign in with it to open this seat on another phone.")
        expect(box.css("button, a")).to be_empty
        expect(phone.response.body).not_to include("ann@example.org")
      end
    end
  end

  describe "an account that already holds another seat here (AC-5.1)" do
    it "says so, names the power and links to the account page, with no Claim button" do
      game.take_seat!("italy").first.claim_by(ann)
      box = callout(seat_page(france_phone(ann)))

      expect(box.text.squish).to include("Your account already holds Italy in this game. Release that seat on your account page to claim this one.")
      expect(box.css("button")).to be_empty
      expect(box.css("a").map { |a| [ a.text.strip, a["href"] ] }).to eq([ [ "Your account", "/account" ] ])
    end

    it "shows the claimed-by-another state before this one when both are true" do
      game.take_seat!("italy").first.claim_by(bob)
      france.claim_by(ann)
      box = callout(seat_page(france_phone(bob)))

      expect(box.at_css("h2").text).to eq("An account holds this seat")
    end
  end

  describe "where it is not drawn" do
    it "is not on the host page, a stepped-in page or the order screen" do
      created.session.get "/games/#{id}/host"
      expect(created.session.response.body).not_to include('class="callout')

      host = created.session
      host.post "/games/#{id}/host/seats/france/phases/1/step-in"
      host.get "/games/#{id}/host/seats/france/phases/1/orders"
      expect(host.response).to have_http_status(:ok) # the step-in is active, so this is the seat's order screen, not a stranger page
      expect(host.response.body).not_to include('class="callout')

      phone = france_phone(ann)
      phone.get "/games/#{id}/phases/1/orders"
      expect(phone.response.body).not_to include('class="callout')
    end

    it "is drawn in an over game's page" do
      allow_any_instance_of(Game).to receive(:open_phase).and_return(nil)
      allow_any_instance_of(Game).to receive(:over?).and_return(true)
      game.update_columns(joining_closed_at: Time.current)
      phone = france_phone(ann)
      phone.get "/games/#{id}"

      expect(phone.response).to have_http_status(:ok)
      expect(callout(phone).at_css("h2").text).to eq("Keep this seat")
    end
  end

  describe "no account detail leaks (D11)" do
    it "puts no email, name or id in any page of a claimed seat that is not the claimer's" do
      ann.update!(name: "Annabelle")
      france.claim_by(ann)
      host = created.session
      outsider = france_phone

      [ [ host, "/games/#{id}/host" ], [ host, "/games/#{id}/host/seats/france/reissue" ], [ outsider, "/games/#{id}" ] ].each do |phone, path|
        phone.get path
        expect(phone.response).to have_http_status(:ok), path
        expect(phone.response.body).not_to include("ann@example.org"), path
        expect(phone.response.body).not_to include("Annabelle"), path
      end
    end
  end

  describe "the reissue confirmation (AC-4.3)" do
    it "says an account has claimed the seat, without naming it, and is not stored" do
      france.claim_by(ann)
      host = created.session
      host.get "/games/#{id}/host/seats/france/reissue"

      expect(host.response.body).to include("An account has claimed this seat. Reissuing it removes the claim, so that account no longer opens the seat.")
      expect(host.response.body).not_to include("ann@example.org")
      expect(host.response.headers["Cache-Control"]).to include("no-store")
    end

    it "leaves the sentence out for an unclaimed seat" do
      host = created.session
      host.get "/games/#{id}/host/seats/france/reissue"

      expect(host.response.body).not_to include("An account has claimed")
    end
  end
end

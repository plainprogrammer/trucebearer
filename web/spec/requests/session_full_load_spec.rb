require "rails_helper"
require_relative "../support/results_fixtures"

# A socket keeps the account it was identified with at its handshake, and Turbo Drive keeps one socket across visits. So whatever starts or ends
# an account session reaches its next page by a full page load, which makes a new socket with the new cookie; and the host page's Dismiss button
# leaves its document so that its own broadcast does not refresh the page it redirects to (docs/behavior/live-updates.md, "The host-flag stream").
RSpec.describe "Full page loads where the cable's identity or a flash must be new", type: :request do
  include ResultsFixtures

  def form_with_action(body, action_end) = Nokogiri::HTML5(body).css("form").find { |form| form["action"].to_s.end_with?(action_end) }

  def opted_out?(form) = form["data-turbo"] == "false"

  it "gives the typed-code form and the emailed-link form data-turbo=false" do
    with_mail_on do
      post "/sign-in/email", params: { email: "ann@example.org" }
      get "/sign-in/check"
      expect(opted_out?(form_with_action(response.body, "/sign-in/code"))).to be(true)

      token = Rack::Utils.parse_query(URI(ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/sign-in/link\?\S+}]).query)["token"]
      get "/sign-in/link", params: { token: token }
      expect(opted_out?(form_with_action(response.body, "/sign-in/link"))).to be(true)
    end
  end

  it "gives the sign-out button data-turbo=false, and leaves 'Sign out of other devices' alone" do
    account = make_account(email: "ann@example.org")
    session, = sign_in_session(account)
    session.get "/account"

    expect(opted_out?(form_with_action(session.response.body, "/session"))).to be(true)
    expect(opted_out?(form_with_action(session.response.body, "/session/others"))).to be(false)
  end

  it "gives the host page's Dismiss button data-turbo=false" do
    created = with_passphrase { create_game(power: "england") }
    france = created.game.take_seat!("france").first
    flag = created.game.flag_board!(france, 1, nil)
    created.session.get "/games/#{created.game.public_id}/host"

    form = form_with_action(created.session.response.body, "/board-flags/#{flag.id}/dismiss")
    expect(form).to be_present
    expect(opted_out?(form)).to be(true)
  end

  it "makes the passkey sign-in navigate with location, and leaves registering on Turbo" do
    source = Rails.root.join("app/javascript/controllers/passkey_controller.js").read
    navigation = source[/const result = await this\.post\(this\.urlValue.*?\n\s*\} catch/m]

    expect(navigation).to match(/this\.kindValue === "register"\s*\?\s*Turbo\.visit\(result\.redirect, \{ action: "replace" \}\)\s*:\s*location\.replace\(result\.redirect\)|if \(this\.kindValue === "register"\) \{?\s*Turbo\.visit\(result\.redirect, \{ action: "replace" \}\)/m)
    expect(navigation).to include("location.replace(result.redirect)")
  end
end

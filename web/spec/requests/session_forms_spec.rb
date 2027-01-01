require "rails_helper"
require_relative "../support/results_fixtures"

# A socket keeps the account it was identified with at its handshake, and Turbo Drive keeps one socket across visits. The forms that start
# or end an account session are Turbo forms marked data-session-change, and the page's script ends the document's socket when one of them is
# redirected; the passkey sign-in ends in a full page load instead. The host page's Dismiss button leaves its document so that its own broadcast
# does not refresh the page it redirects to (docs/behavior/live-updates.md, "The host-flag stream").
RSpec.describe "Session forms, and where a full page load remains", type: :request do
  include ResultsFixtures

  def form_with_action(body, action_end) = Nokogiri::HTML5(body).css("form").find { |form| form["action"].to_s.end_with?(action_end) }

  def opted_out?(form) = form["data-turbo"] == "false"

  def session_change?(form) = form["data-session-change"] == "true"

  def mailed_token = Rack::Utils.parse_query(URI(ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/sign-in/link\?\S+}]).query)["token"]

  it "sends the typed-code form and the emailed-link form through Turbo, marked as session changes" do
    with_mail_on do
      post "/sign-in/email", params: { email: "ann@example.org" }
      get "/sign-in/check"
      code_form = form_with_action(response.body, "/sign-in/code")
      expect(opted_out?(code_form)).to be(false)
      expect(session_change?(code_form)).to be(true)

      get "/sign-in/link", params: { token: mailed_token }
      link_form = form_with_action(response.body, "/sign-in/link")
      expect(opted_out?(link_form)).to be(false)
      expect(session_change?(link_form)).to be(true)
    end
  end

  it "sends the sign-out button through Turbo, marked as a session change, and leaves 'Sign out of other devices' unmarked" do
    account = make_account(email: "ann@example.org")
    session, = sign_in_session(account)
    session.get "/account"

    sign_out = form_with_action(session.response.body, "/session")
    others = form_with_action(session.response.body, "/session/others")
    expect(opted_out?(sign_out)).to be(false)
    expect(session_change?(sign_out)).to be(true)
    expect(opted_out?(others)).to be(false)
    expect(session_change?(others)).to be(false)
  end

  it "marks the form that deletes the account, and neither of the forms that only send a code" do
    session, = sign_in_session(make_account(email: "ann@example.org"))
    session.get "/account/delete"
    expect(session_change?(form_with_action(session.response.body, "/account/delete/code"))).to be(false)

    session.post "/account/delete/code"
    session.follow_redirect!
    expect(session_change?(form_with_action(session.response.body, "/account/delete"))).to be(true)
    expect(session_change?(form_with_action(session.response.body, "/account/delete/code"))).to be(false)
  end

  it "draws the three forms the same for a native shell and a browser" do
    with_mail_on do
      post "/sign-in/email", params: { email: "ann@example.org" }
      token = mailed_token
      drawn = [ NativeAgents::IOS, NativeAgents::ANDROID, NativeAgents::CHROME ].map do |agent|
        get "/sign-in/check", headers: { "User-Agent" => agent }
        code = form_with_action(response.body, "/sign-in/code").to_html
        get "/sign-in/link", params: { token: token }, headers: { "User-Agent" => agent }
        [ code, form_with_action(response.body, "/sign-in/link").to_html ]
      end
      expect(drawn.uniq.size).to eq(1)
    end

    session, = sign_in_session(make_account(email: "host@example.org"))
    drawn = [ NativeAgents::IOS, NativeAgents::ANDROID, NativeAgents::CHROME ].map do |agent|
      session.get "/account", headers: { "User-Agent" => agent }
      form_with_action(session.response.body, "/session").to_html
    end
    expect(drawn.uniq.size).to eq(1)
  end

  it "gives the host page's Dismiss button data-turbo=false" do
    created = create_game(power: "england")
    france = created.game.take_seat!("france").first
    flag = created.game.flag_board!(france, 1, nil)
    created.session.get "/games/#{created.game.public_id}/host"

    form = form_with_action(created.session.response.body, "/board-flags/#{flag.id}/dismiss")
    expect(form).to be_present
    expect(opted_out?(form)).to be(true)
    expect(session_change?(form)).to be(false)
  end

  it "makes the passkey sign-in navigate with location, and leaves registering on Turbo" do
    source = Rails.root.join("app/javascript/controllers/passkey_controller.js").read
    navigation = source[/const result = await this\.post\(this\.urlValue.*?\n\s*\} catch/m]

    expect(navigation).to match(/this\.kindValue === "register"\s*\?\s*Turbo\.visit\(result\.redirect, \{ action: "replace" \}\)\s*:\s*location\.replace\(result\.redirect\)|if \(this\.kindValue === "register"\) \{?\s*Turbo\.visit\(result\.redirect, \{ action: "replace" \}\)/m)
    expect(navigation).to include("location.replace(result.redirect)")
  end
end

require "rails_helper"

# The association file Apple's servers fetch (docs/behavior/native-shells.md, "The association file").
RSpec.describe "The iOS association file", type: :request do
  let(:app_id) { "ABCDE12345.app.trucebearer.ios" }
  let(:address) { "/.well-known/apple-app-site-association" }

  # With detailed exceptions the test app draws a debug page; without them it draws the public 404, which is what a person gets.
  around do |example|
    original = Rails.application.env_config["action_dispatch.show_detailed_exceptions"]
    Rails.application.env_config["action_dispatch.show_detailed_exceptions"] = false
    example.run
  ensure
    Rails.application.env_config["action_dispatch.show_detailed_exceptions"] = original
  end

  def named(value = app_id, &block) = with_env({ "TRUCEBEARER_IOS_APP_ID" => value }, &block)
  def unknown_body = (get("/.well-known/nothing-here") && response.body)

  context "with the setting set" do
    it "answers 200 JSON that names the app for passkeys and for every page" do
      named { get address }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/json")
      expect(response.parsed_body).to eq(
        "applinks" => { "details" => [ { "appIDs" => [ app_id ], "components" => [ { "/" => "*" } ] } ] },
        "webcredentials" => { "apps" => [ app_id ] }
      )
      expect(response).not_to be_redirect
    end

    it "is the same for every client, and sets and deletes no cookie" do
      named do
        get address
        plain = response.body
        expect(response.headers["Set-Cookie"]).to be_nil

        member, = sign_in_session(make_account)
        hosted = create_game.session
        forged = open_session.tap { |session| session.cookies["account_session"] = "forged" }
        clients = [ [ member, {} ], [ hosted, {} ], [ forged, {} ], [ open_session, { "User-Agent" => nil } ],
                    [ open_session, { "User-Agent" => NativeAgents::OLD_CHROME } ], [ open_session, { "User-Agent" => NativeAgents::IOS } ] ]
        clients.each do |session, headers|
          session.get address, headers: headers
          expect(session.response).to have_http_status(:ok), headers.inspect
          expect(session.response.body).to eq(plain), headers.inspect
          expect(session.response.headers["Set-Cookie"]).to be_nil, headers.inspect
        end
      end
    end

    it "does no query for a signed-in client's request, reading no session" do
      named do
        member, = sign_in_session(make_account)
        queries = []
        callback = ->(*, payload) { queries << payload[:sql] unless %w[SCHEMA TRANSACTION].include?(payload[:name]) }
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { member.get address }

        expect(member.response).to have_http_status(:ok)
        expect(queries).to eq([])
      end
    end

    it "derives nothing in the body from the request's host" do
      named do
        get address
        own = response.body
        get address, headers: { "Host" => "evil.example" }

        expect(response).to have_http_status(:ok)
        expect(response.body).to eq(own)
        expect(response.body).not_to include("evil.example")
      end
    end

    it "caches for five minutes, with a weak tag, and answers a matching tag with 304" do
      named do
        get address
        expect(response.headers["Cache-Control"]).to eq("max-age=300, public")
        tag = response.headers["ETag"]
        expect(tag).to start_with("W/")

        get address, headers: { "If-None-Match" => tag }
        expect(response).to have_http_status(:not_modified)
        expect(response.body).to be_empty
      end
    end

    it "answers HEAD like GET without a body, and every other method with 404" do
      named do
        get address
        headers = response.headers.slice("Content-Type", "Cache-Control", "ETag")

        head address
        expect(response).to have_http_status(:ok)
        expect(response.body).to be_empty
        expect(response.headers.slice("Content-Type", "Cache-Control", "ETag")).to eq(headers)

        %i[post put patch delete].each do |verb|
          public_send(verb, address)
          expect(response).to have_http_status(:not_found), verb.to_s
        end
      end
    end

    it "answers only the one address: no suffix, no trailing slash, no other well-known address" do
      named do
        [ "#{address}.json", "#{address}/", "/apple-app-site-association", "/.well-known/assetlinks.json", "/.well-known/security.txt" ].each do |other|
          get other
          expect(response).to have_http_status(:not_found), other
        end
      end
    end
  end

  context "with the setting unset" do
    it "answers 404 with the body an unknown address gets, and no cookie" do
      [ nil, "", "   " ].each do |value|
        with_env(value.nil? ? {} : { "TRUCEBEARER_IOS_APP_ID" => value }) do
          get address
          missing = response
          expect(missing).to have_http_status(:not_found), value.inspect
          expect(missing.headers["Set-Cookie"]).to be_nil
          expect(missing.body).to eq(unknown_body), value.inspect
        end
      end
    end
  end
end

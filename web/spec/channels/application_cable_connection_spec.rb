require "rails_helper"

# The cable connection says which account the browser is signed in as, and nothing more: it never refuses a connection, so a guest's
# or a signed-out browser's status and results streams work as before (docs/behavior/live-updates.md, "The host-flag stream"). It reads the account cookie
# the way a request does, and writes nothing.
RSpec.describe ApplicationCable::Connection do
  include ActionCable::Connection::TestCase::Behavior

  tests ApplicationCable::Connection

  let(:account) { make_account(email: "host@example.org") }
  let(:row_and_token) { Session.start(account) }

  # The harness's own cookie jar does no signing, so the spec hands it a real one: the connection verifies the value as a request does.
  def cookies = (@cookies ||= ActionDispatch::Request.new(Rails.application.env_config.dup).cookie_jar)

  def connect_with(raw_value)
    cookies[Authentication::COOKIE] = raw_value
    connect
  end

  it "identifies the account behind a live session's signed cookie" do
    connect_with(signed_cookie_value(Authentication::COOKIE, row_and_token.last))

    expect(connection.account_id).to eq(account.id)
  end

  it "identifies nobody, and still connects, when there is no cookie" do
    connect

    expect(connection.account_id).to be_nil
  end

  it "identifies nobody for a value that is not signed, was signed with another key, or was tampered with" do
    token = row_and_token.last
    forged = ActiveSupport::MessageVerifier.new("another key", serializer: JSON).generate(token)
    signed = signed_cookie_value(Authentication::COOKIE, token)

    [ token, forged, signed.sub(/.\z/) { |char| char == "A" ? "B" : "A" }, "" ].each do |value|
      connect_with(value)
      expect(connection.account_id).to be_nil, value.inspect
    end
  end

  it "identifies nobody for a token that matches no session, and for a session that has expired" do
    connect_with(signed_cookie_value(Authentication::COOKIE, Token.generate))
    expect(connection.account_id).to be_nil

    row, token = row_and_token
    row.update_columns(last_seen_at: (Session::LIFETIME + 1.day).ago)
    connect_with(signed_cookie_value(Authentication::COOKIE, token))
    expect(connection.account_id).to be_nil
  end

  it "writes nothing: the session's last-seen time is left as it was" do
    row, token = row_and_token
    stale = (Session::TOUCH_EVERY + 1.hour).ago
    row.update_columns(last_seen_at: stale)

    connect_with(signed_cookie_value(Authentication::COOKIE, token))

    expect(connection.account_id).to eq(account.id)
    expect(row.reload.last_seen_at).to be_within(1.second).of(stale)
  end
end

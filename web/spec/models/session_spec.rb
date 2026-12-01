require "rails_helper"

# A session is a row holding the digest of a random token (spec 042 D7, AC-5.x).
RSpec.describe Session do
  include ActiveSupport::Testing::TimeHelpers

  let(:account) { Account.create!(email: "ann@example.org") }

  it "keeps only a digest of the token" do
    row, token = Session.start(account)

    expect(row.token_digest).to eq(Token.digest(token))
    expect(row.attributes.values.map(&:to_s)).not_to include(token)
  end

  it "makes a different token every time" do
    expect(Session.start(account).last).not_to eq(Session.start(account).last)
  end

  it "finds a live session by its token, and nothing for a wrong, blank or missing token" do
    row, token = Session.start(account)

    expect(Session.find_live(token)).to eq(row)
    expect([ Session.find_live("nope"), Session.find_live(""), Session.find_live(nil) ]).to all(be_nil)
  end

  it "lives 30 days from the last use (AC-5.1)" do
    row, token = Session.start(account)

    travel 29.days
    expect(Session.find_live(token)).to eq(row)
    travel 2.days
    expect(Session.find_live(token)).to be_nil
  end

  it "writes its last-seen time at most once an hour (AC-5.2)" do
    row, = Session.start(account)

    travel 30.minutes
    expect { row.touch_if_stale! }.not_to(change { row.reload.last_seen_at })
    travel 40.minutes
    expect { row.touch_if_stale! }.to(change { row.reload.last_seen_at })
  end

  it "deletes the account's expired rows when a new one is started (AC-5.1)" do
    old, = Session.start(account)
    travel 31.days
    Session.start(account)

    expect(Session.exists?(old.id)).to be(false)
    expect(account.sessions.count).to eq(1)
  end

  it "goes with its account" do
    Session.start(account)

    expect { account.destroy }.to change(Session, :count).by(-1)
  end
end

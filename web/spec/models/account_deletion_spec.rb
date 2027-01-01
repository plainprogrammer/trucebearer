require "rails_helper"

# Deleting an account (docs/behavior/access.md, "Deleting an account"): the person goes and no game does.
RSpec.describe AccountDeletion do
  ADDRESS = "ann@example.org".freeze

  let(:ann) { make_account(email: ADDRESS, name: "Ann") }

  def other_admin = make_account(email: "root@example.org", admin: true)

  def invitation(**attributes)
    Invitation.create!({ token_digest: Token.digest(Token.generate), expires_at: 1.day.from_now }.merge(attributes))
  end

  # Every column of every table that holds the text, in any capitalisation.
  def columns_holding(text)
    db = ActiveRecord::Base.connection
    db.tables.flat_map do |table|
      db.columns(table).filter_map do |column|
        found = db.select_value("SELECT 1 FROM #{db.quote_table_name(table)} WHERE lower(CAST(#{db.quote_column_name(column.name)} AS TEXT)) " \
                                "LIKE #{db.quote("%#{text.downcase}%")} LIMIT 1")
        "#{table}.#{column.name}" if found
      end
    end
  end

  # Ann with everything an account can have: a name, passkeys, sessions, a challenge, sign-in links, a claimed seat, an
  # invitation she accepted and invitations sent to her address.
  def everything_of_ann
    inviter = other_admin
    2.times { |i| Passkey.create!(account: ann, external_id: "passkey-#{i}", public_key: "key", label: "Phone #{i}") }
    2.times { Session.start(ann) }
    PasskeyChallenge.issue!(purpose: "register", challenge: "c", account_id: ann.id)
    SignInLink.issue!(ADDRESS)
    SignInLink.issue!(ADDRESS, with_code: false)
    Game.start!(host: inviter, power: "england").game.take_seat!("france").first.claim_by(ann)
    invitation(sent_by: inviter, email: ADDRESS, redeemed_at: Time.current, redeemed_by_id: ann.id)
    invitation(sent_by: inviter, email: ADDRESS)
    invitation(sent_by: inviter, email: ADDRESS, redeemed_at: Time.current, redeemed_by_id: make_account(email: "cal@example.org").id)
  end

  def log_of
    io = StringIO.new
    captured = ActiveSupport::Logger.new(io).tap { |logger| logger.level = :debug }
    Rails.logger.broadcast_to(captured)
    yield
    io.string
  ensure
    Rails.logger.stop_broadcasting_to(captured)
  end

  it "deletes an account that hosts nothing" do
    described_class.run!(ann)

    expect(Account.where(id: ann.id)).to be_empty
  end

  it "refuses a running game with no choice, and changes nothing" do
    game = Game.start!(host: ann, power: "england").game

    expect { described_class.run!(ann) }.to raise_error(AccountDeletion::Refused) { |error| expect(error.reason).to eq(:choices) }
    expect(Account.where(id: ann.id)).to exist
    expect(game.reload.host_account_id).to eq(ann.id)
  end

  it "leaves the address in no column of any table" do
    everything_of_ann
    expect(columns_holding(ADDRESS)).to include("accounts.email", "invitations.email", "sign_in_links.email") # control: the scan finds it

    described_class.run!(ann)

    expect(columns_holding(ADDRESS)).to eq([])
    expect(Passkey.count).to eq(0)
    expect(Session.where(account_id: ann.id)).to be_empty
    expect(PasskeyChallenge.count).to eq(0)
    expect(SignInLink.count).to eq(0)
    expect(Seat.where(account_id: ann.id)).to be_empty
  end

  it "logs no address at debug" do
    everything_of_ann

    log = log_of { described_class.run!(ann) }

    expect(log).to include('DELETE FROM "accounts"', 'DELETE FROM "sign_in_links"') # control: the deletion's SQL was captured
    expect(log.downcase).not_to include(ADDRESS)
  end

  it "withdraws the unused invitations an admin sent, and keeps a used one with no sender" do
    ann.make_admin!
    other_admin
    invitee = make_account(email: "new@example.org")
    used = invitation(sent_by: ann, redeemed_at: Time.current, redeemed_by_id: invitee.id)
    pending = invitation(sent_by: ann)
    expired = invitation(sent_by: ann, expires_at: 1.minute.ago)
    withdrawn = invitation(sent_by: ann, revoked_at: Time.current)

    described_class.run!(ann)

    expect(Invitation.where(id: [ pending.id, expired.id, withdrawn.id ])).to be_empty
    expect(used.reload).to have_attributes(sent_by_id: nil, redeemed_by_id: invitee.id)
  end

  it "empties the address of an invitation another account used, and removes the ones this account used or never used" do
    inviter = other_admin
    taken_by_another = invitation(sent_by: inviter, email: ADDRESS, redeemed_at: Time.current, redeemed_by_id: make_account(email: "cal@example.org").id)
    mine = invitation(sent_by: inviter, redeemed_at: Time.current, redeemed_by_id: ann.id)
    unused = invitation(sent_by: inviter, email: ADDRESS)
    unrelated = invitation(sent_by: inviter, email: "other@example.org")

    described_class.run!(ann)

    expect(taken_by_another.reload.email).to be_nil
    expect(Invitation.where(id: [ mine.id, unused.id ])).to be_empty
    expect(unrelated.reload.email).to eq("other@example.org")
  end

  it "refuses the only admin and changes nothing" do
    ann.make_admin!
    Session.start(ann)
    sent = invitation(sent_by: ann)

    expect { described_class.run!(ann) }.to raise_error(AccountDeletion::Refused) { |error| expect(error.reason).to eq(:only_admin) }

    expect(Account.where(id: ann.id)).to exist
    expect(Session.where(account_id: ann.id).count).to eq(1)
    expect(sent.reload.sent_by_id).to eq(ann.id)
  end

  it "says an account that is already deleted is gone" do
    described_class.run!(ann)

    expect { described_class.run!(ann) }.to raise_error(Account::Gone)
  end
end

require "rails_helper"
require "fugit" # what the queue reads a schedule with

RSpec.describe Invitation do
  include ActiveSupport::Testing::TimeHelpers

  let(:admin) { make_account(email: "admin@example.org", admin: true) }
  let(:person) { make_account(email: "person@example.org") }

  def make(**options) = Invitation.make!(sent_by: admin, **options)

  def finish(row, column, at)
    row.update_columns(column => at, **(column == :redeemed_at ? { redeemed_by_id: admin.id } : {}))
  end

  it "looks a token up by its digest, and finds nothing for anything else" do
    row, token = make

    expect(Invitation.find_by_token(token)).to eq(row)
    [ nil, "", " ", "unknown", token[0..-2], "#{token}x", [ token ], { "token" => token } ].each do |value|
      expect(Invitation.find_by_token(value)).to be_nil, value.inspect
    end
  end

  it "accepts its own invitation only" do
    first, first_token = make
    second, second_token = make

    expect(Invitation.find_by_token(first_token).accept!(person)).to eq(:accepted)

    expect(second.reload.state).to eq(:pending)
    expect(Invitation.find_by_token(first_token)).to eq(first)
    expect(Invitation.find_by_token(second_token)).to eq(second)
  end

  it "lasts 14 days, and states in order: used, withdrawn, expired, pending" do
    freeze_time do
      row, = make
      expect(row.expires_at).to eq(14.days.from_now)
      expect(row.state).to eq(:pending)

      travel 14.days
      expect(row.state).to eq(:expired)
      expect(Invitation.pending).to be_empty

      row.revoked_at = Time.current
      expect(row.state).to eq(:withdrawn)
      row.redeemed_at = Time.current
      expect(row.state).to eq(:used)
    end
  end

  describe "accepting" do
    it "marks the account and records who and when" do
      freeze_time do
        row, = make

        expect(row.accept!(person)).to eq(:accepted)

        expect(person.reload.host_invited_at).to eq(Time.current)
        expect(row.reload).to have_attributes(redeemed_by: person, redeemed_at: Time.current, state: :used)
      end
    end

    it "lets two accepts of one invitation mark one account" do
      row, token = make
      first, second = Array.new(2) { Invitation.find_by_token(token) }
      other = make_account(email: "other@example.org")

      expect([ first.accept!(person), second.accept!(other) ]).to eq([ :accepted, :used ])

      expect(other.reload.host_invited_at).to be_nil
      expect(row.reload.redeemed_by).to eq(person)
    end

    it "takes the row by a write that holds only while it is pending, whatever was read before" do
      row, = make
      stale = Invitation.find(row.id)
      row.accept!(person)
      other = make_account(email: "other@example.org")
      allow(stale).to receive(:reload).and_return(stale) # as if it had been read before the other accept committed

      expect(stale.accept!(other)).not_to eq(:accepted)

      expect(other.reload.host_invited_at).to be_nil
      expect(row.reload.redeemed_by).to eq(person)
    end

    it "says unknown for a record deleted since it was read" do
      row, = make
      Invitation.where(id: row.id).delete_all

      expect(row.accept!(person)).to eq(:unknown)
      expect(person.reload.host_invited_at).to be_nil
    end

    it "reads the right afresh, so one read earlier in the request is not reused" do
      row, = make
      expect(person.host_right?).to be(false)
      Account.where(id: person.id).update_all(host_invited_at: Time.current)

      expect(row.accept!(person)).to eq(:already_able)
      expect(row.reload.state).to eq(:pending)
    end

    it "does not spend on an account that already has the right" do
      host = make_account(email: "host@example.org")
      Game.start!(power: "england", host: host)
      able = [ admin, make_account(email: "invited@example.org", host_invited_at: Time.current), host ]

      able.each do |account|
        row, = make
        expect(row.accept!(account)).to eq(:already_able), account.email
        expect(row.reload.state).to eq(:pending)
      end
    end

    it "spends one of two invitations accepted by one account" do
      first, = make
      second, = make
      copy = Account.find(person.id)

      expect([ first.accept!(person), second.accept!(copy) ]).to eq([ :accepted, :already_able ])
      expect(second.reload.state).to eq(:pending)
    end

    it "refuses an expired or withdrawn one and marks nobody" do
      expired, = make
      expired.update_columns(expires_at: 1.second.ago)
      withdrawn, = make
      withdrawn.withdraw!

      expect(expired.accept!(person)).to eq(:expired)
      expect(withdrawn.reload.accept!(person)).to eq(:withdrawn)
      expect(person.reload.host_invited_at).to be_nil
    end
  end

  # The admin mark is read again in the transaction that writes the row: admins:remove may have run since the request checked it,
  # and it withdraws only what is there when it runs.
  it "makes nothing for a sender who is no longer an admin" do
    sender = admin
    Account.where(id: sender.id).update_all(admin: false)

    expect(Invitation.make!(sent_by: sender)).to be_nil
    expect(Invitation.count).to eq(0)
  end

  it "withdraws only a pending one" do
    row, = make

    expect(row.withdraw!).to be(true)
    expect(row.reload.state).to eq(:withdrawn)
    expect { expect(row.withdraw!).to be(false) }.not_to(change { row.reload.revoked_at })

    used, = make
    used.accept!(person)
    expect(used.withdraw!).to be(false)
    expect(used.reload.revoked_at).to be_nil
  end

  it "deletes only a finished one, and takes no right away with it" do
    pending_one, = make
    expect(pending_one.delete_finished!).to be(false)
    expect(Invitation.exists?(pending_one.id)).to be(true)

    used, = make
    used.accept!(person)
    expect(used.delete_finished!).to be(true)
    expect(Invitation.exists?(used.id)).to be(false)
    expect(person.reload.host_right?).to be(true)
  end

  it "deletes records finished more than 30 days ago, whichever way they finished" do
    old, young = %i[old young].map do |age|
      at = age == :old ? 31.days.ago : 29.days.ago
      used, withdrawn, expired = Array.new(3) { make.first }
      finish(used, :redeemed_at, at)
      finish(withdrawn, :revoked_at, at)
      finish(expired, :expires_at, at)
      [ used, withdrawn, expired ]
    end
    pending_one, = make

    Invitation.delete_finished

    expect(Invitation.where(id: old.map(&:id))).to be_empty
    expect(Invitation.where(id: young.map(&:id)).count).to eq(3)
    expect(Invitation.exists?(pending_one.id)).to be(true)
  end

  it "sweeps the old records when one is made" do
    old, = make
    finish(old, :revoked_at, 31.days.ago)

    make

    expect(Invitation.exists?(old.id)).to be(false)
  end

  it "keeps an address by the account's own rule" do
    row, = make(email: "  Bob@Example.ORG ")
    expect(row.reload.email).to eq("bob@example.org")

    [ "bob", "bob@", "a b@example.org", "#{'a' * 250}@example.org" ].each do |email|
      expect { make(email: email) }.to raise_error(ActiveRecord::RecordInvalid), email
    end
  end

  it "is swept daily in production by a task the queue accepts" do
    tasks = YAML.load_file(Rails.root.join("config/recurring.yml")).fetch("production")
    tasks.each do |key, task|
      expect(Fugit.parse(task.fetch("schedule"), multi: :fail)).to be_instance_of(Fugit::Cron), key
    end
    sweep = tasks.fetch("delete_finished_invitations")
    expect(Fugit.parse(sweep["schedule"]).to_cron_s).to eq("0 4 * * *")

    old, = make
    finish(old, :revoked_at, 31.days.ago)
    eval(sweep.fetch("command")) # the queue runs the text as Ruby
    expect(Invitation.exists?(old.id)).to be(false)
  end
end

require "rails_helper"
require Rails.root.join("db/migrate/20261227200000_add_admins_and_invitations")

RSpec.describe "An account's host right" do
  def game_for(account) = Game.start!(power: "england", host: account).game

  def with_invite_only(value = "true")
    saved = ENV[InviteOnly::VARIABLE]
    ENV[InviteOnly::VARIABLE] = value
    yield
  ensure
    ENV[InviteOnly::VARIABLE] = saved
  end

  it "comes from any one of four grounds" do
    expect(make_account(email: "none@example.org").host_right?).to be(false)
    expect(make_account(email: "admin@example.org", admin: true).host_right?).to be(true)
    expect(make_account(email: "invited@example.org", host_invited_at: Time.current).host_right?).to be(true)
    expect(make_account(email: "had@example.org", hosted_a_game: true).host_right?).to be(true)

    host = make_account(email: "host@example.org")
    game_for(host)
    expect(host.reload.host_right?).to be(true)
  end

  it "lets anyone create with invite-only off, and only an account with the right when it is on" do
    account = make_account

    expect(account.may_create_games?).to be(true)
    with_invite_only { expect(account.may_create_games?).to be(false) }
  end

  it "stays with a host after games:assign moves the only game" do
    host = make_account(email: "host@example.org")
    game = game_for(host)

    Game.assign_host!(game, make_account(email: "next@example.org"))

    expect(host.reload).to have_attributes(hosted_a_game: true, host_right?: true)
  end

  it "keeps a host from before the migration able to create with invite-only on" do
    host = make_account(email: "host@example.org")
    game = game_for(host)
    expect(host.reload.hosted_a_game).to be(false)

    AddAdminsAndInvitations.new.backfill_hosts
    game.update_columns(host_account_id: nil, host_token_digest: Token.digest("x"))

    with_invite_only { expect(host.reload.may_create_games?).to be(true) }
  end

  describe "removing host right" do
    before { Game.start!(power: "france", host: make_account(email: "other@example.org")).game.update_columns(host_account_id: nil, host_token_digest: Token.digest("x")) } # an unclaimed playtest game

    it "clears the mark of an account whose only ground is an invitation" do
      account = make_account(host_invited_at: Time.current)

      expect(account.removable_host_right?).to be(true)
      expect(Account.remove_host_right(account.id)).to be(true)
      expect(account.reload.host_invited_at).to be_nil
    end

    it "changes nothing for an admin, a host, an account that has hosted or one that was not invited" do
      admin = make_account(email: "admin@example.org", admin: true, host_invited_at: Time.current)
      host = make_account(email: "host@example.org", host_invited_at: Time.current)
      game_for(host)
      had = make_account(email: "had@example.org", host_invited_at: Time.current, hosted_a_game: true)
      plain = make_account(email: "plain@example.org")

      [ admin, host.reload, had, plain ].each do |account|
        expect(account.removable_host_right?).to be(false), account.email
        expect { expect(Account.remove_host_right(account.id)).to be(false) }.not_to(change { account.reload.host_invited_at })
      end
    end
  end

  describe "the admin mark" do
    def invitation(by:, **attributes)
      Invitation.create!(token_digest: Token.digest(Token.generate), sent_by_id: by.id, expires_at: 1.day.from_now, **attributes)
    end

    it "is made once" do
      account = make_account

      expect(account.make_admin!).to be(true)
      expect(account.make_admin!).to be(false)
      expect(account.reload.admin).to be(true)
    end

    it "is removed with the pending invitations that admin sent, and no others" do
      admin = make_account(email: "admin@example.org", admin: true)
      other = make_account(email: "other@example.org", admin: true)
      pending = invitation(by: admin)
      used = invitation(by: admin, redeemed_at: Time.current, redeemed_by_id: other.id)
      expired = invitation(by: admin, expires_at: 1.minute.ago)
      others = invitation(by: other)

      expect(admin.remove_admin!).to eq(1)

      expect(admin.reload.admin).to be(false)
      expect(pending.reload.revoked_at).to be_present
      expect([ used, expired, others ].map { |row| row.reload.revoked_at }).to all(be_nil)
      expect(admin.remove_admin!).to be_nil
    end
  end
end

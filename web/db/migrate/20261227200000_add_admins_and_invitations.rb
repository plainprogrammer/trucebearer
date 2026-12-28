# Admin accounts, host right and invitations (docs/architecture.md, "Accounts and sign-in").
class AddAdminsAndInvitations < ActiveRecord::Migration[8.1]
  def change
    add_column :accounts, :admin, :boolean, null: false, default: false
    add_column :accounts, :host_invited_at, :datetime
    add_column :accounts, :hosted_a_game, :boolean, null: false, default: false

    create_table :invitations do |t|
      t.string :token_digest, null: false, index: { unique: true }
      t.string :email
      t.references :sent_by, type: :integer, null: false, foreign_key: { to_table: :accounts }
      t.references :redeemed_by, type: :integer, foreign_key: { to_table: :accounts }
      t.datetime :expires_at, null: false
      t.datetime :redeemed_at
      t.datetime :revoked_at
      t.datetime :created_at, null: false
      t.check_constraint "(redeemed_at IS NULL) = (redeemed_by_id IS NULL)", name: "invitations_whole_redemption"
      t.check_constraint "redeemed_at IS NULL OR revoked_at IS NULL", name: "invitations_one_ending"
    end

    reversible { |direction| direction.up { backfill_hosts } }
  end

  # Whoever hosts today keeps the right if a game is later moved away from them.
  def backfill_hosts
    execute "UPDATE accounts SET hosted_a_game = 1 WHERE id IN (SELECT host_account_id FROM games WHERE host_account_id IS NOT NULL)"
  end
end

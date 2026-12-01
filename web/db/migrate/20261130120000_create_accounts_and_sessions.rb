# Accounts and their sessions (spec 042 FR-1). An account is an email address and an optional name; no password column, ever.
class CreateAccountsAndSessions < ActiveRecord::Migration[8.1]
  def change
    create_table :accounts do |t|
      t.string :email, null: false
      t.string :name
      t.string :webauthn_id, null: false
      t.timestamps
      t.index :email, unique: true
      t.index :webauthn_id, unique: true
      t.check_constraint "email = lower(email) AND email NOT GLOB '*[^ -~]*'", name: "accounts_email_is_lowercase"
      t.check_constraint "name IS NULL OR length(name) BETWEEN 1 AND 40", name: "accounts_name_is_none_or_1_to_40"
    end

    create_table :sessions do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :token_digest, null: false
      t.datetime :last_seen_at, null: false
      t.timestamps
      t.index :token_digest, unique: true
    end
  end
end

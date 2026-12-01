# Passkeys and the challenges their ceremonies hold (spec 042 D3, FR-1).
class CreatePasskeys < ActiveRecord::Migration[8.1]
  def change
    create_table :passkeys do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :external_id, null: false # the credential id, base64url
      t.text :public_key, null: false    # the COSE public key, base64url
      t.integer :sign_count, null: false, default: 0
      t.string :label, null: false
      t.datetime :last_used_at
      t.timestamps
      t.index :external_id, unique: true
    end

    create_table :passkey_challenges do |t|
      t.string :nonce_digest, null: false
      t.string :purpose, null: false
      t.integer :account_id # empty for signing in; the registering account otherwise
      t.string :challenge, null: false
      t.datetime :expires_at, null: false
      t.timestamps
      t.index :nonce_digest, unique: true
    end
  end
end

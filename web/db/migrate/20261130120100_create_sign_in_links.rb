# One issued sign-in: the digest of a signed token, an HMAC of a typed code, and when each use is allowed (spec 042 D4, FR-1).
class CreateSignInLinks < ActiveRecord::Migration[8.1]
  def change
    create_table :sign_in_links do |t|
      t.string :email, null: false
      t.string :token_digest # null only until the token, which carries the row's id, is made in the same transaction
      t.string :code_digest  # null for a row the rake task made: a code is bound to the browser that asked, and there is none
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.integer :failed_attempts, null: false, default: 0
      t.timestamps
      t.index :token_digest, unique: true
      t.index [ :email, :created_at ]
    end
  end
end

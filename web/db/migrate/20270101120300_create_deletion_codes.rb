# The codes that prove it is the person before their account is deleted (docs/behavior/access.md, "Deleting an account").
# A row holds no address and goes with its account.
class CreateDeletionCodes < ActiveRecord::Migration[8.1]
  def change
    create_table :deletion_codes do |t|
      t.references :account, type: :integer, null: false, foreign_key: { on_delete: :cascade }
      t.string :code_digest, null: false
      t.datetime :expires_at, null: false
      t.integer :failed_attempts, null: false, default: 0
      t.datetime :created_at, null: false
    end
  end
end

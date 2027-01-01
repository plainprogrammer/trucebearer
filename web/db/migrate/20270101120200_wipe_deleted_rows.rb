# Rows deleted before SQLite was told to overwrite them (config/database.yml, secure_delete) are still in the file, addresses
# included, and backups copy it. Rewriting the file once clears them (docs/behavior/access.md, "Deleting an account").
class WipeDeletedRows < ActiveRecord::Migration[8.1]
  disable_ddl_transaction! # VACUUM can't run inside a transaction

  # Never stops a deploy: when the database is busy or the disk is short, it says how to do it later.
  def up
    execute "VACUUM"
    later unless select_value("PRAGMA wal_checkpoint(TRUNCATE)").to_i.zero?
  rescue ActiveRecord::StatementInvalid
    later
  end

  def down
  end

  private

  def later = say("The database was not rewritten. Run it once when it is quiet: bin/rails accounts:wipe")
end

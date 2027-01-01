require "rails_helper"

# The connection this migration runs on here: a file of its own, so the app's test database is never altered.
class DeletionCodeProbe < ActiveRecord::Base
  self.abstract_class = true
end

# The table of deletion codes, up and down on a database that already holds accounts.
RSpec.describe "The deletion codes migration" do
  self.use_transactional_tests = false

  around do |example|
    Dir.mktmpdir do |directory|
      DeletionCodeProbe.establish_connection(adapter: "sqlite3", database: File.join(directory, "probe.sqlite3"))
      verbose, ActiveRecord::Migration.verbose = ActiveRecord::Migration.verbose, false
      example.run
    ensure
      ActiveRecord::Migration.verbose = verbose
      DeletionCodeProbe.remove_connection
    end
  end

  def db = DeletionCodeProbe.lease_connection

  def migration(direction)
    require Rails.root.join("db/migrate/20270101120300_create_deletion_codes.rb").to_s
    db.transaction { CreateDeletionCodes.new.exec_migration(db, direction) }
  end

  it "goes up and down around the accounts it finds, and its rows go with their account" do
    db.execute("CREATE TABLE accounts (id integer PRIMARY KEY AUTOINCREMENT NOT NULL, email text)")
    db.execute("INSERT INTO accounts (id, email) VALUES (1, 'ann@example.org')")
    before = db.select_all("SELECT * FROM accounts").to_a

    migration(:up)
    db.execute("INSERT INTO deletion_codes (account_id, code_digest, expires_at, created_at) VALUES (1, 'x', '2027-01-01', '2027-01-01')")

    expect(db.select_value("SELECT failed_attempts FROM deletion_codes")).to eq(0)
    db.execute("INSERT INTO accounts (id, email) VALUES (2, 'bob@example.org')")
    db.execute("INSERT INTO deletion_codes (account_id, code_digest, expires_at, created_at) VALUES (2, 'y', '2027-01-01', '2027-01-01')")
    db.execute("DELETE FROM accounts WHERE id = 2")
    expect(db.select_values("SELECT account_id FROM deletion_codes")).to eq([ 1 ])

    migration(:down)

    expect(db.table_exists?("deletion_codes")).to be(false)
    expect(db.select_all("SELECT * FROM accounts").to_a).to eq(before)
  end
end

require "rails_helper"
require "tmpdir"

# The connection the migration runs on here: a file of its own, so the app's test database is never altered.
class WipeProbe < ActiveRecord::Base
  self.abstract_class = true
end

# Rows deleted before SQLite overwrote them are still in the file. The migration rewrites the file once, and never stops a
# deploy when it can't.
RSpec.describe "The migration that wipes earlier deleted rows" do
  # VACUUM can't run inside a transaction.
  self.use_transactional_tests = false

  let(:address) { "zebedee.quillfeather@example.org" }

  around do |example|
    Dir.mktmpdir do |directory|
      @path = File.join(directory, "probe.sqlite3")
      # As the database was before this release: deleted rows are left where they are.
      WipeProbe.establish_connection(adapter: "sqlite3", database: @path, timeout: 100, pragmas: { secure_delete: false })
      verbose = ActiveRecord::Migration.verbose
      example.run
    ensure
      ActiveRecord::Migration.verbose = verbose
      WipeProbe.remove_connection # no later spec may pin a connection to the scratch file
    end
  end

  def db = WipeProbe.lease_connection

  def bytes = [ @path, "#{@path}-wal" ].select { |file| File.exist?(file) }.map { |file| File.binread(file) }.join

  def migrate
    require Rails.root.glob("db/migrate/*_wipe_deleted_rows.rb").sole.to_s
    WipeDeletedRows.new.exec_migration(db, :up)
  end

  before do
    db.execute("CREATE TABLE people (id INTEGER PRIMARY KEY, email TEXT)")
    200.times { |n| db.execute("INSERT INTO people (email) VALUES ('neighbour-#{n}@example.org')") }
    db.execute("INSERT INTO people (email) VALUES ('#{address}')")
    200.times { |n| db.execute("INSERT INTO people (email) VALUES ('later-#{n}@example.org')") }
    db.execute("DELETE FROM people WHERE email = '#{address}'")
    db.execute("PRAGMA wal_checkpoint(TRUNCATE)")
    ActiveRecord::Migration.verbose = false
  end

  it "leaves no byte of a row deleted earlier, and keeps the rows that are there" do
    expect(bytes).to include(address) # the residue this is about

    migrate

    expect(bytes).not_to include(address)
    expect(db.select_value("SELECT COUNT(*) FROM people")).to eq(400)
  end

  it "finishes and says how to do it by hand when another writer holds the database" do
    writer = SQLite3::Database.new(@path)
    writer.execute("BEGIN IMMEDIATE")
    ActiveRecord::Migration.verbose = true

    begin
      expect { migrate }.to output(/bin\/rails accounts:wipe/).to_stdout
    ensure
      writer.execute("ROLLBACK")
      writer.close
    end
  end
end

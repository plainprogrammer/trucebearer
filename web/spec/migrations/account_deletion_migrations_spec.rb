require "rails_helper"

# The connection the migrations run on here: a file of its own, so the app's test database is never altered.
class MigrationProbe < ActiveRecord::Base
  self.abstract_class = true
end

# The two migrations of account deletion on a database that already holds games, up and down. SQLite changes a check or a
# column's nullability by copying the table, so what these examples watch is what a copy could lose.
RSpec.describe "The account deletion migrations" do
  # The migration's own transaction must be a real one: SQLite checks deferred foreign keys only when it commits.
  self.use_transactional_tests = false

  HOSTLESS = "20270101120000"
  SENDER = "20270101120100"
  TABLES = %w[accounts games seats phases saved_orders submissions step_ins invitations].freeze

  around do |example|
    Dir.mktmpdir do |directory|
      MigrationProbe.establish_connection(adapter: "sqlite3", database: File.join(directory, "probe.sqlite3"))
      verbose, ActiveRecord::Migration.verbose = ActiveRecord::Migration.verbose, false
      example.run
    ensure
      ActiveRecord::Migration.verbose = verbose
      MigrationProbe.remove_connection # no later spec may pin a connection to the scratch file
    end
  end

  def db = MigrationProbe.lease_connection

  def files = Rails.root.glob("db/migrate/*.rb").sort_by { |path| path.basename.to_s }

  def run(version, direction)
    path = files.find { |file| file.basename.to_s.start_with?(version) } or raise "no migration #{version}"
    require path.to_s
    migration = path.basename(".rb").to_s.sub(/\A\d+_/, "").camelize.constantize.new
    db.transaction { migration.exec_migration(db, direction) }
  end

  def insert(table, row)
    now = "2027-01-01 12:00:00"
    row = { "created_at" => now }.merge(row)
    row["updated_at"] ||= now if db.column_exists?(table, :updated_at)
    db.execute("INSERT INTO #{table} (#{row.keys.join(', ')}) VALUES (#{row.values.map { |value| db.quote(value) }.join(', ')})")
    db.select_value("SELECT last_insert_rowid()")
  end

  # A database at the schema before this change, holding a hosted game, a game with only a host link, and what hangs off them.
  def fill
    files.take_while { |file| file.basename.to_s < HOSTLESS }.each { |file| run(file.basename.to_s[/\A\d+/], :up) }
    host = insert("accounts", "email" => "host@example.org", "webauthn_id" => "a")
    guest = insert("accounts", "email" => "guest@example.org", "webauthn_id" => "b")
    hosted = insert("games", "public_id" => "aaaaaaaaaaaa", "join_code" => "AAAAAA", "host_account_id" => host)
    insert("games", "public_id" => "bbbbbbbbbbbb", "join_code" => "BBBBBB", "host_token_digest" => "c" * 64)
    seat = insert("seats", "game_id" => hosted, "power" => "england", "token_digest" => "d" * 64, "held_since" => "2027-01-01", "account_id" => guest)
    phase = insert("phases", "game_id" => hosted, "number" => 1, "position" => "{}")
    insert("saved_orders", "phase_id" => phase, "seat_id" => seat, "province" => "lon", "content" => "{}")
    db.execute("INSERT INTO submissions (phase_id, seat_id, created_at) VALUES (#{phase}, #{seat}, '2027-01-01')")
    db.execute("INSERT INTO step_ins (phase_id, seat_id, created_at) VALUES (#{phase}, #{seat}, '2027-01-01')")
    insert_invitation("pending", sent_by_id: host)
    insert_invitation("used", sent_by_id: host, redeemed_by_id: guest, redeemed_at: "2027-01-01")
    { host: host, guest: guest, hosted: hosted, seat: seat }
  end

  def insert_invitation(digest, sent_by_id:, redeemed_by_id: nil, redeemed_at: nil)
    db.execute("INSERT INTO invitations (token_digest, sent_by_id, redeemed_by_id, redeemed_at, expires_at, created_at) " \
               "VALUES (#{db.quote(digest)}, #{db.quote(sent_by_id)}, #{db.quote(redeemed_by_id)}, #{db.quote(redeemed_at)}, '2027-02-01', '2027-01-01')")
  end

  def rows = TABLES.to_h { |table| [ table, db.select_all("SELECT * FROM #{table} ORDER BY id").to_a.map { |row| row.except("host_by_handover") } ] }

  def shape
    TABLES.to_h do |table|
      [ table, { indexes: db.indexes(table).map { |index| [ index.name, index.columns, index.unique, index.where ] }.sort_by(&:first),
                 foreign_keys: db.foreign_keys(table).map { |key| [ key.to_table, key.column, key.on_delete ] }.sort_by(&:to_s),
                 autoincrement: db.select_value("SELECT sql FROM sqlite_master WHERE name = #{db.quote(table)}").include?("AUTOINCREMENT") } ]
    end
  end

  def checks(table) = db.check_constraints(table).map(&:name).sort

  it "keeps every row, index, foreign key and id, up and down" do
    fill
    before = [ rows, shape ]

    [ HOSTLESS, SENDER ].each { |version| run(version, :up) }

    expect([ rows, shape ]).to eq(before)
    expect(db.select_all("PRAGMA foreign_key_check").to_a).to be_empty
    expect(checks("games")).to eq(%w[games_have_no_link_beside_a_host games_name_is_none_or_1_to_40])
    expect(db.select_values("SELECT DISTINCT host_by_handover FROM games")).to eq([ 0 ])

    [ SENDER, HOSTLESS ].each { |version| run(version, :down) }

    expect([ rows, shape ]).to eq(before)
    expect(db.select_all("PRAGMA foreign_key_check").to_a).to be_empty
    expect(checks("games")).to eq(%w[games_have_one_host_or_one_link games_name_is_none_or_1_to_40])
    expect(db.table_exists?("handovers")).to be(false)
    expect(db.column_exists?("games", "host_by_handover")).to be(false)
  end

  it "then allows a game with neither host nor link, and still refuses both" do
    ids = fill
    [ HOSTLESS, SENDER ].each { |version| run(version, :up) }

    insert("games", "public_id" => "cccccccccccc", "join_code" => "CCCCCC")

    expect { insert("games", "public_id" => "dddddddddddd", "join_code" => "DDDDDD", "host_account_id" => ids[:host], "host_token_digest" => "e" * 64) }
      .to raise_error(ActiveRecord::StatementInvalid, /games_have_no_link_beside_a_host/)
  end

  it "gives a hostless game a link no token matches on the way down, and removes it on the way up" do
    ids = fill
    [ HOSTLESS, SENDER ].each { |version| run(version, :up) }
    db.execute("UPDATE games SET host_account_id = NULL WHERE id = #{ids[:hosted]}")

    [ SENDER, HOSTLESS ].each { |version| run(version, :down) }

    digest = db.select_value("SELECT host_token_digest FROM games WHERE id = #{ids[:hosted]}")
    expect(digest).to start_with("void-")
    expect(Token.match?(digest, digest)).to be(false)

    run(HOSTLESS, :up)

    expect(db.select_value("SELECT host_token_digest FROM games WHERE id = #{ids[:hosted]}")).to be_nil
    expect(db.select_value("SELECT host_token_digest FROM games WHERE public_id = 'bbbbbbbbbbbb'")).to eq("c" * 64)
  end

  it "deletes only invitations with no sender on the way down" do
    ids = fill
    [ HOSTLESS, SENDER ].each { |version| run(version, :up) }
    insert_invitation("orphan", sent_by_id: nil, redeemed_by_id: ids[:guest], redeemed_at: "2027-01-01")

    run(SENDER, :down)

    expect(db.select_values("SELECT token_digest FROM invitations ORDER BY id")).to eq(%w[pending used])
  end
end

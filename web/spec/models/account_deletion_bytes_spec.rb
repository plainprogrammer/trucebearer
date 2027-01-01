require "rails_helper"
require "tmpdir"

# SQLite leaves a deleted row's bytes in the file unless told otherwise, and keeps old pages in the write-ahead log. Backups
# copy the raw files, so a deletion clears both (docs/behavior/access.md, "Deleting an account"). Each example has a file
# database of its own, connected as config/database.yml says, and reads its bytes.
RSpec.describe "A deleted account's address in the database files" do
  # The examples open their own database, and a checkpoint can't run inside a test's transaction.
  self.use_transactional_tests = false

  let(:address) { "zebedee.quillfeather@example.org" }
  let(:name) { "Zebedee Quillfeather" }

  around do |example|
    original = ActiveRecord::Base.connection_db_config
    verbose = ActiveRecord::Schema.verbose
    Dir.mktmpdir do |directory|
      @path = File.join(directory, "bytes.sqlite3")
      @config = original.configuration_hash.merge(database: @path)
      ActiveRecord::Base.establish_connection(@config)
      ActiveRecord::Schema.verbose = false
      load Rails.root.join("db/schema.rb")
      example.run
    ensure
      ActiveRecord::Base.establish_connection(original)
      ActiveRecord::Schema.verbose = verbose
    end
  end

  def bytes = [ @path, "#{@path}-wal" ].select { |file| File.exist?(file) }.map { |file| File.binread(file) }.join

  # Enough neighbours on both sides of the person that the tables and their indexes run to many pages and split.
  def neighbours(from, count) = count.times { |n| Account.create!(email: "neighbour-#{from + n}@example.org", name: "Neighbour #{from + n}") }

  def person_with_a_past
    neighbours(0, 300)
    account = Account.create!(email: address, name: name)
    neighbours(300, 300)
    3.times { SignInLink.issue!(address) }
    SignInLink.where(email: address).limit(2).delete_all # used and swept links of earlier days
    admin = Account.create!(email: "root@example.org", admin: true)
    invitation, _token = Invitation.make!(sent_by: admin, email: address)
    invitation.accept!(Account.create!(email: "guest@example.org"))
    Invitation.make!(sent_by: admin, email: address)
    account.update!(name: name) # a rewritten row leaves its old cell behind
    account
  end

  it "is in no byte of the database or its log once the account is deleted, nor is the name" do
    account = person_with_a_past
    expect(bytes).to include(address).and include(name) # so the search can find them

    AccountDeletion.run!(account)

    expect(bytes).not_to include(address)
    expect(bytes).not_to include(name)
    expect(Account.count).to eq(602)
  end

  it "still deletes, and logs no address, when another reader keeps the log from being emptied" do
    account = person_with_a_past
    ActiveRecord::Base.establish_connection(@config.merge(timeout: 100))
    reader = SQLite3::Database.new(@path)
    reader.execute("BEGIN")
    reader.execute("SELECT COUNT(*) FROM accounts")
    output = StringIO.new
    sink = ActiveSupport::Logger.new(output)
    Rails.logger.broadcast_to(sink)
    begin
      AccountDeletion.run!(account)
    ensure
      Rails.logger.stop_broadcasting_to(sink)
      reader.execute("COMMIT")
      reader.close
    end

    expect(Account.where(id: account.id)).to be_empty
    expect(output.string).to include("write-ahead log")
    expect(output.string).not_to include(address)
  end
end

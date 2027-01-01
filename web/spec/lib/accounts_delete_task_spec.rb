require "rails_helper"
require "rake"

# bin/rails accounts:delete EMAIL=... [HAND=...] [RETIRE=1]: the operator deletes an account for a person who asks by
# email (docs/behavior/access.md, "Deleting an account"). It prints game ids, powers and counts, and never an address.
RSpec.describe "The accounts:delete task" do
  before(:all) do
    Rails.application.load_tasks unless Rake::Task.task_defined?("accounts:delete") # a second load would double sign_in:link's action
  end

  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }

  def run(task = "accounts:delete", **variables)
    names = %w[EMAIL HAND RETIRE]
    originals = names.index_with { |name| ENV[name] }
    names.each { |name| ENV.delete(name) }
    variables.each { |name, value| ENV[name.to_s.upcase] = value }
    Rake::Task[task].reenable
    Rake::Task[task].invoke
  ensure
    originals.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
  end

  # Runs it and gives [ exit status, everything it printed ].
  def outcome(...)
    out, err = $stdout, $stderr
    $stdout = $stderr = printed = StringIO.new
    status = 0
    begin
      run(...)
    rescue SystemExit => exit
      status = exit.status
    ensure
      $stdout, $stderr = out, err
    end
    [ status, printed.string ]
  end

  def game_of(account, power = "england") = Game.start!(host: account, power: power).game

  def claimed(game, power, account) = game.take_seat!(power).first.tap { |seat| seat.claim_by(account) }

  def stored = [ Account.order(:id).map(&:attributes), Game.order(:id).map(&:attributes), Seat.order(:id).map(&:attributes), Handover.count ]

  def refused(**variables)
    before = stored
    status, printed = outcome(**variables)
    expect(status).not_to eq(0), printed
    expect(stored).to eq(before), printed
    printed
  end

  it "deletes, whatever the capitals and spaces of the address, and prints no address" do
    ann

    status, printed = outcome(email: "  Ann@Example.ORG ")

    expect(status).to eq(0), printed
    expect(Account.where(id: ann.id)).to be_empty
    expect(printed).to include("The account is deleted.")
    expect(printed).not_to match(/@/)
  end

  it "with running games and no choice, lists their ids and who can take each over, and changes nothing" do
    handed = game_of(ann)
    claimed(handed, "france", bob)
    alone = game_of(ann)

    printed = refused(email: "ann@example.org")

    expect(printed).to include("#{handed.public_id}: france", "#{alone.public_id}: nobody, so retire it", "HAND=", "RETIRE=1")
    expect(printed).not_to include("@example")
  end

  it "hands and retires as HAND and RETIRE say" do
    handed = game_of(ann)
    claimed(handed, "france", bob)
    retired = game_of(ann)
    claimed(retired, "germany", bob)

    status, printed = outcome(email: "ann@example.org", hand: "#{handed.public_id}:france", retire: "1")

    expect(status).to eq(0), printed
    expect(handed.reload).to have_attributes(host_account_id: bob.id, host_by_handover: true)
    expect(retired.reload).to be_retired
    expect(printed).to include("#{handed.public_id}: handed to france", "#{retired.public_id}: retired")
    expect(printed).not_to include("@example")
  end

  it "refuses the only admin and says to add another first" do
    ann.make_admin!

    printed = refused(email: "ann@example.org")

    expect(printed).to include("only admin", "admins:add")
  end

  it "removes what holds an address that has no account, says how many and exits 0" do
    sender = make_account(email: "root@example.org", admin: true)
    Invitation.make!(sent_by: sender, email: "gone@example.org")
    SignInLink.issue!("gone@example.org")

    status, printed = outcome(email: "gone@example.org")

    expect(status).to eq(0), printed
    expect([ Invitation.where(email: "gone@example.org").count, SignInLink.where(email: "gone@example.org").count ]).to eq([ 0, 0 ])
    expect(printed).to include("No account with that address.", "2 records")
    expect(printed).not_to match(/@/)
  end

  it "refuses no address, text that is not one, and a choice it can't carry out, changing nothing" do
    running = game_of(ann)
    claimed(running, "france", bob)
    over = game_of(ann).tap(&:retire!)
    theirs = game_of(bob)

    expect(refused).to include("EMAIL=<address>")
    expect(refused(email: "nonsense")).to include("EMAIL=<address>")
    expect(refused(email: "ann@example.org", hand: "ann@example.org:france")).to include("HAND must be").and satisfy { |text| !text.include?("@example") }
    expect(refused(email: "ann@example.org", hand: "#{running.public_id}:france,#{running.public_id}:france")).to include("HAND must be")
    expect(refused(email: "ann@example.org", hand: "#{over.public_id}:france")).to include("#{over.public_id} is not a running game")
    expect(refused(email: "ann@example.org", hand: "#{theirs.public_id}:england")).to include("#{theirs.public_id} is not a running game")
    expect(refused(email: "ann@example.org", hand: "#{running.public_id}:england")).to include("england can't take #{running.public_id} over")
    expect(refused(email: "ann@example.org", retire: "yes")).to include("RETIRE=1")
  end

  it "does not wait, with a hosted game to retire" do
    game_of(ann)
    expect_any_instance_of(AccountDeletion).not_to receive(:sleep)

    status, printed = outcome(email: "ann@example.org", retire: "1")

    expect(status).to eq(0), printed
  end

  it "says to run accounts:wipe when the log could not be emptied, whether or not there was an account" do
    ann
    allow(AccountDeletion).to receive(:empty_write_ahead_log).and_return(false)

    [ "ann@example.org", "gone@example.org" ].each do |address|
      status, printed = outcome(email: address)

      expect(status).to eq(0), printed
      expect(printed).to include("bin/rails accounts:wipe")
      expect(printed).not_to match(/@/)
    end
  end

  it "says nothing changed and to run it again when the account goes while it runs" do
    ann
    allow(AccountDeletion).to receive(:run!).and_raise(Account::Gone)

    status, printed = outcome(email: "ann@example.org")

    expect([ status, printed ]).to eq([ 1, "Something changed while this ran. Nothing was deleted. Run it again.\n" ])
  end

  it "sends the waiting live updates before it ends" do
    ann
    expect(AccountDeletion).to receive(:flush_live_updates!)

    outcome(email: "ann@example.org")
  end

  describe "accounts:wipe" do
    # VACUUM can't run inside a test's transaction. The example stores nothing.
    self.use_transactional_tests = false

    it "rewrites the database file and says so" do
      status, printed = outcome("accounts:wipe")

      expect(status).to eq(0), printed
      expect(printed).to include("The database file was rewritten.")
    end

    it "gives the database's own reason when it can't, which need not be that it is busy" do
      failure = ActiveRecord::StatementInvalid.new("SQLite3::FullException: database or disk is full")
      allow(ActiveRecord::Base.connection).to receive(:execute).with("VACUUM").and_raise(failure)

      status, printed = outcome("accounts:wipe")

      expect(status).to eq(1)
      expect(printed).to include("The database file was not rewritten: SQLite3::FullException: database or disk is full")
    end
  end
end

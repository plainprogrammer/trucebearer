require "rails_helper"
require "rake"

RSpec.describe "The admins rake tasks" do
  before(:context) do
    Rails.application.load_tasks unless Rake::Task.task_defined?("admins:add")
  end

  def run(name, email)
    saved = ENV["EMAIL"]
    ENV["EMAIL"] = email
    Rake::Task[name].reenable
    Rake::Task[name].invoke
  ensure
    ENV["EMAIL"] = saved
  end

  let!(:account) { make_account(email: "ann@example.org") }

  it "marks an admin, and says so again without changing anything" do
    expect { run("admins:add", " Ann@Example.org ") }.to output("ann@example.org is now an admin.\n").to_stdout
    expect(account.reload.admin).to be(true)
    expect { run("admins:add", "ann@example.org") }.to output("ann@example.org is already an admin.\n").to_stdout
  end

  it "refuses an unknown or missing address and makes no account" do
    %w[ admins:add admins:remove ].product([ "nobody@example.org", "", nil ]).each do |task, email|
      expect { expect { run(task, email) }.to raise_error(SystemExit) }
        .to output(/No account with that address/).to_stderr
    end
    expect(Account.count).to eq(1)
    expect(account.reload.admin).to be(false)
  end

  it "removes the mark and says how many invitations it withdrew" do
    account.make_admin!
    Invitation.create!(token_digest: "x" * 64, sent_by_id: account.id, expires_at: 1.day.from_now)

    expect { run("admins:remove", "ann@example.org") }.to output("ann@example.org is no longer an admin. 1 pending invitation withdrawn.\n").to_stdout
    expect(account.reload.admin).to be(false)
    expect { run("admins:remove", "ann@example.org") }.to output("ann@example.org is not an admin.\n").to_stdout
  end
end

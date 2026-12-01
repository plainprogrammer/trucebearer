require "rails_helper"
require "rake"

# bin/rails sign_in:link EMAIL=... (spec 042 D11, AC-7.5): the way in for an instance with no mail server.
RSpec.describe "The sign_in:link task" do
  before(:all) do
    Rails.application.load_tasks unless Rake::Task.task_defined?("sign_in:link")
  end

  def run_task(email: nil)
    task = Rake::Task["sign_in:link"]
    task.reenable
    original = ENV["EMAIL"]
    email.nil? ? ENV.delete("EMAIL") : ENV["EMAIL"] = email
    task.invoke
  ensure
    original.nil? ? ENV.delete("EMAIL") : ENV["EMAIL"] = original
  end

  def link_from(output) = output[%r{(?:https://\S+)?/sign-in/link\?token=\S+}]
  def token_from(link) = Rack::Utils.parse_query(URI(link).query)["token"]

  it "prints a working link on the configured host and no code, and the link signs in once" do
    link = nil
    with_env("TRUCEBEARER_HOST" => "play.example.org") do
      expect { run_task(email: " Ann@Example.org ") }.to output(%r{\Ahttps://play\.example\.org/sign-in/link\?token=\S+\n\z}).to_stdout
    end
    row = SignInLink.last
    expect(row.email).to eq("ann@example.org")
    expect(row.code_digest).to be_nil

    token = nil
    with_env("TRUCEBEARER_HOST" => "play.example.org") do
      out = StringIO.new
      $stdout = out
      begin
        run_task(email: "ann@example.org")
      ensure
        $stdout = STDOUT
      end
      link = link_from(out.string)
      token = token_from(link)
    end

    expect(SignInLink.redeem_token(token)).to be_present
    expect(SignInLink.redeem_token(token)).to be_nil
  end

  it "leaves the first link working when it is run again, and counts toward no limit" do
    first = StringIO.new
    $stdout = first
    begin
      run_task(email: "ann@example.org")
      run_task(email: "ann@example.org")
    ensure
      $stdout = STDOUT
    end
    links = first.string.lines.map { |line| link_from(line) }

    expect(links.size).to eq(2)
    expect(links.map { |l| SignInLink.redeem_token(token_from(l)) }).to all(be_present)
    21.times { SignInLink.issue!("ann@example.org", with_code: false) }
    expect(SignInLink.over_daily_cap?("ann@example.org")).to be(false)
  end

  it "prints a path and a note when TRUCEBEARER_HOST is not set" do
    expect { run_task(email: "ann@example.org") }
      .to output(%r{\A/sign-in/link\?token=\S+\n\z}).to_stdout.and output(/TRUCEBEARER_HOST is not set/).to_stderr
  end

  it "exits with an error, and writes nothing, for a missing or malformed address" do
    [ nil, "", "not an address", "ann@exämple.org" ].each do |bad|
      expect { run_task(email: bad) }.to raise_error(SystemExit).and output(/Give an address/).to_stderr
    end

    expect(SignInLink.count).to eq(0)
  end
end

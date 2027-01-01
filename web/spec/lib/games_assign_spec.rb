require "rails_helper"
require "rake"

# bin/rails games:assign GAME=... EMAIL=...: the maintainer's way to set a game's host account.
# It is a request spec as well, because it also covers what the old host sees on /host afterwards.
RSpec.describe "The games:assign task", type: :request do
  before(:all) do
    Rails.application.load_tasks unless Rake::Task.task_defined?("games:assign") # a second load would double sign_in:link's action
  end

  let(:started) { Game.start!(host: make_account(email: "old@example.org"), power: "england") }

  def run(game:, email:)
    originals = %w[GAME EMAIL].index_with { |name| ENV[name] } # with_env restores only the sign-in variables, so these are put back here
    ENV["GAME"] = game
    ENV["EMAIL"] = email
    Rake::Task["games:assign"].reenable
    Rake::Task["games:assign"].invoke
  ensure
    originals.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
  end

  it "assigns to the account with that address, whatever its case, and prints one line" do
    ann = make_account(email: "ann@example.org")
    game = started.game

    expect { run(game: game.public_id, email: "Ann@Example.org") }.to output(/\A[^\n]*#{game.public_id}[^\n]*ann@example\.org[^\n]*\n\z/).to_stdout
    expect(game.reload).to have_attributes(host_account_id: ann.id, host_token_digest: nil)
  end

  it "assigns a game nobody has claimed yet, and erases its link" do
    ann = make_account(email: "ann@example.org")
    legacy = legacy_game

    expect { run(game: legacy.game.public_id, email: "ann@example.org") }.to output(/ann@example\.org/).to_stdout
    expect(legacy.game.reload).to have_attributes(host_account_id: ann.id, host_token_digest: nil)
  end

  it "aborts for an unknown game or an address with no account, says which, changes nothing and sends no mail" do
    make_account(email: "ann@example.org")
    game = started.game

    expect { run(game: "zzzzzzzzzzzz", email: "ann@example.org") }.to raise_error(SystemExit) { |error| expect(error.status).not_to eq(0) }.and output(/No game/).to_stderr
    expect { run(game: game.public_id, email: "nobody@example.org") }.to raise_error(SystemExit) { |error| expect(error.status).not_to eq(0) }.and output(/No account/).to_stderr
    expect(Account.where(email: "nobody@example.org")).to be_none
    expect(game.reload.host_account.email).to eq("old@example.org")
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "says there is no account when it was deleted while the task ran" do
    ann = make_account(email: "ann@example.org")
    game = started.game
    allow(Game).to receive(:assign_host!).and_wrap_original do |original, *arguments|
      Account.where(id: ann.id).delete_all
      original.call(*arguments)
    end

    expect { run(game: game.public_id, email: "ann@example.org") }.to raise_error(SystemExit) { |error| expect(error.status).not_to eq(0) }.and output(/No account/).to_stderr
    expect(game.reload.host_account.email).to eq("old@example.org")
  end

  it "reassigns a game that has a host, and the old account is a stranger afterwards" do
    game = started.game
    old_phone = sign_in_session(game.host_account).first
    new_account = make_account(email: "new@example.org")
    new_phone = sign_in_session(new_account).first
    path = "/games/#{game.public_id}/host"

    old_phone.get path
    expect(old_phone.response).to have_http_status(:ok)

    expect { run(game: game.public_id, email: "new@example.org") }.to output(/new@example\.org/).to_stdout

    old_phone.get path
    expect(old_phone.response).to have_http_status(:not_found)
    expect(old_phone.response.body).to include("We can't find that page.")
    new_phone.get path
    expect(new_phone.response).to have_http_status(:ok)
  end
end

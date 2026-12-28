require "spec_helper"

# The README says how hosting works now that the host is an account.
RSpec.describe "The Hosting a game note in the README" do
  readme = File.read(File.expand_path("../../README.md", __dir__))
  section = readme[/^## Hosting a game\n.*?(?=^## |\z)/m].to_s
  coming_back = readme[/^## Coming back to a game\n.*?(?=^## |\z)/m].to_s
  signing_in = readme[/^## Signing in\n.*?(?=^## |\z)/m].to_s

  it "is its own section, and the section called Playtest access is gone" do
    expect(section).not_to be_empty
    expect(readme).not_to include("## Playtest access")
    expect(readme).not_to include('See "Playtest access"')
  end

  it "says a game is made by a signed-in account, and that the host is that account on any phone" do
    expect(section).to include("sign in").and include("account")
    expect(section).to include("any phone")
    expect(section).to include("/sign-in")
  end

  it "says who may create a game on an invite-only instance, and that joining asks nothing" do
    expect(section).to include("`TRUCEBEARER_INVITE_ONLY`").and include("unset")
    expect(section).to include("has already hosted")
    expect(section).to include("needs no account")
  end

  it "says a playtest game is claimed by the host link or by the cookie the browser holds, with a confirmation, once" do
    expect(section).to include("playtest game").and include("host link")
    expect(section).to include("`host_` cookie").and include("claim")
    expect(section).to include("Claim this game")
    expect(section).to include("once")
    expect(section).to include("no longer grants host rights")
  end

  it "says what a host who signs in on a player's phone sees" do
    expect(section).to include("player's phone").and include("step-in")
    expect(section).to include("seat cookie")
  end

  it "gives the games:assign task with its Kamal form, its refusals, and that it retires the host link" do
    expect(section).to include("bin/rails games:assign GAME=").and include("EMAIL=")
    expect(section).to include("bin/kamal app exec 'bin/rails games:assign GAME=")
    expect(section).to include("public id").and include("sign in once")
    expect(section).to include("exits with an error").and include("no mail")
  end

  it "keeps the time zone paragraph and the seat-link warning" do
    expect(section).to include("`TRUCEBEARER_TIME_ZONE`")
    expect(section).to include("Seat links carry a secret token")
  end

  it "no longer says creating a game needs a shared passphrase, or calls the host link a password" do
    expect(readme).not_to include("Creating a game needs a shared passphrase")
    expect(readme).not_to include("treat a host link like a password")
    expect(readme).not_to include("the host token cannot be rotated")
  end

  it "lists the invite-only setting as a setting in the clear" do
    row = readme.lines.find { |line| line.start_with?("| `TRUCEBEARER_INVITE_ONLY`") }

    expect(row).not_to be_nil
    expect(row.split("|")[3].strip).to eq("No")
  end

  it "says in Coming back to a game that a host cookie lists only a claim, and the account lists its games" do
    expect(coming_back).not_to include("The page looks at every `host_` and `seat_` cookie")
    expect(coming_back).to include("Claim your games").and include("You host this game")
    expect(coming_back).to include("`seat_` cookie")
    expect(coming_back).to include("signed-in account")
  end

  it "no longer says nothing requires an account, and still says guests are unchanged" do
    expect(readme).not_to include("nothing requires one yet")
    expect(signing_in).not_to include("host who uses the host link play exactly as before")
    expect(signing_in).to include("guest").and include("unchanged")
    expect(signing_in).to include("Hosting a game")
  end

  it "says how to make and unmake an admin, turn invite-only on, and what happens with no admin" do
    admins = readme[/^## Admins and invitations\n.*?(?=^## |\z)/m].to_s

    expect(admins).to include("bin/rails admins:add EMAIL=").and include("bin/rails admins:remove EMAIL=")
    expect(admins).to include("bin/kamal app exec 'bin/rails admins:add EMAIL=")
    expect(admins).to include("`TRUCEBEARER_INVITE_ONLY`").and include("sign in once")
    expect(admins).to include("no admin").and include("nobody new")
    expect(admins).to include("14 days").and include("once")
  end

  it "says plainly, in the README and the CHANGELOG, to set the setting with or before the upgrade" do
    changelog = File.read(File.expand_path("../../CHANGELOG.md", __dir__))

    # The whole change log: a release moves the entry from "Unreleased" under its version.
    [ readme[/^## Admins and invitations\n.*?(?=^## |\z)/m].to_s, changelog ].each do |text|
      expect(text).to include("`TRUCEBEARER_INVITE_ONLY`").and include("with or before the upgrade")
      expect(text).to include("any signed-in account can create a game")
      expect(text).to include("old passphrase secret").and include("private copy of the deploy files")
    end
  end
end

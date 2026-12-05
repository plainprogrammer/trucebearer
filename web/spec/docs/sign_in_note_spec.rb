require "spec_helper"

# The README says how signing in works for the person who runs the instance.
RSpec.describe "The Signing in note in the README" do
  readme = File.read(File.expand_path("../../README.md", __dir__))
  section = readme[/^## Signing in\n.*?(?=^## |\z)/m].to_s

  it "exists, as its own section" do
    expect(section).not_to be_empty
  end

  it "names every variable the sign-in feature reads" do
    %w[TRUCEBEARER_SMTP_ADDRESS TRUCEBEARER_MAIL_FROM TRUCEBEARER_SMTP_PORT TRUCEBEARER_SMTP_USERNAME TRUCEBEARER_SMTP_PASSWORD
       TRUCEBEARER_PASSKEY_ORIGIN TRUCEBEARER_HOST].each { |name| expect(section).to include("`#{name}`") }
  end

  it "says mail is on only with the server, the From address and the host, and what happens otherwise" do
    expect(section).to include("only when").and include("log")
    expect(section).to include("the log holds").and include("sign in as")
  end

  it "gives the rake task and the Kamal way to run it" do
    expect(section).to include("bin/rails sign_in:link EMAIL=").and include("bin/kamal app exec")
  end

  it "warns that the passkey origin is chosen once, and that unset it rests on the browser alone" do
    expect(section).to include("Choose").and include("once")
    expect(section).to include("browser alone")
  end

  it "says no password is stored, names the one new gem and why, and says how a lost passkey is recovered" do
    expect(section).to include("No password")
    expect(section).to include("`webauthn`").and include("Rails has no passkeys")
    expect(section).to include("lost").and include("Remove")
  end

  it "names the native app setting, says a change reaches phones within about a week, and says self-built apps are unsupported" do
    expect(section).to include("`TRUCEBEARER_IOS_APP_ID`").and include("about a week")
    expect(section).to include("does not support such builds")
  end

  it "says what guests keep, and that the account and the session are separate from game cookies" do
    expect(section).to include("guest").and include("unchanged")
  end
end

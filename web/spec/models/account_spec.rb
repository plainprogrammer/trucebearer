require "rails_helper"

# An account is an email address and an optional name; no password is ever stored (spec 042 D1, D15, AC-1.7, AC-1.8).
RSpec.describe Account do
  it "stores the address lowercase with the spaces around it removed" do
    expect(Account.create!(email: "  Ann@Example.ORG ").email).to eq("ann@example.org")
  end

  it "gives each account its own random passkey user handle, which is not the address" do
    first = Account.create!(email: "a@example.org")
    second = Account.create!(email: "b@example.org")

    expect(first.webauthn_id).to be_present
    expect(first.webauthn_id).not_to eq(second.webauthn_id)
    expect(first.webauthn_id).not_to include("a@example.org")
    expect(Base64.urlsafe_decode64(first.webauthn_id).bytesize).to eq(32)
  end

  it "has one account per address, enforced by the database" do
    Account.create!(email: "ann@example.org")

    expect { Account.new(email: "ANN@example.org").save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "refuses an address that is not lowercase ASCII at the database, the last line of defence" do
    columns = %w[email webauthn_id created_at updated_at]
    now = Time.current.iso8601
    expect {
      Account.connection.execute("INSERT INTO accounts (#{columns.join(',')}) VALUES ('Ann@example.org', 'x', '#{now}', '#{now}')")
    }.to raise_error(ActiveRecord::StatementInvalid, /accounts_email_is_lowercase/)
  end

  describe ".email_shaped? (AC-1.7)" do
    it "accepts an ordinary address, with the spaces around it" do
      expect(Account.email_shaped?(" Ann@Example.org ")).to be(true)
      expect(Account.email_shaped?("ann+games@mail.example.org")).to be(true)
    end

    it "refuses what is not an email shape" do
      [ "", "ann", "ann@", "@example.org", "ann@example", "a nn@example.org", "ann@exa mple.org", "ann@@example.org",
        "ann@example.org\n", "ann@exam\nple.org", "ann@example.org\r\nBcc: x@y.z", "ann\u0000@example.org",
        "ann@exämple.org", "änn@example.org", "#{'a' * 250}@example.org", [ "ann@example.org" ], { a: 1 }, nil ].each do |bad|
        expect(Account.email_shaped?(bad)).to be(false), bad.inspect
      end
    end
  end

  it "has no password column and no table with one (D15)" do
    schema = File.read(Rails.root.join("db/schema.rb"))

    expect(schema).not_to match(/password/i)
    expect(Account.column_names).not_to include("password_digest")
  end
end

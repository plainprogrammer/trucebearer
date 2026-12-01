require "rails_helper"

# An issued sign-in: a signed token and a code, stored as digests, single use (spec 042 D4, AC-1.3, AC-1.4, AC-1.8).
RSpec.describe SignInLink do
  include ActiveSupport::Testing::TimeHelpers

  it "issues a row that expires in 15 minutes, with a token and an 8 digit code kept as text" do
    row, token, code = SignInLink.issue!("ann@example.org")

    expect(row.email).to eq("ann@example.org")
    expect(row.expires_at).to be_within(5.seconds).of(15.minutes.from_now)
    expect(token).to be_present
    expect(code).to match(/\A\d{8}\z/)
  end

  it "stores a digest of the token and an HMAC of the code, and neither in the clear (AC-1.8)" do
    row, token, code = SignInLink.issue!("ann@example.org")

    expect(row.token_digest).to eq(Token.digest(token))
    expect(row.code_digest).to eq(SignInLink.digest_code(code))
    expect(row.code_digest).not_to eq(Token.digest(code)) # a bare hash of one of 10^8 codes could be reversed from the database
    expect(row.attributes.values.map(&:to_s)).not_to include(token, code)
  end

  it "keeps a leading zero in the code" do
    allow(SecureRandom).to receive(:random_number).with(10**8).and_return(42)

    expect(SignInLink.issue!("ann@example.org").last).to eq("00000042")
  end

  it "makes a row with no code for the rake task" do
    row, token, code = SignInLink.issue!("ann@example.org", with_code: false)

    expect(code).to be_nil
    expect(row.code_digest).to be_nil
    expect(SignInLink.redeem_token(token)).to eq(row)
  end

  it "deletes rows older than a day when a new one is issued, and keeps the younger" do
    old, = SignInLink.issue!("a@example.org")
    travel 25.hours
    young, = SignInLink.issue!("b@example.org")
    travel 1.hour
    SignInLink.issue!("c@example.org")

    expect(SignInLink.exists?(old.id)).to be(false)
    expect(SignInLink.exists?(young.id)).to be(true)
  end

  describe ".redeem_token" do
    it "consumes the row once" do
      row, token, = SignInLink.issue!("ann@example.org")

      expect(SignInLink.redeem_token(token)).to eq(row)
      expect(row.reload.consumed_at).to be_present
      expect(SignInLink.redeem_token(token)).to be_nil
    end

    it "refuses a token after 15 minutes" do
      _row, token, = SignInLink.issue!("ann@example.org")
      travel 16.minutes

      expect(SignInLink.redeem_token(token)).to be_nil
    end

    it "refuses a tampered token, an empty one, nil, and a signed token whose row is gone" do
      row, token, = SignInLink.issue!("ann@example.org")

      expect(SignInLink.redeem_token(token.sub(/.\z/) { |c| c == "A" ? "B" : "A" })).to be_nil
      expect([ SignInLink.redeem_token(""), SignInLink.redeem_token(nil) ]).to all(be_nil)
      row.delete
      expect(SignInLink.redeem_token(token)).to be_nil
    end

    it "refuses a validly signed token that is not the one issued, because the row holds the digest of the issued one" do
      row, = SignInLink.issue!("ann@example.org")
      other = row.generate_token_for(:sign_in) # the same row, a token made later (a different expiry, so a different token)
      travel 1.minute
      other = row.generate_token_for(:sign_in)

      expect(SignInLink.redeem_token(other)).to be_nil
    end

    it "loses to a second consumer: the update that sets the consumed time is atomic" do
      row, = SignInLink.issue!("ann@example.org")

      expect(row.consume!).to eq(row)
      expect(SignInLink.find(row.id).consume!).to be_nil
    end
  end

  describe ".account_for" do
    it "finds an existing account and says it was not made now" do
      existing = Account.create!(email: "ann@example.org")

      expect(SignInLink.account_for("ann@example.org")).to eq([ existing, false ])
    end

    it "makes an account for a new address and says so (D2)" do
      account, made = SignInLink.account_for("new@example.org")

      expect(account).to be_persisted
      expect(account.email).to eq("new@example.org")
      expect(made).to be(true)
      expect(SignInLink.account_for("new@example.org").last).to be(false)
    end
  end

  describe ".over_daily_cap? (D6)" do
    it "is true at 20 rows with a code in 24 hours, and the rake task's rows count toward none" do
      19.times { SignInLink.issue!("ann@example.org") }
      5.times { SignInLink.issue!("ann@example.org", with_code: false) }
      expect(SignInLink.over_daily_cap?("ann@example.org")).to be(false)

      SignInLink.issue!("ann@example.org")
      expect(SignInLink.over_daily_cap?("ann@example.org")).to be(true)
      expect(SignInLink.over_daily_cap?("bob@example.org")).to be(false)
    end

    it "forgets a row after a day" do
      20.times { SignInLink.issue!("ann@example.org") }
      travel 25.hours

      expect(SignInLink.over_daily_cap?("ann@example.org")).to be(false)
    end
  end
end

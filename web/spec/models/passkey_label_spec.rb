require "rails_helper"

# A passkey's label: the owner's name for it, or "Added <date>" (docs/behavior/access.md, "Accounts and signing in").
RSpec.describe Passkey, "label" do
  include ActiveSupport::Testing::TimeHelpers

  let(:account) { make_account }

  def make(label: :none, **attributes)
    attributes[:label] = label unless label == :none
    account.passkeys.create!(external_id: "id-#{SecureRandom.hex(4)}", public_key: "key", **attributes)
  end

  around do |example|
    original = ENV["TRUCEBEARER_TIME_ZONE"]
    example.run
  ensure
    ENV["TRUCEBEARER_TIME_ZONE"] = original
  end

  it "gives a passkey made without a label 'Added <date>' for its created_at in the table's zone" do
    ENV["TRUCEBEARER_TIME_ZONE"] = nil
    travel_to(Time.utc(2026, 11, 30, 12)) do
      passkey = make

      expect(passkey.label).to eq("Added 30 Nov 2026")
      expect(passkey.named?).to be(false)
    end
  end

  it "keeps the label's day and created_at's day the same across midnight in the table's zone" do
    ENV["TRUCEBEARER_TIME_ZONE"] = "America/New_York"
    passkey = nil
    travel_to(Time.utc(2026, 12, 1, 4, 59, 59)) do # 23:59:59 on 30 Nov in New York
      passkey = account.passkeys.build(external_id: "late", public_key: "key")
      passkey.valid?
    end
    travel_to(Time.utc(2026, 12, 1, 5, 0, 1)) { passkey.save! }

    expect(passkey.created_at).to eq(Time.utc(2026, 12, 1, 4, 59, 59))
    expect(passkey.label).to eq("Added 30 Nov 2026")
    expect(passkey.named?).to be(false)
  end

  it "cleans an assigned label with CleanName" do
    passkey = make(label: "  Work\tlaptop ​")

    expect(passkey.label).to eq("Work laptop")
    expect(passkey.named?).to be(true)
  end

  it "gives the default for a blank, invisible-only or nil label" do
    [ "", "   ", "​‍", nil ].each do |blank|
      passkey = make(label: "iPhone")
      passkey.update!(label: blank)

      expect(passkey.label).to eq(Passkey.default_label(passkey.created_at)), blank.inspect
      expect(passkey.named?).to be(false), blank.inspect
    end
  end

  it "accepts 40 characters and refuses 41" do
    expect(account.passkeys.build(external_id: "a", public_key: "k", label: "é" * 40)).to be_valid

    too_long = account.passkeys.build(external_id: "b", public_key: "k", label: "é" * 41)
    expect(too_long).not_to be_valid
    expect(too_long.errors).to include(:label)
  end

  it "uses the one limit of every name" do
    expect(Passkey::LABEL_LIMIT).to eq(CleanName::LIMIT)
  end

  it "has the database refuse 0 and 41 characters, even past the model" do
    passkey = make
    expect { Passkey.connection.execute("UPDATE passkeys SET label = '' WHERE id = #{passkey.id}") }.to raise_error(ActiveRecord::CheckViolation)
    expect { Passkey.connection.execute("UPDATE passkeys SET label = '#{'x' * 41}' WHERE id = #{passkey.id}") }.to raise_error(ActiveRecord::CheckViolation)
  end

  it "may hold one label on two passkeys of one account" do
    make(label: "iPhone")

    expect { make(label: "iPhone") }.not_to raise_error
    expect(account.passkeys.where(label: "iPhone").count).to eq(2)
  end

  it "says named? only for a label other than the default, even a typed copy of an 'Added' date" do
    travel_to(Time.utc(2026, 12, 1, 12)) do
      expect(make.named?).to be(false)
      expect(make(label: "Added 30 Nov 2026").named?).to be(true)
      expect(make(label: "Added 1 Dec 2026").named?).to be(false)
    end
  end

  it "says when it was added, as a day in the table's zone" do
    ENV["TRUCEBEARER_TIME_ZONE"] = nil
    travel_to(Time.utc(2026, 11, 30, 12)) { expect(make.added_text).to eq("30 Nov 2026") }
  end
end

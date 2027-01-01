require "rails_helper"

# The code a person types to delete their account: 8 digits, mailed to the account's address, and nothing else proves it is
# them (docs/behavior/access.md, "Deleting an account").
RSpec.describe DeletionCode do
  include ActiveSupport::Testing::TimeHelpers

  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }

  def wrong(code) = code == "00000000" ? "00000001" : "00000000"

  it "is 8 digits, and only a keyed digest of it is stored" do
    row, code = described_class.issue!(ann)

    expect(code).to match(/\A\d{8}\z/)
    expect(row.reload.attributes.values.map(&:to_s)).not_to include(code)
    expect(row.code_digest).not_to eq(SignInLink.digest_code(code)) # a key of its own
  end

  it "is right for 15 minutes, and not after" do
    freeze_time
    _row, code = described_class.issue!(ann)

    travel 15.minutes - 1.second
    expect([ described_class.live?(ann), described_class.right?(ann, code) ]).to eq([ true, true ])

    travel 1.second
    expect([ described_class.live?(ann), described_class.right?(ann, code) ]).to eq([ false, false ])
  end

  it "takes the code with spaces and hyphens, and stays right until the account goes" do
    _row, code = described_class.issue!(ann)

    expect(described_class.right?(ann, " #{code[0, 4]}-#{code[4, 4]} ")).to be(true)
    expect(described_class.right?(ann, code)).to be(true)
  end

  it "is wrong for another account, and a sign-in code is wrong too" do
    _row, code = described_class.issue!(bob)
    described_class.issue!(ann)
    _link, _token, sign_in_code = SignInLink.issue!(ann.email)

    expect(described_class.right?(ann, code)).to be(false)
    expect(described_class.right?(ann, sign_in_code)).to be(false)
    [ nil, "", "abc", [ code ], { "a" => "b" } ].each { |typed| expect(described_class.right?(ann, typed)).to be(false) }
  end

  it "stops every code after the day's tenth wrong try, a code asked for afterwards included" do
    _row, code = described_class.issue!(ann)

    9.times { described_class.right?(ann, wrong(code)) }
    expect([ described_class.spent?(ann), described_class.right?(ann, code) ]).to eq([ false, true ])

    described_class.right?(ann, wrong(code))
    _again, fresh = described_class.issue!(ann)

    expect([ described_class.spent?(ann), described_class.right?(ann, code), described_class.right?(ann, fresh) ]).to eq([ true, false, false ])
    expect(described_class.spent?(bob)).to be(false)

    travel 24.hours + 1.second
    _next_day, code = described_class.issue!(ann)

    expect([ described_class.spent?(ann), described_class.right?(ann, code) ]).to eq([ false, true ])
  end

  it "caps codes at 20 in a day, and forgets rows older than one" do
    19.times { described_class.issue!(ann) }
    expect(described_class.over_daily_cap?(ann)).to be(false)

    described_class.issue!(ann)
    expect([ described_class.over_daily_cap?(ann), described_class.over_daily_cap?(bob) ]).to eq([ true, false ])

    travel 24.hours + 1.second
    expect(described_class.over_daily_cap?(ann)).to be(false)

    described_class.issue!(bob)
    expect(described_class.where(account_id: ann.id)).to be_empty
  end

  it "says the account is gone, not that the code is wrong, once a deletion has committed" do
    _row, code = described_class.issue!(ann)
    AccountDeletion.run!(Account.find(ann.id))

    expect { described_class.right?(ann, code) }.to raise_error(Account::Gone)
    expect(described_class.where(account_id: ann.id)).to be_empty
  end

  it "is not made for an account that has gone, and the database says why" do
    stale = Account.find(ann.id)
    AccountDeletion.run!(ann)

    expect { described_class.issue!(stale) }.to raise_error(ActiveRecord::InvalidForeignKey)
  end

  describe "wrong tries made at the same moment" do
    # Real connections, so the transactions must be real ones.
    self.use_transactional_tests = false

    after { [ described_class, Account ].each(&:delete_all) }

    it "never pass the day's limit, with 4 threads guessing at once" do
      _row, code = described_class.issue!(ann)
      account = Account.find(ann.id)
      guess = wrong(code)
      # Holds each guess between the count and the wrong try it adds, so that guesses not made one at a time would all pass.
      allow(described_class).to receive(:spent?).and_wrap_original { |original, asked| original.call(asked).tap { sleep 0.02 } }

      threads = Array.new(4) { Thread.new { ActiveRecord::Base.connection_pool.with_connection { Array.new(5) { described_class.right?(account, guess) } } } }
      results = threads.flat_map(&:value)

      expect(results).to eq([ false ] * 20)
      expect(described_class.where(account_id: ann.id).sum(:failed_attempts)).to eq(described_class::WRONG_TRIES_PER_DAY)
      expect(described_class.right?(account, code)).to be(false)
    end
  end
end

require "rails_helper"

# How a deletion code reaches the person: mailed to the account's address, or, on a server with no mail, written to the
# log beside the account's number and no address (docs/behavior/access.md, "Deleting an account").
RSpec.describe DeletionCodeDelivery do
  let(:ann) { make_account(email: "ann@example.org") }

  # Everything the app and the mailer log while the block runs, at debug level, with the mailer's own log off as
  # production sets it: it prints whole messages.
  def logged
    io = StringIO.new
    logger = ActiveSupport::Logger.new(io)
    logger.level = Logger::DEBUG
    mail, ActionMailer::Base.logger = ActionMailer::Base.logger, nil
    Rails.logger.broadcast_to(logger)
    yield
    io.string
  ensure
    Rails.logger.stop_broadcasting_to(logger)
    ActionMailer::Base.logger = mail
  end

  def code_in(message) = message.text_part.body.to_s[/\b\d{8}\b/]

  it "mails only the account's address a code that works" do
    text = with_mail_on { logged { described_class.call(ann) } }

    expect(ActionMailer::Base.deliveries.size).to eq(1)
    message = ActionMailer::Base.deliveries.last
    expect([ message.to, message.cc, message.bcc ]).to eq([ [ "ann@example.org" ], nil, nil ])
    expect(DeletionCode.right?(ann, code_in(message))).to be(true)
    expect(text).not_to include(code_in(message), "ann@example.org")
  end

  it "with no mail server writes the account's number and the code to the log, and no address" do
    text = logged { described_class.call(ann) }

    expect(ActionMailer::Base.deliveries).to be_empty
    code = text[/code for account #{ann.id}: (\d{8})/, 1]
    expect(DeletionCode.right?(ann, code)).to be(true)
    expect(text).not_to include("ann@example.org")
  end

  it "logs the class alone when the mail server fails, and raises nothing" do
    allow(DeletionCodeMailer).to receive(:code).and_raise(Net::SMTPFatalError.new("550 ann@example.org refused"))

    text = with_mail_on { logged { described_class.call(ann) } }

    expect(text).to include("Deletion code mail delivery failed: Net::SMTPFatalError")
    expect(text).not_to include("ann@example.org")
    expect(DeletionCode.live?(ann)).to be(true) # it expires by itself
  end

  it "lets a deleted account's error through, so its request is answered as signed out" do
    stale = Account.find(ann.id)
    AccountDeletion.run!(ann)

    expect { described_class.call(stale) }.to raise_error(ActiveRecord::InvalidForeignKey)
  end
end

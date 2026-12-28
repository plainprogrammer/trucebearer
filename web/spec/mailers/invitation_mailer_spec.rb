require "rails_helper"

RSpec.describe InvitationMailer do
  around { |example| with_mail_on(host: "play.example.org") { example.run } }

  let(:admin) { make_account(email: "admin@example.org", admin: true) }
  let(:invitation) { Invitation.make!(sent_by: admin, email: "bob@example.org") }

  before { ActionMailer::Base.deliveries.clear }

  it "emails the link from TRUCEBEARER_HOST, in both parts, naming no inviter" do
    row, token = invitation

    expect(InvitationDelivery.call(row, token)).to be(true)

    mail = ActionMailer::Base.deliveries.last
    expect(mail.to).to eq([ "bob@example.org" ])
    expect(mail.subject).to eq("Your invitation to host on Trucebearer")
    [ mail.text_part.decoded, mail.html_part.decoded ].each do |part|
      expect(part).to include("You are invited to host games on Trucebearer at play.example.org. Open this link to accept. It works once and expires in 14 days:")
      expect(part).to include("https://play.example.org/invitation?token=#{token}")
      expect(part).to include("If you weren").and include("expecting this, ignore it.")
      expect(part).not_to include("admin@example.org")
    end
  end

  it "answers false and logs only the failure's class when the mail server raises" do
    row, token = invitation
    message = instance_double(ActionMailer::MessageDelivery)
    allow(message).to receive(:deliver_now).and_raise(Errno::ECONNREFUSED, "bob@example.org #{token}")
    allow(InvitationMailer).to receive(:invite).and_return(message)
    expect(Rails.logger).to receive(:error).with("Invitation mail delivery failed: Errno::ECONNREFUSED")

    expect(InvitationDelivery.call(row, token)).to be(false)
  end
end

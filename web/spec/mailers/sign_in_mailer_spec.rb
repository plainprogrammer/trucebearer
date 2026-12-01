require "rails_helper"

# The sign-in email: a link, a code, how long it lasts, and what to do if it was not asked for (spec 042 D4, AC-1.9).
RSpec.describe SignInMailer, type: :mailer do
  let(:mail) { SignInMailer.link("ann@example.org", "https://play.example.org/sign-in/link?token=abc%2B", "01234567") }

  it "is addressed to the person, from the configured address, with a plain subject" do
    with_env("TRUCEBEARER_MAIL_FROM" => "Trucebearer <play@example.org>") do
      expect(mail.to).to eq([ "ann@example.org" ])
      expect(mail.from).to eq([ "play@example.org" ])
      expect(mail.subject).to eq("Your Trucebearer sign-in link")
    end
  end

  it "has a plain text part and an HTML part, each with the link, the code, 15 minutes and one use" do
    expect(mail.parts.map(&:mime_type)).to contain_exactly("text/plain", "text/html")

    [ mail.text_part.body.to_s, mail.html_part.body.to_s ].each do |body|
      expect(body).to include("https://play.example.org/sign-in/link?token=abc%2B")
      expect(body).to include("01234567")
      expect(body).to include("15 minutes")
      expect(body.downcase).to include("once")
      expect(body.downcase).to include("ignore")
    end
  end
end

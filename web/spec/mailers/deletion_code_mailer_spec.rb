require "rails_helper"

# The mail that carries a deletion code (docs/behavior/access.md, "Deleting an account").
RSpec.describe DeletionCodeMailer do
  let(:message) { described_class.code("ann@example.org", "01234567") }
  let(:parts) { [ message.text_part, message.html_part ].map { |part| part.body.to_s } }

  it "carries the code, what it does and how long it lasts, in both parts" do
    expect(message.subject).to eq("Your code to delete your Trucebearer account")
    expect(parts).to all(include("01234567", "deletes your account", "15 minutes", "works once"))
  end

  # A link opened by a mail scanner must be able to do nothing, and someone else's phone must not be a tap away.
  it "has no link" do
    expect(parts.join).not_to match(%r{https?://|href=})
  end

  it "says what to do for a person who did not ask, who has someone else signed in to their account" do
    expect(parts.map { |part| CGI.unescapeHTML(part) }).to all(include("did not ask", "Sign out of other devices"))
  end
end

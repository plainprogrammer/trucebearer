require "rails_helper"

RSpec.describe Invitation do
  let(:admin) { make_account(email: "admin@example.org", admin: true) }

  it "stores a digest and never the token" do
    row, token = Invitation.make!(sent_by: admin)

    expect(row.attributes.values.map(&:to_s)).not_to include(token)
    expect(row.token_digest).to eq(Token.digest(token))
  end

  it "accepts once" do
    row, = Invitation.make!(sent_by: admin)

    expect(row.accept!(make_account(email: "a@example.org"))).to eq(:accepted)
    expect(row.accept!(make_account(email: "b@example.org"))).to eq(:used)
  end
end

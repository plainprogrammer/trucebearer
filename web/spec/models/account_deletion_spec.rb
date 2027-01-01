require "rails_helper"

# Deleting an account (docs/behavior/access.md, "Deleting an account"): the person goes and no game does.
RSpec.describe AccountDeletion do
  let(:ann) { make_account(email: "ann@example.org") }

  it "deletes an account that hosts nothing" do
    described_class.run!(ann)

    expect(Account.where(id: ann.id)).to be_empty
  end

  it "refuses a running game with no choice, and changes nothing" do
    game = Game.start!(host: ann, power: "england").game

    expect { described_class.run!(ann) }.to raise_error(AccountDeletion::Refused) { |error| expect(error.reason).to eq(:choices) }
    expect(Account.where(id: ann.id)).to exist
    expect(game.reload.host_account_id).to eq(ann.id)
  end
end

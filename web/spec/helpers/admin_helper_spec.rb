require "rails_helper"

# What the admin's invitation list says of one invitation (docs/behavior/admin.md, "The admin area").
RSpec.describe AdminHelper, type: :helper do
  # A list loads its invitations before the accounts they name, so an account can be deleted between the two.
  it "names a deleted account for one that used an invitation and went while the list was read" do
    invitation = Invitation.new(redeemed_at: Time.utc(2026, 12, 1), redeemed_by_id: 0)

    expect(helper.invitation_state_line(invitation)).to include("by a deleted account.")
  end
end

# A used invitation outlives the admin who sent it, with no sender (docs/behavior/access.md, "Deleting an account").
class MakeInvitationSenderOptional < ActiveRecord::Migration[8.1]
  def up
    change_column_null :invitations, :sent_by_id, true
  end

  # Only a used invitation can be without a sender, and it is removed 30 days after use anyway.
  def down
    execute "DELETE FROM invitations WHERE sent_by_id IS NULL"
    change_column_null :invitations, :sent_by_id, false
  end
end

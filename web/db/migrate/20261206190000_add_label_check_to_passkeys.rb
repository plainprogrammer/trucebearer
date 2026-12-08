# A passkey's label is the owner's name for it or the default "Added <date>": never empty and never over 40 characters.
class AddLabelCheckToPasskeys < ActiveRecord::Migration[8.1]
  def change
    add_check_constraint :passkeys, "length(label) BETWEEN 1 AND 40", name: "passkeys_label_is_1_to_40"
  end
end

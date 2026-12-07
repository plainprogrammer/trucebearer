require "rails_helper"

# Pull request media: the account's passkey list with named passkeys, the removal confirmation, and a rename.
# Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media).
RSpec.describe "Pull request media: naming passkeys", type: :system, media: true do
  include ActiveSupport::Testing::TimeHelpers
  include_context "with the default table zone"

  let(:account) { make_account }

  before do
    travel_to(Time.utc(2026, 11, 20, 12)) { account.passkeys.create!(external_id: "one", public_key: "key", label: "Work laptop", last_used_at: Time.utc(2026, 12, 4, 9)) }
    travel_to(Time.utc(2026, 11, 30, 12)) { account.passkeys.create!(external_id: "two", public_key: "key", label: "iPhone", last_used_at: Time.utc(2026, 12, 5, 9)) }
    travel_to(Time.utc(2026, 11, 30, 18)) { account.passkeys.create!(external_id: "three", public_key: "key") }
  end

  it "captures the list with named passkeys, the removal confirmation and a rename" do
    sign_in_browser(account)
    with_viewport(360, 740) do
      visit "/account"
      expect(page).to have_text("Work laptop. Added 20 Nov 2026")
      media.screenshot("passkey-list-named")
      media.frame("rename")

      find("a[aria-label='Rename the passkey: Added 30 Nov 2026']").click
      fill_in "Name", with: "YubiKey"
      media.frame("rename")
      click_button "Save name"
      expect(page).to have_text("YubiKey. Added 30 Nov 2026")
      media.frame("rename")
      media.frame("rename")
      media.finish("rename")

      find("a[aria-label='Remove the passkey: Work laptop']").click
      expect(page).to have_css(".confirm__body", text: "Work laptop. Added 20 Nov 2026")
      media.screenshot("passkey-remove-confirmation")
    end
  end
end

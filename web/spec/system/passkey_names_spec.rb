require "rails_helper"

# Naming and renaming passkeys at phone width: the flow, the tap targets, and long names that must not push the page sideways.
RSpec.describe "Passkey names at phone width", type: :system do
  let(:account) { make_account }
  let!(:passkey) { account.passkeys.create!(external_id: "one", public_key: "key", last_used_at: Time.utc(2026, 12, 1)) }

  def sideways_scroll
    evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
  end

  def expect_no_sideways_scroll(label)
    widths = sideways_scroll
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways"
  end

  it "renames a passkey from the account page and shows the name in the list and the removal confirmation" do
    sign_in_browser(account)
    with_viewport(360) do
      visit "/account"
      find("a[aria-label='Rename the passkey: #{passkey.reload.label}']").click
      expect(page).to have_css("h1", text: "Rename this passkey")
      fill_in "Name", with: "Work laptop"
      click_button "Save name"

      expect(page).to have_css("h1", text: "Your account")
      expect(page).to have_text("Work laptop. Added")
      find("a[aria-label='Remove the passkey: Work laptop']").click
      expect(page).to have_css(".confirm__body", text: "Work laptop. Added")
    end
  end

  it "keeps Rename and Remove at least 44 pixels tall and wide" do
    sign_in_browser(account)
    with_viewport(360) do
      visit "/account"
      sizes = evaluate_script(<<~JS)
        Array.from(document.querySelectorAll("section[aria-labelledby=passkeys-heading] a")).map((el) => {
          const r = el.getBoundingClientRect();
          return { name: el.textContent.trim(), width: r.width, height: r.height };
        })
      JS
      expect(sizes.map { |size| size["name"] }).to include("Rename", "Remove")
      # 0.5 pixel of tolerance for sub-pixel rounding, as the other screen specs allow.
      small = sizes.select { |size| size["width"] < 43.5 || size["height"] < 43.5 }
      expect(small).to be_empty
    end
  end

  [ "W" * 40, "m" * 40, "a" * 40, "ä" * 40 ].each do |long|
    it "does not scroll sideways with the unbroken name #{long[0]} x 40 on the account page, the rename page and the removal confirmation" do
      passkey.update!(label: long)
      sign_in_browser(account)
      with_viewport(360) do
        visit "/account"
        expect(page).to have_text(long)
        expect_no_sideways_scroll("account page")

        visit "/account/passkeys/#{passkey.id}/rename"
        expect(page).to have_field("Name", with: long)
        expect_no_sideways_scroll("rename page")

        visit "/account/passkeys/#{passkey.id}/remove"
        expect(page).to have_css(".confirm__body", text: long)
        expect_no_sideways_scroll("removal confirmation")
      end
    end
  end
end

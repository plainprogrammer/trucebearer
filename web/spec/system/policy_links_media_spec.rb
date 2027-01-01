require "rails_helper"

# Pull request media: the pages that link an operator's privacy policy and terms. Tagged media: true, so it runs only with MEDIA=1.
RSpec.describe "Pull request media: the operator's policy links", type: :system, media: true do
  around do |example|
    with_env("TRUCEBEARER_PRIVACY_URL" => "https://example.org/privacy", "TRUCEBEARER_TERMS_URL" => "https://example.org/terms") { example.run }
  end

  it "captures sign-in, the emailed link's page, Pick a power and About" do
    _row, token, _code = SignInLink.issue!("ann@example.org", with_code: false)
    join_code = Game.start!(power: "england", name: nil, host: host_account).game.join_code

    with_viewport(360, 740) do
      visit "/sign-in"
      expect(page).to have_content("By signing in you agree")
      media.screenshot("sign-in")

      visit "/sign-in/link?token=#{ERB::Util.url_encode(token)}"
      expect(page).to have_content("By signing in you agree")
      media.screenshot("sign-in-link")

      visit "/join/#{join_code}"
      expect(page).to have_content("By joining you agree")
      media.screenshot("pick-a-power")
    end

    with_viewport(360, 2100) do # tall, so the screenshot shows the whole page
      visit "/about"
      expect(page).to have_css("section[aria-labelledby=about-operator] a.list__row", count: 2)
      media.screenshot("about")
    end
  end
end

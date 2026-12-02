require "rails_helper"

# Pull request media for the native-header change: the same pages as a browser sees them and as the native shell sees them, and the
# home page's sign-in and account button. Tagged media: true, so it runs only with MEDIA=1
# (bin/pr-media --only spec/system/native_header_media_spec.rb <number>); a normal run and CI skip it.
RSpec.describe "Pull request media: the native shell's pages", type: :system, media: true do
  around { |example| with_passphrase { example.run } }

  it "captures the home page and a game page as a browser and as the native shell see them" do
    with_viewport(360, 640) do
      visit "/"
      media.screenshot("home-browser")
      with_user_agent(NativeAgents::IOS.sub("17_2", "18_0")) { visit "/"; media.screenshot("home-native-signed-out") }
    end

    sign_in_browser(host_account)
    with_viewport(360, 640) do
      visit "/"
      media.screenshot("home-browser-signed-in")
      with_user_agent(NativeAgents::ANDROID) { visit "/"; media.screenshot("home-native-signed-in") }

      visit "/games/new"
      fill_in "Passphrase", with: Passphrases::PASSPHRASE
      click_button "England"
      expect(page).to have_css("h1", text: "Your game")
      id = Game.order(:id).last.public_id

      visit "/games/#{id}"
      media.screenshot("game-browser")
      with_user_agent(NativeAgents::ANDROID) { visit "/games/#{id}"; media.screenshot("game-native") }
    end
  end
end

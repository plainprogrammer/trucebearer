require "rails_helper"

# Pull request media for the native start page without its own Account / Sign in row: the page as the native shell sees it signed
# out and signed in, and the signed-out browser's, whose header keeps the link. Tagged media: true, so it runs only with MEDIA=1
# (bin/pr-media --only spec/system/native_home_media_spec.rb <number>); a normal run and CI skip it.
RSpec.describe "Pull request media: the native start page", type: :system, media: true do
  around { |example| with_passphrase { example.run } }

  it "captures the start page as the native shell sees it, signed out and signed in, and as a browser sees it" do
    with_viewport(360, 640) do
      with_user_agent(NativeAgents::IOS) do
        visit "/"
        expect(page).to have_link("Join a game")
        expect(page).to have_no_link("Sign in", exact: true)
        media.screenshot("start-native-signed-out")
      end
      visit "/"
      expect(page).to have_css("header a", text: "Sign in")
      media.screenshot("start-browser-signed-out")
    end

    sign_in_browser(host_account)
    with_viewport(360, 640) do
      with_user_agent(NativeAgents::IOS) do
        visit "/"
        expect(page).to have_link("Create a game")
        expect(page).to have_no_link("Account")
        media.screenshot("start-native-signed-in")
      end
    end
  end
end

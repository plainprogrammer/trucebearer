require "rails_helper"

# Pull request media for the passkey offer in a native shell: the sign-in page in an iOS shell on an instance that names no app (a
# sentence in place of the passkey button) and where it names one (the button), the same page in a browser, and the add-a-passkey and
# account pages in the shell on an instance that names no app. Tagged media: true, so it runs only with MEDIA=1
# (bin/pr-media --only spec/system/native_passkey_offer_media_spec.rb <number>); a normal run and CI skip it. The expectations only
# make sure each picture shows the state it is named for.
RSpec.describe "Pull request media: the passkey offer in a native shell", type: :system, media: true do
  include SignInEnv

  let(:sentence) { "Passkeys work in your browser on this server, not in this app." }

  it "captures the sentence in place of the passkey control, and the control where an app is named" do
    with_viewport(360, 640) do
      with_env({}) do
        with_user_agent(NativeAgents::IOS) do
          visit "/sign-in"
          expect(page).to have_content(sentence)
          media.screenshot("sign-in-shell-no-app")
        end
      end

      with_env({ "TRUCEBEARER_IOS_APP_ID" => "ABCDE12345.app.trucebearer.ios" }) do
        with_user_agent(NativeAgents::IOS) do
          visit "/sign-in"
          expect(page).to have_css("[data-controller~=passkey]")
          expect(page).to have_no_content(sentence)
          media.screenshot("sign-in-shell-named-app")
        end
      end

      visit "/sign-in"
      expect(page).to have_css("[data-controller~=passkey]")
      media.screenshot("sign-in-browser")
    end

    sign_in_browser(host_account)
    with_viewport(360, 640) do
      with_env({}) do
        with_user_agent(NativeAgents::IOS) do
          visit "/account/passkeys/new"
          expect(page).to have_css("h1", text: "Add a passkey")
          expect(page).to have_content(sentence)
          media.screenshot("add-passkey-shell-no-app")

          visit "/account"
          expect(page).to have_css("h1", text: "Your account")
          media.screenshot("account-shell-no-app")
        end
      end
    end
  end
end

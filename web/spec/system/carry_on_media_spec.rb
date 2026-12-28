require "rails_helper"

# Pull request media for the words that tell a player how to get their seat where they are. Tagged media: true, so it runs only
# with MEDIA=1 (bin/pr-media); a normal run and CI skip it.
RSpec.describe "Pull request media: carrying on in another browser or app", type: :system, media: true do
  def scroll_to(script) = page.execute_script("#{script}.scrollIntoView({block: 'center'})")

  it "captures the home page, the join page, the claim offer, the host's note and the two sign-in pages" do
    ActionMailer::Base.deliveries.clear
    game = Game.start!(host: host_account, power: "england").game

    using_session(:player) do
      with_viewport(390, 844) do
        visit "/"
        expect(page).to have_text("claim it there")
        media.screenshot("home")

        visit "/join/#{game.join_code}"
        expect(page).to have_text("Don't join again here.")
        media.screenshot("join")

        click_button "France"
        expect(page).to have_css("section.callout", text: "on your Home Screen")
        scroll_to("document.querySelector('section.callout')")
        media.screenshot("seat-callout")
      end
    end

    using_session(:host) do
      with_viewport(390, 844) do
        sign_in_browser(host_account)
        visit "/games/#{game.public_id}/host"
        expect(page).to have_text("Your seat isn't open here.")
        scroll_to("Array.from(document.querySelectorAll('p')).find((p) => p.textContent.includes('open here'))")
        media.screenshot("host-note")
      end
    end

    path = nil
    using_session(:asking) do
      with_viewport(390, 844) do
        visit "/sign-in"
        fill_in "Email address", with: "ann@example.org"
        with_mail_on do
          click_button "Email me a link"
          expect(page).to have_content("Check your email")
        end
        expect(page).to have_text("so type the code to sign in here")
        media.screenshot("check-email")
        path = ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/sign-in/link\?\S+}]
      end
    end

    using_session(:elsewhere) do
      with_viewport(390, 844) do
        visit path
        expect(page).to have_css(".banner--warning")
        media.screenshot("link-warning")
      end
    end
  end
end

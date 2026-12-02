require "rails_helper"

# Issue #193: one phone-width picture of a pressed button. Desktop Chrome can't show touch :active, so the mouse is held down on the
# button, which sets :active the same way. The real check is on an iPhone (README, "Checking the style guide on a phone").
# Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media --only spec/system/touch_press_media_spec.rb <number>).
RSpec.describe "Pull request media: a pressed button", type: :system, media: true do
  it "captures a primary button held down" do
    with_viewport(360, 640) do
      visit "/styleguide"
      button = find("section[data-component=button] .button:not(.button--secondary):not(.button--danger)", match: :first)
      execute_script("arguments[0].scrollIntoView({ block: 'center' })", button)

      actions = page.driver.browser.action
      actions.move_to(button.native).click_and_hold.perform
      expect(button.native.css_value("box-shadow")).not_to eq("none") # the pressed ring is drawn
      media.screenshot("pressed-button")
    ensure
      page.driver.browser.action.release.perform
    end
  end
end

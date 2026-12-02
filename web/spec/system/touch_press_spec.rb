require "rails_helper"

# The pressed look and the long press on a phone (docs/design-system.md, "Touch"). Mobile Safari applies :active on touch only when
# the page has a touchstart listener, so the app registers one that does nothing. Desktop Chrome cannot show the iOS behavior itself;
# this pins that the listener is there and passive, and the stylesheet spec pins the rules. The real check is on an iPhone (README).
RSpec.describe "Touch press", type: :system do
  # Asks Chrome which listeners the document has, as the DevTools Event Listeners pane does.
  def document_listeners
    browser = page.driver.browser
    document = browser.execute_cdp("Runtime.evaluate", expression: "document")["result"]["objectId"]
    browser.execute_cdp("DOMDebugger.getEventListeners", objectId: document)["listeners"]
  end

  before { visit "/styleguide" }

  it "registers a passive touchstart listener on the document, so :active applies on touch and scrolling is never delayed" do
    touchstart = document_listeners.select { |listener| listener["type"] == "touchstart" }

    expect(touchstart).not_to be_empty
    expect(touchstart.map { |listener| listener["passive"] }).to all(be(true))
  end

  it "stops a long press from selecting a button's label, and leaves a text field selectable" do
    user_select = ->(selector) { evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).userSelect") }

    expect(user_select.call(".button")).to eq("none")
    expect(user_select.call("input.control")).not_to eq("none")
  end
end

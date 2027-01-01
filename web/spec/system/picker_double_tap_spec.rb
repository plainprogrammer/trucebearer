require "rails_helper"
require_relative "../support/rules_helpers"

# A picker step takes no tap for a moment after it is drawn, so the second tap of a double tap chooses nothing
# (docs/behavior/orders.md, "Order pickers"). Every click here but "Back" is a click at a place on the screen: the driver retries a
# click on an element until it lands, which would sit the wait out.
RSpec.describe "A double tap on the order pickers", type: :system do
  include RulesHelpers

  let(:started) do
    Game.start!(host: host_account, power: "england").tap do |started|
      started.game.current_phase.update_columns(position: rules_position(units: [
        [ :england, :army, :lvp ], [ :england, :fleet, :edi ], [ :england, :fleet, :lon ], [ :england, :army, :yor ], [ :england, :fleet, :mao ] ]))
    end
  end

  def saved = started.game.seats.find_by(power: "england").orders_for(started.game.current_phase.reload)

  def open_screen
    visit "/games/#{started.game.public_id}/phases/1/orders"
    expect(page).to have_css(".unit-row", count: 5)
  end

  def centre_of(element)
    evaluate_script("(() => { const r = arguments[0].getBoundingClientRect(); return [ r.x + r.width / 2, r.y + r.height / 2 ] })()", element).map(&:round)
  end

  def pointer(x, y) = page.driver.browser.action(duration: 0).move_to_location(x, y)

  def on_first_screen = expect(page).to(have_css("h1", exact_text: "What should it do?"))

  # Long enough for the wait to end and for anything a tap chose to have been saved and drawn.
  def settle = sleep(0.6)

  before { visit "/games/#{started.game.public_id}/seat-link?token=#{started.seat_token}" }

  it "saves nothing and opens nothing on a double tap of any unit row" do
    with_viewport(390, 844) do
      5.times do |index|
        open_screen
        x, y = centre_of(all(".unit-row")[index])
        pointer(x, y).click.pause(duration: 0.1).click.perform
        on_first_screen
        settle
        on_first_screen
        expect(saved).to be_empty, "row #{index + 1}"
      end
    end
  end

  # The control of the example above: without the wait the second click does choose.
  it "chooses something on the same two clicks with no wait" do
    with_viewport(390, 844) do
      chose = (0...5).select do |index|
        open_screen
        execute_script("const style = document.createElement('style'); style.textContent = '.picker { animation: none !important }'; document.head.appendChild(style)")
        x, y = centre_of(all(".unit-row")[index])
        pointer(x, y).click.perform
        on_first_screen
        pointer(x, y).click.perform
        settle
        !saved.empty? || find("h1").text != "What should it do?"
      end

      expect(chose).not_to be_empty
    end
  end

  # Opens a unit's first screen and holds its wait where it starts.
  def open_held_unit
    open_screen
    execute_script("document.addEventListener('animationstart', (e) => e.target.getAnimations().forEach((a) => a.pause()), true)")
    find(".unit-row__unit", text: "Army in Yorkshire").click
    on_first_screen
    expect(page).to have_css(".picker")
  end

  it "takes no tap until the wait is over, and then the same tap works" do
    with_viewport(390, 844) do
      open_held_unit
      # The example of the double tap clicks twice within a tenth of a second, so the length is pinned here.
      expect(evaluate_script("document.querySelector('.picker').getAnimations()[0].effect.getTiming().duration")).to eq(400)
      x, y = centre_of(find_button("Hold"))
      pointer(x, y).click.perform
      settle
      on_first_screen
      expect(saved).to be_empty

      execute_script("document.querySelector('.picker').getAnimations().forEach((a) => a.finish())")
      pointer(x, y).click.perform
      expect(page).to have_css("h1", exact_text: "Your orders")
      expect(saved.keys).to eq([ "yor" ])
    end
  end

  it "leaves Back free during the wait" do
    with_viewport(390, 844) do
      open_held_unit
      x, y = centre_of(find_link("Back"))
      pointer(x, y).click.perform

      expect(page).to have_css("h1", exact_text: "Your orders")
    end
  end
end

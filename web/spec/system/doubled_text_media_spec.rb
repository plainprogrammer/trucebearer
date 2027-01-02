require "rails_helper"

# Pictures of the header, the phase header and "Who has submitted" with the text doubled (web/README.md, "Pull request media").
RSpec.describe "Large text pictures", type: :system, media: true do
  let(:started) { Game.start!(host: host_account, power: "england") }
  let(:game) { started.game }

  def shoot(name, path)
    visit path
    expect(page).to have_css("main")
    execute_script(<<~JS)
      document.documentElement.style.setProperty("--font-sans", 'Verdana, "DejaVu Sans", sans-serif')
      document.documentElement.style.fontSize = "200%"
    JS
    media.screenshot(name)
  end

  it "shoots the seat and host pages" do
    game.take_seat!("germany").first.save_orders!(game.current_phase, {}, submit: true)

    # Tall enough to hold the phase header and the seven rows in one picture.
    with_viewport(360, 2000) do
      visit "/games/#{game.public_id}/seat-link?token=#{started.seat_token}"
      shoot("large-text-seat", "/games/#{game.public_id}")
      sign_in_browser(host_account)
      shoot("large-text-host", "/games/#{game.public_id}/host")
    end
  end
end

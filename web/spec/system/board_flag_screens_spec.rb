require "rails_helper"

# The seat page's board check and the host's flag banners at 360 pixels, with no sideways scroll, controls of at least 44
# pixels, the note field reached by its label, and the keyboard order note then button.
RSpec.describe "The board flag screens", type: :system do
  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }
  let!(:england) { game.take_seat!("england") }

  def measure(label, width = 360)
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at #{width}"
    small = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(a:not(p a), button, select, input:not([type=hidden]))")).filter((el) => {
        const r = el.getBoundingClientRect(); return r.width > 0 && (r.width < 43.5 || r.height < 43.5);
      }).map((el) => el.className || el.tagName)
    JS
    expect(small).to be_empty, "#{label}: controls under 44 by 44: #{small.join(', ')}"
  end

  [ 320, 390 ].each do |width|
    it "folds the board check behind a summary of at least 44 pixels that unfolds it, at #{width}" do
      with_viewport(width) do
        visit "/games/#{id}/seat-link?token=#{france.last}"
        visit "/games/#{id}"
        expect(page).to have_css(".board-check summary h2", text: "Check the board")
        expect(page).to have_no_field("What looks wrong? (optional)")
        height = evaluate_script("document.querySelector('.board-check summary').getBoundingClientRect().height")
        expect(height).to be >= 43.5
        # The browser's own marker says that it folds, and the heading stays on its line.
        expect(evaluate_script("getComputedStyle(document.querySelector('.board-check summary')).display")).to eq("list-item")
        expect(height).to be < 66

        unfold_board_check

        expect(page).to have_field("What looks wrong? (optional)")
        measure("the unfolded board check", width)
      end
    end
  end

  it "shows France the list and the form, then each state of its flag, and the host one banner and then two" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}"
      expect(page).to have_css("section.board-check h2", text: "Check the board")
      unfold_board_check
      expect(page).to have_css(".board-check .unit-row--static", count: 3)
      expect(page).to have_field("What looks wrong? (optional)")
      measure("the seat page with the form")

      # Keyboard order: the note field, then the button.
      find_field("What looks wrong? (optional)").send_keys("My fleet is in Gascony")
      focused = evaluate_script("document.activeElement.name")
      expect(focused).to eq("flag[note]")
      find_field("What looks wrong? (optional)").send_keys(:tab)
      expect(evaluate_script("document.activeElement.textContent.trim()")).to eq("This doesn't match the table")

      click_button "This doesn't match the table"
      expect(page).to have_css(".banner--info", text: "You told the host at")
      expect(page).to have_text('Your note: "My fleet is in Gascony"')
      expect(page).to have_no_button("This doesn't match the table")
      measure("the seat page with an open flag")
    end

    Capybara.using_session(:host) do
      with_viewport(360) do
        sign_in_as_host(started)
        visit "/games/#{id}/host"
        expect(page).to have_css(".drift-flag", count: 1)
        expect(page).to have_css(".drift-flag .banner--warning", text: "France says the board doesn't match the table")
        measure("the host page with one banner")
      end
    end

    Capybara.using_session(:england) do
      with_viewport(360) do
        visit "/games/#{id}/seat-link?token=#{england.last}"
        visit "/games/#{id}"
        unfold_board_check
        click_button "This doesn't match the table"
        expect(page).to have_css(".banner--info", text: "You told the host at")
      end
    end

    Capybara.using_session(:host) do
      with_viewport(360) do
        visit "/games/#{id}/host"
        expect(page).to have_css(".drift-flag", count: 2)
        measure("the host page with two banners")

        within(first(".drift-flag")) { click_button "Dismiss" }
        expect(page).to have_css(".banner--info", text: "Dismissed England's flag. The board is unchanged.")
        expect(page).to have_css(".drift-flag", count: 1)
      end
    end

    with_viewport(360) do
      visit "/games/#{id}"
      expect(page).to have_text("You told the host at") # France is still open
    end

    Capybara.using_session(:england) do
      with_viewport(360) do
        visit "/games/#{id}"
        expect(page).to have_text("The host looked at your flag at")
        expect(page).to have_button("This doesn't match the table")
        measure("the seat page with a dismissed flag")
      end
    end
  end

  it "shows France that the host changed the board after the host fixes it in the editor" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}"
      unfold_board_check
      click_button "This doesn't match the table"
      # The click returns before the form's response; the host's page is opened only once the flag is saved.
      expect(page).to have_css(".banner--info", text: "You told the host at")
    end

    Capybara.using_session(:host) do
      with_viewport(360) do
        sign_in_as_host(started)
        visit "/games/#{id}/host"
        within(".drift-flag") { click_on "Edit the board" }
        click_on "Add a unit"
        select "France", from: "Power"
        select "Burgundy (BUR)", from: "Province"
        click_button "Add unit"
        expect(page).to have_css(".banner--info", text: "Saved.")
        visit "/games/#{id}/host"
        expect(page).to have_no_css(".drift-flag")
      end
    end

    with_viewport(360) do
      visit "/games/#{id}"
      expect(page).to have_css(".banner--info", text: "The host changed the board at")
      expect(page).to have_css(".board-check .unit-row--static", text: "Army in Burgundy (BUR)")
      measure("the seat page after the host changed the board")
    end
  end
end

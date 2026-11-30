require "rails_helper"

# Spec 121 Story 5: a game's optional name, from the create form to the card and the host page, at 360 pixels.
# SCREENSHOTS=<dir> also writes the screenshots of AC-5.4.
RSpec.describe "Naming a game", type: :system do
  around do |example|
    original = ENV["TRUCEBEARER_PASSPHRASE"]
    ENV["TRUCEBEARER_PASSPHRASE"] = "open sesame"
    example.run
  ensure
    ENV["TRUCEBEARER_PASSPHRASE"] = original
  end

  WIDE_NAME = ("W" * 40).freeze

  def screenshot(name)
    dir = ENV["SCREENSHOTS"]
    page.save_screenshot(File.join(dir, "#{name}.png")) if dir
  end

  def no_sideways_scroll
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"]
  end

  # The element's box sits inside its container's and the viewport's.
  def inside(selector, container_selector)
    evaluate_script(<<~JS)
      (() => {
        const el = document.querySelector(#{selector.to_json}).getBoundingClientRect();
        const box = document.querySelector(#{container_selector.to_json}).getBoundingClientRect();
        return el.left >= box.left - 0.5 && el.right <= box.right + 0.5 && el.right <= document.documentElement.clientWidth + 0.5;
      })()
    JS
  end

  def create_game(name:, power: "England")
    visit "/games/new"
    fill_in "Passphrase", with: "open sesame"
    fill_in "Game name (optional)", with: name if name
    click_button power
  end

  it "shows a host's name on the host page and on a player's card, and the date for a game with none (AC-5.1)" do
    with_viewport(360) do
      create_game(name: "Friday group")
      expect(page).to have_css("h1", text: "Your game")
      expect(page).to have_css("p[data-game-name] strong", text: "Friday group")
      expect(page).to have_css("p[data-game-started]", text: "Started")
      join_code = find(".join-code").text.delete(" ")
      screenshot("03-host-page-named")

      using_session(:player) do
        visit "/join"
        fill_in "Game code", with: join_code
        click_button "Join"
        click_button "France"
        expect(page).to have_css("h1", text: "You hold France")
        visit "/"
        expect(page).to have_css("a.game-card .game-card__title", text: "Friday group")
        expect(page).to have_css("a.game-card .game-card__note", text: "Started")
      end
    end

    using_session(:other) do
      with_viewport(360) do
        create_game(name: nil)
        expect(page).to have_no_css("p[data-game-name]")
        expect(page).to have_css("p[data-game-started]", text: "Started")
        visit "/"
        expect(page).to have_css("a.game-card .game-card__title", text: /\AStarted \d/)
        expect(page).to have_no_css("a.game-card .game-card__note", text: /\AStarted/)
      end
    end
  end

  it "keeps a 40-character name with no spaces inside the form, the card and the host page at 360 pixels (AC-5.2, AC-5.3)" do
    with_viewport(360) do
      visit "/games/new"
      field = find_field("Game name (optional)")
      expect(field).to match_css(":not([disabled])")
      field.click
      focused = evaluate_script("document.activeElement.id")
      expect(focused).to eq(field[:id])
      expect(evaluate_script("getComputedStyle(document.activeElement).outlineStyle")).not_to eq("none")
      expect(evaluate_script("document.getElementById(#{field[:id].to_json}).getBoundingClientRect().height")).to be >= 43.5
      expect(evaluate_script("document.querySelector('label[for=#{field[:id]}]').getBoundingClientRect().height")).to be > 0

      # A refused post puts the name back in the field, with the form's error.
      fill_in "Passphrase", with: "wrong"
      fill_in "Game name (optional)", with: WIDE_NAME
      click_button "England"
      expect(page).to have_text("That passphrase isn't right.")
      expect(find_field("Game name (optional)").value).to eq(WIDE_NAME)
      no_sideways_scroll
      screenshot("01-create-form-with-name")

      create_game(name: WIDE_NAME)
      expect(page).to have_css("p[data-game-name] strong", text: WIDE_NAME)
      no_sideways_scroll
      expect(inside("p[data-game-name]", "main")).to be(true)

      visit "/"
      expect(page).to have_css("a.game-card .game-card__title", text: WIDE_NAME)
      no_sideways_scroll
      expect(inside(".game-card__title", "a.game-card")).to be(true)
      height = evaluate_script("document.querySelector('a.game-card').getBoundingClientRect().height")
      expect(height).to be >= 43.5
      overlap = evaluate_script("Array.from(document.querySelectorAll('.game-card .phase-header')).filter((h) => { const b = h.querySelector('.power-badge'); return b && b.getBoundingClientRect().left < h.querySelector('.phase-header__title').getBoundingClientRect().right - 0.5; }).length")
      expect(overlap).to eq(0)
    end
  end

  it "writes the screenshots of the home page with a named and an unnamed card (AC-5.4)" do
    with_viewport(360) do
      create_game(name: "Friday group")
      using_session(:second) do
        create_game(name: nil, power: "Germany")
      end
      visit "/games/new" # the first browser keeps only its own game
      visit "/"
      expect(page).to have_css("a.game-card", count: 1)

      # One browser holding both games: the second game's host link is opened in the first browser.
      second = Game.order(:id).last
      visit "/games/#{second.public_id}/host-link?token=#{second_host_token(second)}"
      visit "/"
      expect(page).to have_css("a.game-card", count: 2)
      titles = all("a.game-card .game-card__title").map { |node| node.text }
      expect(titles).to include("Friday group").and include(/\AStarted \d/)
      no_sideways_scroll
      screenshot("02-home-named-and-unnamed")
    end
  end

  # The host link of a game, read from the page that shows it once: only the creating browser can see it, so the spec makes its own.
  def second_host_token(game)
    token = Token.generate
    game.update_columns(host_token_digest: Token.digest(token))
    token
  end
end

require "rails_helper"

# Deleting an account, by taps on a phone (docs/behavior/access.md, "Deleting an account").
RSpec.describe "Deleting my account on a phone", type: :system do
  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }
  let!(:game) do
    Game.start!(host: ann, power: "england", name: "Thursday table").game.tap { |started| started.take_seat!("france").first.claim_by(bob) }
  end

  def sideways = evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")

  # Doubles the text in a wide face, as a Linux or Android phone has, so the words are as wide here as there.
  def double_the_text
    execute_script(<<~JS)
      document.documentElement.style.setProperty("--font-sans", 'Verdana, "DejaVu Sans", sans-serif')
      document.documentElement.style.fontSize = "200%"
    JS
  end

  # What in the page's own block leaves the screen or is cut inside it.
  def past_the_edge
    evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".confirm, .confirm *"))
        .filter((el) => el.getBoundingClientRect().right > document.documentElement.clientWidth + 0.5 || el.getBoundingClientRect().left < -0.5)
        .map((el) => el.textContent.replace(/\\s+/g, " ").trim().slice(0, 60))
    JS
  end

  def heights(selector) = evaluate_script("Array.from(document.querySelectorAll('#{selector}')).map((el) => el.getBoundingClientRect().height)")

  # A code as the server would mail it. Any code that has not expired deletes.
  def a_code = DeletionCode.issue!(ann).last

  before { sign_in_browser(ann) }

  it "deletes by taps, and Back shows no account page" do
    with_viewport(360) do
      visit "/account"
      click_link "Delete my account"
      expect(page).to have_css("h1", text: "Delete your account?")

      expect(heights(".choice").size).to eq(2)
      expect(heights(".choice")).to all(be >= 44)
      expect(sideways).to eq(0)
      click_button "Get a code"
      expect(page).to have_css("[role=alert]", text: "Choose what happens to each game.")

      find("label.choice", text: /Hand it to\s+France/).click
      click_button "Get a code"
      expect(page).to have_css("h1", text: "Enter your code")
      expect(sideways).to eq(0)
      fill_in "Code", with: a_code
      click_button "Delete my account"

      expect(page).to have_content("Your account is deleted.")
      expect(page).to have_current_path("/")
      expect(Account.where(id: ann.id)).to be_empty
      expect(game.reload.host_account_id).to eq(bob.id)

      3.times do # the code page, the confirmation and the account page, each fetched again and answered with sign-in
        page.go_back
        expect(page).to have_css("h1", text: "Sign in")
        expect(page).to have_no_content("ann@example.org")
        expect(page).to have_no_field("Code")
      end
    end
  end

  # Only the page's own block is measured here: the header's account link is the same on every page.
  it "holds together at 320 pixels with doubled text, on both pages" do
    with_viewport(320) do
      visit "/account/delete"
      double_the_text
      expect(past_the_edge).to eq([])

      find("label.choice", text: "Retire it").click
      click_button "Get a code"
      expect(page).to have_field("Code")
      double_the_text
      expect(past_the_edge).to eq([])
      expect(heights(".confirm__actions .button")).to all(be >= 44) # "Delete my account", "Send again" and "Back"
    end
  end
end

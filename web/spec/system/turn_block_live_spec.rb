require "rails_helper"
require_relative "../support/results_fixtures"
require_relative "../support/cable_streams"

# The turn block is redrawn when the status list changes (docs/behavior/live-updates.md, "The turn block"). The page under test is
# one browser; the other seats are changed through the models, which broadcast in process through the test cable adapter.
RSpec.describe "The turn block, live", type: :system do
  include ResultsFixtures
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england_seat_and_token) { game.take_seat!("england") }
  let!(:france) { game.take_seat!("france").first }
  let(:england) { england_seat_and_token.first }
  let(:germany) { game.seats.find_by(power: "germany") }

  def submit(seat) = seat.save_orders!(game.current_phase, {}, submit: true)

  # Seats the other four powers and submits for them, so no row reads "Not joined" and the block says "everyone" again.
  def fill_table = %w[austria italy russia turkey].each { |power| submit(game.take_seat!(power).first) }

  # A changed order withdraws the submission.
  def withdraw(seat, at, to) = seat.save_orders!(game.current_phase, { at => json_of(move(seat.power.to_sym, at.to_sym, to)) })

  def block_says(heading) = expect(page).to(have_css("#turn h2", text: heading, exact_text: true, wait: 5))

  def block_reads(line) = expect(page).to(have_css("#turn p", text: line, wait: 5))

  def row_says(power, word) = expect(page).to(have_css("#seat-status [data-power='#{power}'] .seat-status__state", text: word, exact_text: true, wait: 5))

  def open_seat_page
    visit "/games/#{id}/seat-link?token=#{england_seat_and_token.last}"
    visit "/games/#{id}"
    connected(2)
  end

  # England's seat page in this browser, and the host's seat page and the host page in two more.
  def open_three_pages
    open_seat_page
    Capybara.using_session(:host_seat) do
      with_viewport(390) do
        sign_in_as_host(started)
        visit "/games/#{id}/seat-link?token=#{started.seat_token}"
        visit "/games/#{id}"
        connected(2)
      end
    end
    Capybara.using_session(:host_page) do
      with_viewport(390) do
        sign_in_as_host(started)
        visit "/games/#{id}/host"
        connected(3)
      end
    end
  end

  # Closes or reopens the page's Action Cable consumer, through the module turbo-rails exports.
  def socket(action)
    page.evaluate_async_script(<<~JS, action)
      const [action, done] = [arguments[0], arguments[arguments.length - 1]]
      import("@hotwired/turbo-rails").then(({ cable }) => cable.getConsumer()).then((consumer) => { consumer[action](); done(true) })
    JS
  end

  def disconnect
    socket("disconnect")
    expect(page).to have_no_css("turbo-cable-stream-source[connected]", visible: :all)
  end

  # Puts a stand-in around window.fetch for the page's own address. window.holding answers are asked for at once, so they hold the
  # page as it was then, and are handed over only when released; window.broken makes a fetch fail.
  def stand_in_for_fetch
    execute_script(<<~JS)
      window.real = window.fetch.bind(window)
      Object.assign(window, { asked: 0, holding: 0, ready: 0, released: 0, broken: null, held: [] })
      window.fetch = (input, options) => {
        if (new URL(input, location.href).pathname !== location.pathname) return window.real(input, options)
        window.asked++
        if (window.broken === "offline") return Promise.reject(new TypeError("offline"))
        if (window.broken === "error") {
          const page = '<div id="turn" data-turn-block-phase-value="1"><h2>Sorry</h2></div>' // an error that even looks like a block
          return Promise.resolve(new Response(page, { status: 500 }))
        }
        if (window.holding === 0) return window.real(input, options)
        window.holding--
        const answer = window.real(input, { headers: options.headers })
        answer.then(() => window.ready++)
        return new Promise((resolve) => window.held.push(() => answer.then((response) => {
          resolve(response)
          setTimeout(() => window.released++, 300)
        })))
      }
    JS
  end

  def hold(count) = execute_script("window.holding = #{count}")

  def break_fetch(how) = execute_script("window.broken = #{how.to_json}")

  # Waits until the script's counter reaches the number.
  def await(counter, number)
    expect(page).to have_css("body") # a page to ask
    page.document.synchronize(5) { evaluate_script("window.#{counter}") >= number || raise(Capybara::ElementNotFound, "#{counter} < #{number}") }
  end

  def release_held(count)
    execute_script("window.held.splice(0).forEach((release) => release())")
    await("released", count)
  end

  def turn_rows = find("#turn")["data-turn-block-rows-value"]

  # The block is measured itself: a page that clips its overflow would pass a page-level check.
  def expect_block_to_fit(label)
    box = evaluate_script(<<~JS)
      (() => {
        const block = document.querySelector(".turn-block")
        const rect = block.getBoundingClientRect()
        return { left: rect.left, right: rect.right, inner: document.documentElement.clientWidth,
                 spill: block.scrollWidth - block.clientWidth,
                 controls: Array.from(block.querySelectorAll("a.button")).map((el) => el.getBoundingClientRect().height) }
      })()
    JS
    expect(box["spill"]).to be <= 0, "#{label}: the block scrolls sideways"
    expect(box["left"]).to be >= 0, label
    expect(box["right"]).to be <= box["inner"] + 0.5, label
    expect(box["controls"]).to all(be >= 43.5), label
    expect(box["controls"]).not_to be_empty, label
  end

  [ 320, 390 ].each do |width|
    it "fits the block on the seat, host and results pages at #{width}" do
      submit(england)
      submit(france)
      submit(germany)
      with_viewport(width) do
        sign_in_as_host(started)
        visit "/games/#{id}/seat-link?token=#{started.seat_token}"
        visit "/games/#{id}"
        expect_block_to_fit("the host's seat page")
        visit "/games/#{id}/host"
        expect_block_to_fit("the host page")

        game.open_phase.reveal!
        visit "/games/#{id}/phases/1/results"
        expect_block_to_fit("the results page")
      end
    end
  end

  it "leaves a gap under a flash banner" do
    with_viewport(390) do
      sign_in_as_host(started)
      visit "/games/#{id}/host"
      click_on "Reveal orders"
      click_button "Reveal orders"
      expect(page).to have_css(".app-main > .banner")
      gap, space = evaluate_script(<<~JS)
        (() => {
          const banner = document.querySelector(".app-main > .banner")
          const next = banner.nextElementSibling
          const probe = document.body.appendChild(document.createElement("div"))
          probe.style.height = "var(--space-4)"
          const space = probe.getBoundingClientRect().height
          probe.remove()
          return [ next.getBoundingClientRect().top - banner.getBoundingClientRect().bottom, space ]
        })()
      JS
      expect(space).to be > 0
      expect(gap).to be >= space - 0.5
    end
  end

  it "redraws the seat's block when another seat submits, and back when it withdraws" do
    fill_table
    submit(england)
    with_viewport(390) do
      open_seat_page
      mark_document
      block_says("Orders submitted")

      submit(france)
      row_says("france", "Submitted")
      submit(germany)
      block_says("Everyone has submitted")

      withdraw(france, "par", :bur)
      block_says("Orders submitted")
      expect(page).to have_css("#turn a", text: "See who has submitted.")
      expect(same_document?).to be(true)
    end
  end

  it "tells the host's seat page and the host page when the last seat submits, and takes it back" do
    fill_table
    submit(germany)
    submit(england)
    with_viewport(390) do
      sign_in_as_host(started)
      visit "/games/#{id}/seat-link?token=#{started.seat_token}"
      visit "/games/#{id}"
      connected(2)
      block_says("Orders submitted")

      Capybara.using_session(:host_page) do
        with_viewport(390) do
          sign_in_as_host(started)
          visit "/games/#{id}/host"
          connected(3)
          expect(page).to have_no_css("#turn h2")
        end
      end

      both = lambda do |waiting|
        block_says(waiting ? "The table is waiting for you" : "Orders submitted")
        Capybara.using_session(:host_page) do
          waiting ? block_says("The table is waiting for you") : expect(page).to(have_no_css("#turn h2", wait: 5))
        end
      end

      submit(france)
      both.call(true)
      withdraw(france, "par", :bur)
      both.call(false)

      submit(france)
      both.call(true)
      game.reissue_seat!(france)
      both.call(false)

      submit(france)
      both.call(true)
      game.edit_position!(1, { "action" => "unit_moved", "from" => "par", "to" => "bur", "to_coast" => nil })
      block_says("Your turn to order")
      Capybara.using_session(:host_page) { expect(page).to have_no_css("#turn h2", wait: 5) }
    end
  end

  # Germany (the host), England and France hold seats, so four rows read "Not joined" (docs/behavior/orders.md, "The turn block").
  it "says who has not joined on open pages when the last joined seat submits" do
    submit(germany)
    submit(england)
    with_viewport(390) do
      open_three_pages
      block_reads("Waiting for the others.")

      submit(france)
      block_reads("Everyone who has joined has submitted. Waiting for the host to reveal.")
      %i[host_seat host_page].each do |browser|
        Capybara.using_session(browser) do
          block_says("Not everyone has joined")
          block_reads("If you reveal now, the first turn plays without the rest.")
        end
      end
    end
  end

  it "takes the words back on open pages when the last power joins" do
    submit(germany)
    submit(england)
    submit(france)
    %w[austria italy russia].each { |power| submit(game.take_seat!(power).first) }
    with_viewport(390) do
      open_three_pages
      block_reads("Everyone who has joined has submitted.")
      Capybara.using_session(:host_seat) { block_says("Not everyone has joined") }
      Capybara.using_session(:host_page) { block_says("Not everyone has joined") }

      game.take_seat!("turkey")

      block_reads("Waiting for the others.")
      Capybara.using_session(:host_seat) do
        block_says("Orders submitted")
        block_reads("Waiting for the others.")
      end
      Capybara.using_session(:host_page) { expect(page).to have_no_css("#turn h2", wait: 5) }
    end
  end

  it "tells a host page that reconnects after missing the last submit" do
    fill_table
    submit(germany)
    submit(england)
    with_viewport(390) do
      sign_in_as_host(started)
      visit "/games/#{id}/host"
      connected(3)
      disconnect
      submit(france)

      expect(page).to have_no_css("#turn h2")
      socket("connect")

      block_says("The table is waiting for you")
    end
  end

  it "changes nothing but the block" do
    fill_table
    submit(england)
    with_viewport(390, 700) do
      open_seat_page
      # A refused flag leaves a banner on the page, which has to stay.
      unfold_board_check
      execute_script("document.querySelector('[name=\"flag[note]\"]').removeAttribute('maxlength')")
      find_field("What looks wrong? (optional)").fill_in(with: "x" * 141)
      click_button "This doesn't match the table"
      expect(page).to have_css(".banner--danger", text: "Keep the note to 140 characters.")
      server_holds(id, "Results", "SeatStatus")
      unfold_board_check
      find_field("What looks wrong? (optional)").fill_in(with: "My fleet is in")
      execute_script("document.querySelector('[name=\"flag[note]\"]').scrollIntoView({ block: 'center' })")
      mark_document
      place = -> { evaluate_script("({ scroll: window.scrollY, top: document.querySelector('[name=\"flag[note]\"]').getBoundingClientRect().top })") }
      before = place.call
      expect(before["scroll"]).to be > 0

      submit(france)
      row_says("france", "Submitted")
      submit(germany)
      block_says("Everyone has submitted")

      after = place.call
      # The block above the field may change height. The browser then keeps one of the two where it was: the scroll position, or, by
      # anchoring, the field's place on the screen. A redraw that moved the reader would move both.
      expect([ after["scroll"] - before["scroll"], after["top"] - before["top"] ].map(&:abs).min).to be < 2
      expect(page).to have_css(".board-check details[open]")
      expect(find_field("What looks wrong? (optional)").value).to eq("My fleet is in")
      expect(evaluate_script("document.activeElement.name")).to eq("flag[note]")
      expect(page).to have_css(".banner--danger", text: "Keep the note to 140 characters.")
      expect(same_document?).to be(true)
    end
  end

  it "fetches nothing when the page is opened or a catch-up brings the rows it has" do
    with_viewport(390) do
      open_seat_page
      sleep 0.5 # the snapshot sent on subscribing has arrived
      own = "performance.getEntriesByType('resource').filter((entry) => entry.initiatorType === 'fetch' && entry.name === location.href).length"
      expect(evaluate_script(own)).to eq(0)

      stand_in_for_fetch
      execute_script(<<~JS)
        window.renders = 0
        document.addEventListener("turbo:before-stream-render", (event) => {
          const render = event.detail.render
          event.detail.render = async (element) => { await render(element); window.renders++ }
        })
      JS
      disconnect
      socket("connect")
      connected(2)
      await("renders", 1)

      expect(evaluate_script("window.asked")).to eq(0)
    end
  end

  # A morph takes "connected" off a stream element it leaves in place, which the block's observer sees
  # (docs/behavior/live-updates.md, "Where the stream elements sit").
  it "asks for nothing when a refresh takes the connected attribute off and leaves the list as it was" do
    with_viewport(390) do
      open_seat_page
      mark_document
      # The block's own fetch is the one that asks for HTML alone; Turbo's visit asks for more.
      execute_script(<<~JS)
        window.blockAsked = 0
        const real = window.fetch.bind(window)
        window.fetch = (input, options) => {
          if (options?.headers?.Accept === "text/html") window.blockAsked++
          return real(input, options)
        }
      JS

      execute_script("Turbo.visit(location.href, { action: 'replace' })")
      expect(page).to have_no_css("turbo-cable-stream-source[connected]", visible: :all)

      expect(evaluate_script("window.blockAsked")).to eq(0)
      expect(same_document?).to be(true)
    end
  end

  it "does not ask again while a fetch is in flight when the connected attribute is taken off" do
    with_viewport(390) do
      open_seat_page
      stand_in_for_fetch
      hold(1)
      submit(france)
      await("asked", 1)

      execute_script("document.querySelector('turbo-cable-stream-source').removeAttribute('connected')")

      expect(evaluate_script("window.asked")).to eq(1)
      release_held(1)
    end
  end

  it "ends in the state after a change made during a fetch" do
    fill_table
    submit(france)
    with_viewport(390) do
      open_seat_page
      stand_in_for_fetch
      block_says("Your turn to order")

      hold(1)
      submit(germany)
      await("ready", 1) # the held answer says "Everyone else has submitted"
      submit(england)
      block_says("Everyone has submitted")
      release_held(1)

      block_says("Everyone has submitted")
    end
  end

  it "ends in the state after several changes that end where they began" do
    with_viewport(390) do
      open_seat_page
      stand_in_for_fetch
      block_says("Your turn to order")
      began = turn_rows

      hold(2)
      submit(france)
      await("ready", 1)
      submit(germany)
      await("ready", 2) # the held answers are of England not submitted, with the rows as they then were
      game.edit_position!(1, { "action" => "unit_moved", "from" => "par", "to" => "bur", "to_coast" => nil })
      row_says("france", "Not submitted")
      row_says("germany", "Not submitted")
      release_held(2)

      block_says("Your turn to order")
      expect(turn_rows).to eq(began)
      expect(evaluate_script("window.asked")).to eq(2) # the rows it was made from are never fetched again
    end
  end

  it "leaves the page as it was when the fetch fails, and redraws on the next change" do
    fill_table
    submit(england)
    with_viewport(390) do
      open_seat_page
      stand_in_for_fetch
      block_says("Orders submitted")
      began = turn_rows

      break_fetch("offline")
      submit(france)
      await("asked", 1)
      break_fetch("error")
      submit(germany)
      await("asked", 2)
      row_says("germany", "Submitted")

      block_says("Orders submitted")
      expect(turn_rows).to eq(began)
      expect(page).to have_no_text("Sorry")
      expect(page).to have_css("h1", text: "You hold England")

      break_fetch(nil)
      withdraw(england, "lon", :nth)

      block_says("Everyone else has submitted")
    end
  end

  # The last submission can be the one whose fetch fails, on a phone just woken, and then no further change of the list comes.
  it "asks again after a failed fetch when the stream reconnects, though the list has not changed since" do
    fill_table
    submit(england)
    with_viewport(390) do
      open_seat_page
      stand_in_for_fetch
      block_says("Orders submitted")

      break_fetch("offline")
      submit(france)
      row_says("france", "Submitted")
      submit(germany)
      row_says("germany", "Submitted")
      await("asked", 2)
      disconnect
      block_says("Orders submitted")

      break_fetch(nil)
      socket("connect")
      connected(2)
      block_says("Everyone has submitted")
    end
  end

  it "applies no answer for another phase" do
    fill_table
    submit(england)
    submit(france)
    with_viewport(390) do
      open_seat_page
      stand_in_for_fetch
      block_says("Orders submitted")
      hold(1)
      submit(germany)
      await("ready", 1) # the held answer says "Everyone has submitted"
      execute_script("document.getElementById('turn').dataset.turnBlockPhaseValue = '99'")
      release_held(1)

      block_says("Orders submitted")
    end
  end

  it "lets a tap and a form through while a fetch is in flight" do
    with_viewport(390) do
      open_seat_page
      stand_in_for_fetch
      hold(1)
      submit(france)
      await("asked", 1)

      click_link "Enter orders"
      expect(page).to have_css("h1", text: "Your orders")

      visit "/games/#{id}"
      connected(2)
      stand_in_for_fetch
      hold(1)
      submit(germany)
      await("asked", 1)
      unfold_board_check
      click_button "This doesn't match the table"

      expect(page).to have_css(".banner--info", text: "You told the host at")
    end
  end
end

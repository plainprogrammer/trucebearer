require "rails_helper"
require_relative "../support/results_fixtures"
require_relative "../support/cable_streams"

# A page keeps every subscription it shows through a morph, a visit and Back, because a morph never moves a stream element
# (docs/behavior/live-updates.md, "Where the stream elements sit"). A moved element unsubscribes and subscribes again under one name,
# and Action Cable can act on those out of order, which loses the subscription only some of the time. So these examples check what
# the browser sends and which elements it keeps, which fails every time, and then what the server holds.
RSpec.describe "Live subscriptions through a morph and a visit", type: :system do
  include ResultsFixtures
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england_seat_and_token) { game.take_seat!("england") }
  let!(:france) { game.take_seat!("france").first }
  let(:england) { england_seat_and_token.first }

  def submit(seat) = seat.save_orders!(game.current_phase, {}, submit: true)

  def row_says(power, word) = expect(page).to(have_css("#seat-status [data-power='#{power}'] .seat-status__state", text: word, exact_text: true, wait: 5))

  def open_seat_page
    visit "/games/#{id}/seat-link?token=#{england_seat_and_token.last}"
    visit "/games/#{id}"
    server_holds("Results", "SeatStatus")
    connected(2)
  end

  def open_host_page
    sign_in_as_host(started)
    visit "/games/#{id}/host"
    server_holds("HostFlags", "Results", "SeatStatus")
    connected(3)
  end

  # From now on: marks the elements on the page, and records what the client sends the server.
  def watch_page
    page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1]
      import("@hotwired/turbo-rails").then(({ cable }) => cable.getConsumer()).then((consumer) => {
        window.sent = []
        const send = consumer.send.bind(consumer)
        consumer.send = (data) => {
          window.sent.push(`${data.command} ${JSON.parse(data.identifier).channel.replace("Channel", "")}`)
          return send(data)
        }
        document.querySelectorAll("turbo-cable-stream-source").forEach((source) => { source.kept = true })
        done(true)
      })
    JS
  end

  def sent = evaluate_script("window.sent")

  # The channels of the elements in the layout's container, in the order drawn, and of those the ones that were there when watching began.
  def drawn(only_kept: false)
    evaluate_script(<<~JS, only_kept)
      Array.from(document.querySelectorAll("#live-streams > turbo-cable-stream-source"))
        .filter((source) => !arguments[0] || source.kept)
        .map((source) => source.getAttribute("channel").replace("Channel", ""))
    JS
  end

  def kept = drawn(only_kept: true)

  # A visit to the page's own address replaces it in place, which Turbo renders as a morph.
  def refresh_in_place = execute_script("Turbo.visit(location.href, { action: 'replace' })")

  it "keeps a seat page's subscriptions when a flag redirects back to it" do
    with_viewport(390) do
      open_seat_page
      unfold_board_check
      execute_script("document.querySelector('[name=\"flag[note]\"]').removeAttribute('maxlength')")
      find_field("What looks wrong? (optional)").fill_in(with: "x" * 141)
      watch_page
      click_button "This doesn't match the table"
      expect(page).to have_css(".app-main .banner--danger")

      expect(sent).to eq([])
      expect(kept).to eq(%w[Results SeatStatus])
      server_holds("Results", "SeatStatus")
      submit(france)
      row_says("france", "Submitted")
    end
  end

  # The new flag's block appears above the host section, and the host-flag stream takes a new name.
  it "keeps the other streams of a host page when a new flag refreshes it" do
    with_viewport(390) do
      open_host_page
      watch_page
      game.flag_board!(england, 1, "Mine has moved")
      expect(page).to have_css(".drift-flag")

      expect(sent).to eq([ "unsubscribe HostFlags", "subscribe HostFlags" ])
      expect(kept).to eq(%w[Results HostFlags SeatStatus])
      server_holds("HostFlags", "Results", "SeatStatus")
      submit(france)
      row_says("france", "Submitted")
    end
  end

  # A draw takes two streams off the host page and a reopening brings them back.
  it "keeps the stream that stays when others are taken away and added again" do
    game.open_phase.reveal!
    with_viewport(390) do
      open_host_page
      watch_page
      game.declare_draw!(1)
      expect(page).to have_no_css("#seat-status")

      expect(drawn).to eq(%w[Results])
      expect(kept).to eq(%w[Results])
      server_holds("Results")

      game.reload.reopen_latest!(1)
      expect(page).to have_css("#seat-status")

      expect(drawn).to eq(%w[Results HostFlags SeatStatus])
      expect(kept).to eq(%w[Results])
      server_holds("HostFlags", "Results", "SeatStatus")
      expect(client_channels).to eq(%w[HostFlags Results SeatStatus])
    end
  end

  it "adds a stream drawn before one that stays without moving that one" do
    with_viewport(390) do
      open_seat_page
      # As if the page had been drawn without it: the element goes, and any text drawn after it.
      execute_script(<<~JS)
        const source = document.getElementById("results-stream")
        if (source.nextSibling?.nodeType === Node.TEXT_NODE) source.nextSibling.remove()
        source.remove()
      JS
      server_holds("SeatStatus")
      watch_page
      refresh_in_place
      expect(page).to have_css("#results-stream", visible: :all)

      expect(drawn).to eq(%w[Results SeatStatus])
      expect(kept).to eq(%w[SeatStatus])
      expect(sent).to eq([ "subscribe Results" ])
      server_holds("Results", "SeatStatus")
    end
  end

  # The same pages share stream names, so each visit unsubscribes and subscribes one name once, which the client's retry settles.
  it "takes the old page's streams and brings the new page's on a visit and on Back, leaving nothing over" do
    holds = lambda do |path, *channels|
      expect(page).to have_current_path(path)
      server_holds(*channels)
      expect(drawn.sort).to eq(channels.sort)
      expect(client_channels).to eq(channels.sort)
    end

    with_viewport(390) do
      sign_in_as_host(started)
      visit "/games/#{id}/seat-link?token=#{started.seat_token}"
      visit "/games/#{id}"
      holds.call("/games/#{id}", "Results", "SeatStatus")
      mark_document

      turbo_visit("/games/#{id}/host")
      holds.call("/games/#{id}/host", "HostFlags", "Results", "SeatStatus")
      turbo_visit("/games/#{id}/history") # an open game's history draws no stream
      holds.call("/games/#{id}/history")
      page.go_back
      holds.call("/games/#{id}/host", "HostFlags", "Results", "SeatStatus")
      turbo_visit("/games/#{id}/board")
      holds.call("/games/#{id}/board", "Results")
      page.go_back
      holds.call("/games/#{id}/host", "HostFlags", "Results", "SeatStatus")
      page.go_back
      holds.call("/games/#{id}", "Results", "SeatStatus")

      expect(same_document?).to be(true)
      submit(france)
      row_says("france", "Submitted")
    end
  end
end

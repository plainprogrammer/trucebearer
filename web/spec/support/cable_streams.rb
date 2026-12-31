# What system specs use to watch a page's cable stream elements and its Action Cable connection. The consumer is reached through the module
# turbo-rails exports, as the page's own script reaches it.
module CableStreams
  def connected(count) = expect(page).to have_css("turbo-cable-stream-source[connected]", count: count, visible: :all, wait: 5)

  # The channels the server holds a subscription for, for one game. This is the truth a lost subscription shows in: the element's
  # "connected" attribute says nothing about it, and a morph strips that attribute from an element it leaves in place. The server
  # runs through the whole suite, so it can still hold other games' subscriptions from earlier examples.
  def server_channels(game_id)
    identifiers = ActionCable.server.connections.flat_map { |connection| connection.subscriptions.identifiers }
    channel_names(identifiers.select { |identifier| stream_of(identifier).split(":")[1] == game_id })
  end

  def stream_of(identifier) = Turbo.signed_stream_verifier.verified(JSON.parse(identifier)["signed_stream_name"]).to_s

  # Waits until the server holds exactly these for the game, so a subscription left over fails as surely as a missing one.
  def server_holds(game_id, *channels)
    page.document.synchronize(5) do
      held = server_channels(game_id)
      held == channels.sort || raise(Capybara::ElementNotFound, "the server holds #{held}, not #{channels.sort}")
    end
  end

  # Waits until every subscribe the page's client has sent is confirmed: until then it sends them again.
  def confirmed
    page.document.synchronize(5) do
      waiting = page.evaluate_async_script(<<~JS)
        const done = arguments[arguments.length - 1]
        import("@hotwired/turbo-rails").then(({ cable }) => cable.getConsumer()).then((consumer) => {
          done(consumer.subscriptions.guarantor.pendingSubscriptions.length)
        })
      JS
      waiting.zero? || raise(Capybara::ElementNotFound, "#{waiting} subscriptions are not confirmed")
    end
  end

  # The channels the page's own Action Cable client holds a subscription for.
  def client_channels
    channel_names(page.evaluate_async_script(<<~JS))
      const done = arguments[arguments.length - 1]
      import("@hotwired/turbo-rails").then(({ cable }) => cable.getConsumer()).then((consumer) => {
        done(consumer.subscriptions.subscriptions.map((subscription) => subscription.identifier))
      })
    JS
  end

  def channel_names(identifiers) = identifiers.map { |identifier| JSON.parse(identifier)["channel"].delete_suffix("Channel") }.sort

  # A marker on the window shows later that the document was never reloaded.
  def mark_document = execute_script("window.sameDocument = true")

  def same_document? = evaluate_script("window.sameDocument === true")

  def stream_name(channel) = find("turbo-cable-stream-source[channel='#{channel}']", visible: :all)["signed-stream-name"]

  def host_flag_name = stream_name("HostFlagsChannel")

  # Puts a stream element into the page, as a browser that copied a name from another screen would.
  def inject_source(channel, name, id)
    execute_script(<<~JS, channel, name, id)
      const source = document.createElement("turbo-cable-stream-source")
      source.setAttribute("channel", arguments[0])
      source.setAttribute("signed-stream-name", arguments[1])
      source.id = arguments[2]
      document.body.appendChild(source)
    JS
  end

  def inject_host_flag_source(name) = inject_source("HostFlagsChannel", name, "injected-host-flags")

  # Keeps the document's present web socket on the window, so a later check can say whether it is still the one in use.
  def remember_socket
    page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1]
      import("@hotwired/turbo-rails").then(({ cable }) => cable.getConsumer()).then((consumer) => {
        window.oldSocket = consumer.connection.webSocket
        done(true)
      })
    JS
  end

  # What the document's connection looks like now: whether it has a socket at all, whether that is the remembered one, the remembered
  # one's readyState (1 is open, 2 closing, 3 closed), and whether the connection reconnects by itself.
  def socket_state
    page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1]
      import("@hotwired/turbo-rails").then(({ cable }) => cable.getConsumer()).then((consumer) => {
        const socket = consumer.connection.webSocket
        done({
          "present": socket != null,
          "same": socket != null && socket === window.oldSocket,
          "old_ready_state": window.oldSocket ? window.oldSocket.readyState : null,
          "monitor_running": !!consumer.connection.monitor.isRunning()
        })
      })
    JS
  end

  # A Turbo visit made by the page itself, as a shell's deep link or a tapped link would arrive: the document and its socket stay.
  def turbo_visit(path) = execute_script("Turbo.visit(arguments[0])", path)
end

// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import { cable } from "@hotwired/turbo-rails"
import "controllers"

// Mobile Safari applies :active on touch only when the page has a touchstart listener. This one does nothing and is passive, so it never delays scrolling.
document.addEventListener("touchstart", () => {}, { passive: true })

// A redraw in place never closes a section a person opened (docs/behavior/live-updates.md, "What a redraw keeps"). Enter and Space on a
// summary send a click too, and it comes before the toggle, so a closed section is being opened. The page's own opening sends none.
const opened = new WeakSet()

document.addEventListener("click", (event) => {
  const section = event.target.closest?.("summary")?.parentElement
  if (!section) return

  if (section.open) opened.delete(section)
  else opened.add(section)
})

document.addEventListener("turbo:before-morph-attribute", (event) => {
  const { attributeName, mutationType } = event.detail
  if (attributeName === "open" && mutationType === "remove" && opened.has(event.target)) event.preventDefault()
})

// A form that starts or ends an account session ends this document's cable connection when its own request is redirected, which is
// when the session changed. The next stream element to subscribe opens a new socket, made with the new cookie
// (docs/behavior/live-updates.md, "The host-flag stream"). disconnect() stops the reconnecting and closes an open socket; a socket that is
// still connecting carries the old cookie too and disconnect() leaves it alone, so it is closed by hand.
document.addEventListener("turbo:submit-end", async (event) => {
  if (!event.target.matches("form[data-session-change]") || !event.detail.fetchResponse?.redirected) return

  const consumer = await cable.getConsumer()
  consumer.disconnect()
  consumer.connection.webSocket?.close()
})

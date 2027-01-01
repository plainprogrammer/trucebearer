import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Keeps the turn block in step with the status list (docs/behavior/live-updates.md, "The turn block"). The status stream sends
// the list alone, and the block says more than the list does, so when the rows change the page is fetched again and the block
// alone is taken from the answer. Nothing navigates or reloads, and any failure leaves the page as it was, to be asked again on the
// next change of the list or when a stream reconnects.
export default class extends Controller {
  static values = { phase: Number, rows: String, url: String }

  connect() {
    const main = this.element.closest("main")
    this.seen = this.listed(main)
    this.observer = new MutationObserver(() => this.listChanged(main))
    // A morph rewrites a row's text in place. A stream element gains "connected" when it reconnects, which is when to ask again after a
    // failure. The elements sit outside main, in the layout's container (docs/behavior/live-updates.md, "Where the stream elements sit").
    this.observer.observe(main, { childList: true, subtree: true, characterData: true })
    this.observer.observe(document.getElementById("live-streams"), { subtree: true, attributeFilter: [ "connected" ] })
    if (this.seen !== this.rowsValue) this.fetchBlock()
  }

  disconnect() {
    this.observer.disconnect()
    this.inFlight?.abort()
  }

  // The list's rows as the server writes them for the block: "power:word", joined by "|".
  listed(main) {
    return Array.from(main.querySelectorAll("#seat-status li[data-power]"))
      .map((row) => `${row.dataset.power}:${row.querySelector(".seat-status__state").textContent}`)
      .join("|")
  }

  // Only a change of the list asks again, or a failure still waiting, so the latest change wins, a request that hangs is replaced by
  // the next change, and an answer that is ahead of the list starts nothing.
  listChanged(main) {
    const rows = this.listed(main)
    if (rows === this.seen && !this.failed) return

    this.seen = rows
    this.inFlight?.abort()
    if (rows !== this.rowsValue) this.fetchBlock()
  }

  async fetchBlock() {
    const request = new AbortController()
    this.inFlight = request
    this.failed = false
    try {
      // The page's own address as the server wrote it: the address bar changes before Turbo has taken the old page away.
      const response = await fetch(this.urlValue, { headers: { Accept: "text/html" }, signal: request.signal })
      if (!response.ok) {
        this.failed = !request.signal.aborted
        return
      }

      const fresh = new DOMParser().parseFromString(await response.text(), "text/html").getElementById("turn")
      if (request.signal.aborted || !this.element.isConnected) return
      if (fresh?.dataset.turnBlockPhaseValue !== this.element.dataset.turnBlockPhaseValue) return

      Turbo.morphChildren(this.element, fresh)
      this.rowsValue = fresh.dataset.turnBlockRowsValue
    } catch {
      // Offline or aborted: the page stays as it is. An aborted request was replaced, so it is no failure.
      if (!request.signal.aborted) this.failed = true
    }
  }
}

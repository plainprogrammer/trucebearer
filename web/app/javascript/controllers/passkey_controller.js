import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// One controller for both passkey ceremonies: registering a passkey on the account page and signing in with one.
// It uses the browser's own JSON helpers and adds no library. It does nothing the email route does not already offer, so any failure
// leaves that route open. A native shell would put its own bridge behind a controller of its own, not here.
export default class extends Controller {
  static targets = [ "button", "message", "unsupported" ]
  static values = { kind: String, optionsUrl: String, url: String }

  connect() {
    const capable = typeof PublicKeyCredential !== "undefined" &&
      typeof PublicKeyCredential.parseCreationOptionsFromJSON === "function" &&
      typeof PublicKeyCredential.parseRequestOptionsFromJSON === "function"
    this.buttonTargets.forEach((button) => { button.hidden = !capable })
    this.unsupportedTargets.forEach((node) => { node.hidden = capable })
  }

  async run(event) {
    event.preventDefault()
    if (this.running) return // a second tap would start a second ceremony and overwrite the first one's challenge
    this.running = true
    this.buttonTargets.forEach((button) => { button.disabled = true })
    this.show("")
    try {
      const options = await this.post(this.optionsUrlValue)
      const credential = this.kindValue === "register"
        ? await navigator.credentials.create({ publicKey: PublicKeyCredential.parseCreationOptionsFromJSON(options) })
        : await navigator.credentials.get({ publicKey: PublicKeyCredential.parseRequestOptionsFromJSON(options) })
      const result = await this.post(this.urlValue, { credential: credential.toJSON() })
      Turbo.cache.clear() // no cached page may still say "Sign in"
      // Registering stays inside the page. Signing in starts a session, so it is a full load: the page's cable socket was made with the old
      // cookie, and a new document makes a new one (docs/behavior/live-updates.md, "The host-flag stream").
      if (this.kindValue === "register") Turbo.visit(result.redirect, { action: "replace" })
      else location.replace(result.redirect)
    } catch (error) {
      this.show(error.name === "NotAllowedError"
        ? "That was cancelled. You can try again, or use the email link."
        : "That didn't work. You can try again, or use the email link.")
    } finally {
      this.running = false
      this.buttonTargets.forEach((button) => { button.disabled = false })
    }
  }

  async post(url, body = {}) {
    const response = await fetch(url, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Accept": "application/json",
        "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content ?? ""
      },
      body: JSON.stringify(body),
      credentials: "same-origin"
    })
    if (!response.ok) throw new Error(`status ${response.status}`)
    return response.json()
  }

  show(text) {
    if (this.hasMessageTarget) this.messageTarget.textContent = text
  }
}

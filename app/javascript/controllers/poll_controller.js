import { Controller } from "@hotwired/stimulus"

// Polls a small JSON status endpoint while a background job is running and
// reloads once the server reports that the work is terminal. No polling is
// started when the page is rendered in a terminal state.
export default class extends Controller {
  static values = {
    url: String,
    interval: { type: Number, default: 4000 }
  }
  static targets = ["status"]

  connect() {
    this.stopped = false
    this.tick()
    this.timer = setInterval(() => this.tick(), this.intervalValue)
  }

  disconnect() {
    this.stopped = true
    clearInterval(this.timer)
  }

  async tick() {
    if (this.stopped) return
    try {
      const response = await fetch(this.urlValue, {
        headers: { Accept: "application/json" },
        credentials: "same-origin"
      })
      if (!response.ok) return
      const data = await response.json()
      if (this.hasStatusTarget && data.status) {
        this.statusTarget.textContent = data.status
      }
      if (data.in_progress === false) {
        this.stopped = true
        clearInterval(this.timer)
        window.location.reload()
      }
    } catch (_error) {
      // A transient network failure is fine; the next interval retries.
    }
  }
}

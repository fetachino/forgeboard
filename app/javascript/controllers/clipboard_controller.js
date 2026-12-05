import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["source"]

  async copy(event) {
    const button = event.currentTarget
    const value = this.sourceTarget.value
    try {
      await navigator.clipboard.writeText(value)
    } catch (_error) {
      this.sourceTarget.select()
      document.execCommand("copy")
    }
    const original = button.textContent
    button.textContent = "Copied"
    setTimeout(() => { button.textContent = original }, 1600)
  }
}

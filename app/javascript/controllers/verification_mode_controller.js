import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["execution", "mode"]

  connect() {
    this.toggle()
  }

  toggle() {
    const isolated = this.modeTarget.value === "isolated_execution"
    this.executionTarget.hidden = !isolated
  }
}

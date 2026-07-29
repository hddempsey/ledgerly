import { Controller } from "@hotwired/stimulus"

// Stimulus controllers are tiny behavior classes attached with data-controller
// attributes. This one waits after typing so every keystroke does not hit Rails.
export default class extends Controller {
  disconnect() {
    clearTimeout(this.timeout)
  }

  schedule() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.element.requestSubmit(), 300)
  }

  submit() {
    clearTimeout(this.timeout)
    this.element.requestSubmit()
  }
}

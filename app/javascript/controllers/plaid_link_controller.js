import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { product: String, itemId: Number }

  async open(event) {
    event.preventDefault()
    this.element.disabled = true
    try {
      await this.loadPlaid()
      const tokenPath = this.hasItemIdValue ?
        `/plaid/items/${this.itemIdValue}/update_link_token` :
        "/plaid/link_token"
      const tokenResponse = await this.post(tokenPath, { product: this.productValue })
      const handler = window.Plaid.create({
        token: tokenResponse.link_token,
        onSuccess: async (publicToken, metadata) => {
          if (this.hasItemIdValue) {
            const response = await this.post(`/plaid/items/${this.itemIdValue}/complete_update`, {})
            window.location.assign(response.redirect_url)
            return
          }
          // The short-lived public token goes straight to Rails. The long-lived
          // access token is created and encrypted only on the server.
          const response = await this.post("/plaid/exchange", {
            public_token: publicToken,
            product: this.productValue,
            metadata
          })
          window.location.assign(response.redirect_url)
        },
        onExit: () => { this.element.disabled = false }
      })
      handler.open()
    } catch (error) {
      this.element.disabled = false
      window.alert(error.message)
    }
  }

  loadPlaid() {
    if (window.Plaid) return Promise.resolve()
    return new Promise((resolve, reject) => {
      const script = document.createElement("script")
      script.src = "https://cdn.plaid.com/link/v2/stable/link-initialize.js"
      script.onload = resolve
      script.onerror = () => reject(new Error("Plaid Link could not be loaded."))
      document.head.appendChild(script)
    })
  }

  async post(url, body) {
    const response = await fetch(url, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": document.querySelector("meta[name='csrf-token']").content
      },
      body: JSON.stringify(body)
    })
    const json = await response.json()
    if (!response.ok) throw new Error(json.error || "The request could not be completed.")
    return json
  }
}

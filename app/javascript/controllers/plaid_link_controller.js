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
          try {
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
              // Plaid Link metadata also includes account names, masks, and IDs.
              // The server needs only the institution identity for display.
              metadata: this.institutionMetadata(metadata)
            })
            window.location.assign(response.redirect_url)
          } catch (error) {
            this.element.disabled = false
            window.alert(error.message || "The request could not be completed.")
          }
        },
        onExit: () => { this.element.disabled = false }
      })
      handler.open()
    } catch (error) {
      this.element.disabled = false
      window.alert(error.message)
    }
  }

  institutionMetadata(metadata) {
    const institution = metadata?.institution
    if (!institution) return {}
    return {
      institution: {
        institution_id: institution.institution_id,
        name: institution.name
      }
    }
  }

  loadPlaid() {
    if (window.Plaid) return Promise.resolve()
    return new Promise((resolve, reject) => {
      const script = document.createElement("script")
      script.src = "https://cdn.plaid.com/link/v2/stable/link-initialize.js"
      script.nonce = document.querySelector("meta[name='csp-nonce']")?.content || ""
      script.onload = resolve
      script.onerror = () => reject(new Error("Plaid Link could not be loaded."))
      document.head.appendChild(script)
    })
  }

  async post(url, body) {
    // Rails omits the token in test mode, where forgery protection is disabled.
    // In normal use, include it so every state-changing Plaid request is covered
    // by Rails' CSRF verification.
    const csrfToken = document.querySelector("meta[name='csrf-token']")?.content
    const headers = { "Content-Type": "application/json" }
    if (csrfToken) headers["X-CSRF-Token"] = csrfToken

    const response = await fetch(url, {
      method: "POST",
      headers,
      body: JSON.stringify(body)
    })
    let json
    try {
      json = await response.json()
    } catch (_error) {
      throw new Error("The request could not be completed.")
    }
    if (!response.ok) throw new Error(json.error || "The request could not be completed.")
    return json
  }
}

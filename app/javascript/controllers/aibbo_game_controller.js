import { Controller } from "@hotwired/stimulus"

const STORAGE_KEY = "pause-festive"

export default class extends Controller {
  static targets = ["game", "view", "poster", "toolbar", "toggle", "content"]
  static values = { url: String }

  connect() {
    try {
      if (localStorage.getItem(STORAGE_KEY) === "fermee") this.setExpanded(false)
    } catch (error) {
      console.warn("Impossible de lire la préférence de la section festive.", error)
    }
  }

  disconnect() {
    this.quit()
  }

  play(event) {
    event.preventDefault()

    if (!this.viewTarget.querySelector("iframe")) {
      const iframe = document.createElement("iframe")
      iframe.title = "Jeu Aïbbo 1-1"
      iframe.allow = "fullscreen; autoplay"
      iframe.className = "absolute inset-0 w-full h-full"
      iframe.onload = () => iframe.focus()
      iframe.src = this.urlValue

      this.viewTarget.append(iframe)
      this.viewTarget.dataset.actif = "true"
      this.posterTarget.hidden = true
      this.toolbarTarget.hidden = false
    }

    this.gameTarget.scrollIntoView({ block: "center" })
  }

  async toggleFullscreen() {
    if (document.fullscreenElement === this.gameTarget || this.gameTarget.classList.contains("plein-ecran")) {
      await this.exitFullscreen()
      return
    }

    if (!this.gameTarget.requestFullscreen) {
      this.gameTarget.classList.add("plein-ecran")
      return
    }

    try {
      await this.gameTarget.requestFullscreen()
    } catch (error) {
      console.warn("Le plein écran natif a échoué ; activation du mode de secours.", error)
      this.gameTarget.classList.add("plein-ecran")
    }
  }

  async quit() {
    await this.exitFullscreen()
    this.viewTarget.querySelector("iframe")?.remove()
    delete this.viewTarget.dataset.actif
    this.posterTarget.hidden = false
    this.toolbarTarget.hidden = true
  }

  toggleContent() {
    const expanded = this.contentTarget.hidden
    this.setExpanded(expanded)

    try {
      localStorage.setItem(STORAGE_KEY, expanded ? "ouverte" : "fermee")
    } catch (error) {
      console.warn("Impossible d'enregistrer la préférence de la section festive.", error)
    }
  }

  setExpanded(expanded) {
    this.contentTarget.hidden = !expanded
    this.toggleTarget.textContent = expanded ? "Réduire" : "Afficher"
    this.toggleTarget.setAttribute("aria-expanded", String(expanded))

    if (!expanded) this.quit()
  }

  async exitFullscreen() {
    if (document.fullscreenElement === this.gameTarget) {
      try {
        await document.exitFullscreen()
      } catch (error) {
        console.warn("Impossible de quitter le plein écran natif.", error)
      }
    }

    this.gameTarget.classList.remove("plein-ecran")
  }
}

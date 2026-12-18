import { Controller } from "@hotwired/stimulus"

// Aperçu d'un PDF dans une fenêtre modale
export default class extends Controller {
  static targets = ["dialog"]

  openDialog() {
    if (matchMedia("(pointer: coarse)").matches) window.open(this.dialogTarget.querySelector("iframe").src)
    else this.dialogTarget.showModal()
  }

  closeDialog() { this.dialogTarget.close() }

  backdrop(event) { if (event.target === this.dialogTarget) this.closeDialog() }
}
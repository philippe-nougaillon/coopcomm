import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["link"]

  connect() {
    this.update = this.update.bind(this)
    addEventListener("scroll", this.update, { passive: true })
    this.update()
  }

  disconnect() {
    removeEventListener("scroll", this.update)
  }

  update() {
    const atBottom = innerHeight + scrollY >= document.documentElement.scrollHeight - 2
    const current = atBottom
      ? this.linkTargets.at(-1)
      : this.linkTargets.findLast(l => document.querySelector(l.hash)?.getBoundingClientRect().top <= innerHeight * 0.3) ?? this.linkTargets[0]

    if (current === this.current) return
    this.current = current

    this.linkTargets.forEach(l => l.setAttribute("aria-current", l === current))

    const ul = current.closest("ul")
    ul?.scrollTo({ left: current.offsetLeft - (ul.clientWidth - current.offsetWidth) / 2, behavior: "smooth" })
  }
}
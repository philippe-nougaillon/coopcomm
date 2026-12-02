import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["link"]

  connect() {
    this.sections = this.linkTargets
      .map(link => document.getElementById(link.hash.slice(1)))
      .filter(Boolean)

    this.observer = new IntersectionObserver(entries => {
      entries.forEach(entry => {
        if (entry.isIntersecting) this.activate(entry.target.id)
      })
    }, { rootMargin: "-20% 0px -60% 0px" })

    this.sections.forEach(section => this.observer.observe(section))
  }

  disconnect() {
    this.observer?.disconnect()
  }

  activate(id) {
    this.linkTargets.forEach(link => {
      const active = link.hash === `#${id}`
      link.setAttribute("aria-current", active ? "true" : "false")

      if (active) {
        const container = link.closest("ul")
        if (container && container.scrollWidth > container.clientWidth) {
          const scrollLeft = link.offsetLeft - (container.clientWidth / 2) + (link.offsetWidth / 2)
          container.scrollTo({ left: scrollLeft, behavior: "smooth" })
        }
      }
    })
  }
}
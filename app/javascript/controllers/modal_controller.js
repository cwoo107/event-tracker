import { Controller } from "@hotwired/stimulus"

// The pop-up shell (shared/_modal.html.erb): a native <dialog> around
// <turbo-frame id="modal">. Links/forms with data-turbo-frame="modal" load
// into the frame; this opens the dialog when they do and tidies up when
// it closes. The dialog itself gives focus trapping, Esc to close, and
// aria-modal semantics; this adds backdrop-click close, body scroll lock,
// and returning focus to whatever opened it.
export default class extends Controller {
  static targets = ["frame", "panel"]

  connect() {
    this.onClose = () => this.reset()
    this.element.addEventListener("close", this.onClose)
  }

  disconnect() {
    this.element.removeEventListener("close", this.onClose)
    this.unlockScroll()
  }

  // turbo:frame-load - new content in the frame (first open, or a swap
  // such as details -> edit form). Only the first one opens the dialog.
  open() {
    // A frame load can still land after close() has reset the frame (no
    // src, no content) - don't reopen an empty dialog for it.
    if (!this.frameTarget.hasAttribute("src") || this.frameTarget.childElementCount === 0) return

    this.panelTarget.scrollTop = 0
    if (this.element.open) return

    this.opener = document.activeElement
    this.element.showModal()
    this.lockScroll()
  }

  close() {
    if (this.element.open) this.element.close()
  }

  // A click that lands on the <dialog> itself (not the panel inside it)
  // is on the backdrop.
  backdropClose(event) {
    if (event.target === this.element) this.close()
  }

  // turbo:frame-missing - the response had no modal frame (e.g. a signed-
  // out redirect to the login page): show it as a full page instead of
  // Turbo's "Content missing" placeholder.
  frameMissing(event) {
    event.preventDefault()
    this.close()
    event.detail.visit(event.detail.response)
  }

  // Leaving the page: close now, so Turbo's cached copy of it (shown on
  // Back) doesn't hold an open dialog. The "close" event fires too late.
  beforeCache() {
    if (this.element.open) this.element.close()
    this.reset()
  }

  reset() {
    this.unlockScroll()
    this.frameTarget.removeAttribute("src")
    this.frameTarget.innerHTML = ""
    if (this.opener?.isConnected) this.opener.focus()
    this.opener = null
  }

  lockScroll() {
    document.body.style.overflow = "hidden"
  }

  unlockScroll() {
    document.body.style.overflow = ""
  }
}

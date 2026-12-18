import { Controller } from "@hotwired/stimulus"

// Live progress for the event photo picker in the app
// (events/photos/_photos.html.erb). Photos direct-upload to storage before
// the form submits (Active Storage's direct uploads), and a few phone
// photos on a weak signal at a fairground can take a while - this turns
// Active Storage's direct-upload events into one combined progress bar,
// and shows an upload failure inline instead of a browser alert(). Turbo
// can't report upload progress, which is the only reason this exists; the
// submit itself and the gallery swap afterwards are plain Turbo.
export default class extends Controller {
  static targets = ["status", "label", "percent", "bar", "error"]

  // direct-uploads:start - the form has files and is about to upload them.
  start() {
    this.uploads = new Map()
    this.errorTarget.classList.add("hidden")
    this.statusTarget.classList.remove("hidden")
    this.render()
  }

  // direct-upload:initialize - one per file, before any bytes move.
  track(event) {
    const { id, file } = event.detail
    this.uploads?.set(id, { size: file.size, loaded: 0 })
    this.render()
  }

  // direct-upload:progress - detail.progress is that file's 0-100.
  progress(event) {
    const { id, progress } = event.detail
    const upload = this.uploads?.get(id)
    if (!upload) return

    upload.loaded = (upload.size * progress) / 100
    this.render()
  }

  // direct-upload:error - Active Storage would alert() the raw error;
  // show it under the buttons instead.
  fail(event) {
    event.preventDefault()
    this.statusTarget.classList.add("hidden")
    this.errorTarget.textContent = `Couldn't upload ${event.detail.file.name}. Check your connection and try again.`
    this.errorTarget.classList.remove("hidden")
    window.RubyNative?.haptic("error")
  }

  // direct-uploads:end - every file is in storage; the form now submits
  // and the server's response replaces this whole gallery.
  finish() {
    if (this.statusTarget.classList.contains("hidden")) return

    this.labelTarget.textContent = "Saving..."
    this.percentTarget.textContent = ""
    this.barTarget.style.width = "100%"
  }

  render() {
    const uploads = [...(this.uploads?.values() || [])]
    const total = uploads.reduce((sum, upload) => sum + upload.size, 0)
    const loaded = uploads.reduce((sum, upload) => sum + upload.loaded, 0)
    const percent = total > 0 ? Math.round((loaded / total) * 100) : 0
    const count = uploads.length

    this.labelTarget.textContent = count > 1 ? `Uploading ${count} photos...` : "Uploading photo..."
    this.percentTarget.textContent = `${percent}%`
    this.barTarget.style.width = `${percent}%`
  }
}

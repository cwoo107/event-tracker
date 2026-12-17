import { Controller } from "@hotwired/stimulus"

// The event form's travel date (events/_form_fields.html.erb): shown only
// while "Overnight stay approved" is checked - hidden AND disabled
// otherwise, so it isn't submitted. When revealed it's prefilled with the
// day before the event starts, and keeps following the start date until
// someone types their own date into it.
export default class extends Controller {
  static targets = ["toggle", "field", "input", "startsAt"]

  connect() {
    const value = this.inputTarget.value
    // A saved date that isn't simply "the day before" was picked by hand.
    this.manual = value !== "" && value !== this.dayBefore()
  }

  toggle() {
    const on = this.toggleTarget.checked
    this.fieldTarget.classList.toggle("hidden", !on)
    this.inputTarget.disabled = !on
    if (on && (!this.manual || this.inputTarget.value === "")) this.prefill()
  }

  startsAtChanged() {
    if (this.toggleTarget.checked && !this.manual) this.prefill()
  }

  edited() {
    this.manual = this.inputTarget.value !== ""
  }

  prefill() {
    const date = this.dayBefore()
    if (date) this.inputTarget.value = date
  }

  // "2026-10-14T09:00" -> "2026-10-13". Done in UTC so no local-time
  // offset can shift the calendar date.
  dayBefore() {
    const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(this.startsAtTarget.value)
    if (!match) return null

    const [, year, month, day] = match.map(Number)
    return new Date(Date.UTC(year, month - 1, day - 1)).toISOString().slice(0, 10)
  }
}

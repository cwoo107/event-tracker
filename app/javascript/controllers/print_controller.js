import { Controller } from "@hotwired/stimulus"

// Opens the browser's print dialog - the dashboard's print: styles turn
// the page into a clean report.
export default class extends Controller {
  print() {
    window.print()
  }
}

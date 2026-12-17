// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"

// Direct uploads: file inputs with data-direct-upload-url (event photos)
// upload straight to the storage service before the form submits.
import * as ActiveStorage from "@rails/activestorage"
ActiveStorage.start()

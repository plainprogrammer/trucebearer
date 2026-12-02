// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"

// Mobile Safari applies :active on touch only when the page has a touchstart listener. This one does nothing and is passive, so it never delays scrolling.
document.addEventListener("touchstart", () => {}, { passive: true })

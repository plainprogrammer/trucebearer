require "rails_helper"

# Spec 052 Story 3 and AC-1.4: the manifest is served from one route and the service worker has none.
RSpec.describe "The manifest routes", type: :request do
  it "names a manifest route and no service-worker route (AC-1.4)" do
    names = Rails.application.routes.routes.map(&:name).compact
    targets = Rails.application.routes.routes.map { |route| route.defaults.values_at(:controller, :action).join("#") }

    expect(names).to include("pwa_manifest")
    expect(names).not_to include("pwa_service_worker")
    expect(targets).not_to include("rails/pwa#service_worker")
  end

  it "recognizes /manifest.json and nothing without the extension, and no service worker (AC-3.7)" do
    expect(Rails.application.routes.recognize_path("/manifest.json")).to include(controller: "rails/pwa", action: "manifest")
    %w[/manifest /service-worker /service-worker.js].each do |path|
      expect { Rails.application.routes.recognize_path(path) }.to raise_error(ActionController::RoutingError), path
      get path
      expect(response).to have_http_status(:not_found), path
    end
  end
end

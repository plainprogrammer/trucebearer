# Helpers for request specs of the admin area (web/README.md, "Admins and invitations").
module AdminFlow
  def make_admin(email: "admin@example.org") = make_account(email: email, admin: true)

  def admin_phone(admin) = sign_in_session(admin).first

  # Every route under /admin, as [verb, path], read from the app, so a new one is covered without being listed here.
  def admin_routes
    Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s
      [ route.verb.downcase.to_sym, path ] if path == "/admin" || path.start_with?("/admin/")
    end
  end
end

RSpec.configure { |config| config.include AdminFlow, type: :request }

require_relative "secrecy_routes"

# What kind of page each GET route of the app is to the native shell, and the checks that hold the served navigation rules to it
# (docs/behavior/native-shells.md, "Keeping the rules in step with the routes"). Every GET route is written down, so a new page
# fails the suite until someone says what it is; a page that is a single form or confirmation is a :sheet, and then it also needs a
# rule in config/native/path-configuration.v1.json. The checks cannot tell a form from a page, so classifying a modal-style page
# as a :push is a human decision that review has to catch.
module NativePages
  # A route as the checks see it: its key (as SecrecyRoutes names it) and one concrete path that reaches it.
  Page = Struct.new(:key, :path, keyword_init: true)

  # :sheet opens over the page below, :push is an ordinary page, :start resets the stack, :not_a_page is never shown by the shell.
  PAGES = {
    "GET /" => :start,
    "GET /up" => :not_a_page, "GET /manifest.json" => :not_a_page, "GET /styleguide" => :not_a_page,
    "GET /native/path-configuration/v1.json" => :not_a_page,
    "GET /.well-known/apple-app-site-association" => :not_a_page,
    # sheets
    "GET /games/new" => :sheet,
    "GET /games/:public_id/host/close" => :sheet,
    "GET /games/:public_id/host/retire" => :sheet,
    "GET /games/:public_id/host/phases/:number/reveal" => :sheet,
    "GET /games/:public_id/host/phases/:number/reopen" => :sheet,
    "GET /games/:public_id/host/phases/:number/draw" => :sheet,
    "GET /games/:public_id/host/seats/:power/phases/:number/step-in" => :sheet,
    "GET /games/:public_id/host/seats/:power/reissue" => :sheet,
    "GET /games/:public_id/phases/:number/orders/:province" => :sheet,
    "GET /games/:public_id/host/seats/:power/phases/:number/orders/:province" => :sheet,
    "GET /games/:public_id/host/phases/:number/position/units/new" => :sheet,
    "GET /account/delete" => :sheet,
    "GET /account/delete/code" => :sheet,
    "GET /account/passkeys/new" => :sheet,
    "GET /account/passkeys/:id/remove" => :sheet,
    "GET /account/passkeys/:id/rename" => :sheet,
    "GET /account/seats/:public_id/release" => :sheet,
    "GET /admin/invitations/new" => :sheet,
    "GET /admin/invitations/:id/withdraw" => :sheet,
    "GET /admin/invitations/:id/delete" => :sheet,
    "GET /admin/hosts/:id/remove" => :sheet,
    # pushes
    "GET /about" => :push, "GET /join" => :push, "GET /join/:code" => :push, "GET /sign-in" => :push, "GET /sign-in/check" => :push,
    "GET /invitation" => :push,
    "GET /admin" => :push, "GET /admin/invitations" => :push, "GET /admin/invitations/link" => :push,
    "GET /admin/hosts" => :push, "GET /admin/games" => :push,
    "GET /sign-in/link" => :push, "GET /account" => :push,
    "GET /games/:public_id" => :push, "GET /games/:public_id/host" => :push, "GET /games/:public_id/history" => :push,
    "GET /games/:public_id/board" => :push, "GET /games/:public_id/board/:fingerprint.svg" => :not_a_page,
    "GET /games/:public_id/host-link" => :push, "GET /games/:public_id/seat-link" => :push,
    "GET /games/:public_id/host/seats/:power/qr" => :push,
    "GET /games/:public_id/host/seats/:power/phases/:number/orders" => :push,
    "GET /games/:public_id/phases/:number/orders" => :push,
    "GET /games/:public_id/phases/:number/results" => :push, "GET /games/:public_id/host/phases/:number/results" => :push,
    "GET /games/:public_id/phases/:number/replaced/:reopening" => :push,
    "GET /games/:public_id/host/phases/:number/position" => :push,
    "GET /games/:public_id/host/phases/:number/position/units/:province" => :push,
    "GET /games/:public_id/host/phases/:number/position/owners" => :push,
    "GET /games/:public_id/host/phases/:number/position/date" => :push
  }.freeze

  # A path of its own for a route the generated one cannot reach (none today), as { key => path }.
  SAMPLES = {}.freeze

  CATCH_ALL = [ ".*" ].freeze
  START = [ "^/$" ].freeze

  # The GET routes of the app as pages. The framework's routes and the cable mount are not pages (SecrecyRoutes::FRAMEWORK).
  def self.app_pages(router = Rails.application.routes)
    router.routes.select { |route| route.verb.split("|").include?("GET") }.filter_map do |route|
      key = SecrecyRoutes.key_for(route)
      next if SecrecyRoutes::FRAMEWORK.any? { |pattern, _why| key.match?(pattern) }

      Page.new(key: key, path: sample_path(route, router))
    end
  end

  # One concrete path for a route: every :segment and *glob becomes "1" (which meets every constraint a route has today), the optional
  # format is dropped. The router must reach the same controller, the same action and a "1" for every required part; otherwise this
  # fails loudly, never skips the route.
  def self.sample_path(route, router)
    key = SecrecyRoutes.key_for(route)
    path = SAMPLES.fetch(key) { route.path.spec.to_s.gsub(/\([^)]*\)/, "").gsub(%r{[:*][A-Za-z_]\w*}, "1") }
    reached = begin
      router.recognize_path(path, method: "GET")
    rescue ActionController::RoutingError
      {}
    end
    same = reached[:controller] == route.defaults[:controller] && reached[:action] == route.defaults[:action] &&
           route.required_parts.all? { |part| reached[part].to_s == "1" || SAMPLES.key?(key) }
    raise "cannot build a sample path for route #{key}: #{path} reaches #{reached.slice(:controller, :action).inspect}; give it its own sample in NativePages::SAMPLES" unless same

    path
  end

  # Every rule whose pattern matches the target (a path with its query string, as the shell matches), in order; a later rule's
  # property replaces an earlier one's.
  def self.resolve(rules, target)
    rules.select { |rule| rule["patterns"].any? { |pattern| Regexp.new(pattern).match?(target) } }
         .each_with_object({}) { |rule, properties| properties.merge!(rule["properties"]) }
  end

  def self.kind_of(properties)
    return :sheet if properties["context"] == "modal"
    return :start if properties["presentation"] == "replace_root"

    :push
  end

  # A group of plain alternatives, (reveal|reopen|draw), becomes one pattern for each alternative.
  def self.expand(pattern)
    group = pattern.match(/\(([\w-]+(?:\|[\w-]+)+)\)/)
    return [ pattern ] unless group

    group[1].split("|").flat_map { |alternative| expand(pattern.sub(group[0], alternative)) }
  end

  def self.unclassified(pages, table)
    pages.reject { |page| table.key?(page.key) }.map do |page|
      "#{page.key} is a GET route nobody has classified: say what it is in spec/support/native_pages.rb (a single form or confirmation is a :sheet and needs a rule in config/native/path-configuration.v1.json; anything else is a :push)"
    end
  end

  def self.stale(pages, table)
    (table.keys - pages.map(&:key)).map { |key| "#{key} is in spec/support/native_pages.rb but no such GET route exists: follow the rename or remove the line" }
  end

  # A pattern, or one alternative of it, that matches the path of no GET route; a sheet rule's pattern must match the path of a sheet.
  # The catch-all and the start page's rule are exempt.
  def self.dead_patterns(pages, rules, table = PAGES)
    sheets = pages.select { |page| table[page.key] == :sheet }.map(&:path)
    everything = pages.map(&:path)
    rules.flat_map do |rule|
      paths = rule["properties"]["context"] == "modal" ? sheets : everything
      rule["patterns"].reject { |pattern| [ CATCH_ALL, START ].flatten.include?(pattern) }.flat_map do |pattern|
        expand(pattern).reject { |variant| paths.any? { |path| Regexp.new(variant).match?(path) } }
                       .map { |variant| "the pattern #{variant} (in #{pattern}) matches no GET route that the table calls a sheet: a route was renamed or removed, or the pattern is wrong" }
      end
    end
  end

  # A page whose rules, as the shell resolves them, make it another kind than the table says. A sheet and a push are tried bare, with a
  # trailing slash and with a query string; the start page only bare, because the shell recognises it by its exact address.
  def self.misresolved(pages, rules, table)
    pages.flat_map do |page|
      kind = table[page.key]
      next [] if kind.nil? || kind == :not_a_page

      targets = kind == :start ? [ page.path ] : [ page.path, "#{page.path}/", "#{page.path}?draft%5Bkind%5D=support" ]
      targets.filter_map do |target|
        got = kind_of(resolve(rules, target))
        "#{page.key} is a #{kind} in the table but the rules make #{target} a #{got}" unless got == kind
      end
    end
  end

  def self.problems(pages:, rules:, table: PAGES)
    unclassified(pages, table) + stale(pages, table) + dead_patterns(pages, rules, table) + misresolved(pages, rules, table)
  end
end

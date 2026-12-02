# The navigation rules for the native shell: one JSON file, the same for every client. It does not inherit ApplicationController, so it
# turns no browser away, reads no cookie and sets none (docs/behavior/native-shells.md, "The served rules").
class NativePathConfigurationsController < ActionController::Base
  FILE = Rails.root.join("config/native/path-configuration.v1.json")

  # Reads and checks the rules file. The class body below calls it once, so a missing or malformed file stops a production boot
  # (which eager-loads) and fails the suite, and never a request.
  def self.load_document(file)
    body = file.read
    document = JSON.parse(body)
    raise ArgumentError, "#{file} is not a path configuration: it must be an object with a rules list" unless document.is_a?(Hash) && document["rules"].is_a?(Array)

    body.freeze
  end

  BODY = load_document(FILE)

  # `fresh_when` is not used: its etaggers read the flash, which loads the session and can set a cookie on a public response.
  def show
    expires_in 5.minutes, public: true
    response.weak_etag = BODY
    request.fresh?(response) ? head(:not_modified) : render(json: BODY)
  end
end

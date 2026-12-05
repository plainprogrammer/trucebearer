# The native app an instance vouches for, and the one rule for who is offered passkeys
# (docs/behavior/native-shells.md, "The association file"). Every method takes the environment as an argument, so a spec
# can give it any value without touching ENV.
module NativeAssociation
  IOS_APP_ID = "TRUCEBEARER_IOS_APP_ID".freeze
  FILE_PATH = "/.well-known/apple-app-site-association".freeze
  # The token a Hotwire Native iOS shell puts in its user agent. Turbo Native's older marker alone does not name a platform.
  IOS_TOKEN = "Hotwire Native iOS".freeze
  # A team ID (ten upper-case letters or digits), a dot, and a bundle identifier of letters, digits, hyphens and dots, no empty part.
  IOS_APP_ID_FORM = /\A[A-Z0-9]{10}\.[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\z/

  # The app the instance names, nil when it names none. A value that is not in the form stops the app, as a malformed
  # TRUCEBEARER_PASSKEY_ORIGIN does.
  def self.ios_app_id(env = ENV)
    raw = env[IOS_APP_ID].to_s.strip.presence
    return unless raw
    raise ArgumentError, "#{IOS_APP_ID} must be a team ID and a bundle identifier, such as ABCDE12345.app.trucebearer.ios, not #{raw.inspect}" unless raw.match?(IOS_APP_ID_FORM)

    raw
  end

  def self.ios_shell?(user_agent) = user_agent.to_s.include?(IOS_TOKEN)

  # Today only iOS has a setting, so no other platform's shell is ever offered passkeys. A platform that gains a setting is added here.
  def self.passkeys_offered_to_shell?(user_agent, env = ENV) = ios_shell?(user_agent) && ios_app_id(env).present?

  # Apple's association file: the app is named for passkeys (webcredentials) and for links on every page (applinks), never a list of pages.
  def self.ios_association(app_id)
    {
      "applinks" => { "details" => [ { "appIDs" => [ app_id ], "components" => [ { "/" => "*" } ] } ] },
      "webcredentials" => { "apps" => [ app_id ] }
    }
  end
end

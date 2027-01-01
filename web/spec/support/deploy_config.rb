require "erb"
require "yaml"

# Reads config/deploy.yml the way Kamal does: the file goes through ERB first, with the environment of the machine that runs
# bin/kamal, and the result is parsed as YAML. A spec passes the variables it wants, so the real ones are never read.
module DeployConfig
  PATH = Rails.root.join("config/deploy.yml")
  VARIABLES = %w[ TRUCEBEARER_HOST TRUCEBEARER_CABLE_ORIGINS TRUCEBEARER_MODIFICATIONS TRUCEBEARER_MODIFIED_ON
                  TRUCEBEARER_OPERATOR_CONTACT TRUCEBEARER_SOURCE_URL TRUCEBEARER_SMTP_ADDRESS TRUCEBEARER_MAIL_FROM
                  TRUCEBEARER_SMTP_PORT TRUCEBEARER_SMTP_USERNAME TRUCEBEARER_PASSKEY_ORIGIN TRUCEBEARER_IOS_APP_ID
                  TRUCEBEARER_SMTP_PASSWORD TRUCEBEARER_INVITE_ONLY
                  TRUCEBEARER_PRIVACY_URL TRUCEBEARER_TERMS_URL ].freeze

  # Renders deploy.yml with the variables it reads set to exactly `env` (the others unset), and puts the real values back.
  # Only those are touched, because other threads of the suite read the rest of ENV.
  def self.load(env = {})
    env = env.transform_keys(&:to_s)
    unknown = env.keys - VARIABLES
    raise ArgumentError, "deploy.yml reads only #{VARIABLES.join(', ')}, not #{unknown.join(', ')}" if unknown.any?

    saved = VARIABLES.to_h { |name| [ name, ENV[name] ] }
    VARIABLES.each { |name| ENV.delete(name) }
    env.each { |name, value| ENV[name] = value.to_s }
    YAML.unsafe_load(ERB.new(File.read(PATH), trim_mode: "-").result)
  ensure
    saved&.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
  end
end

# What this instance says about itself on the About page (spec 051). It is built from a hash, so a spec decides each case without touching the
# process environment; `current` builds it from the real one, and the environment is read each time a page is drawn.
class InstanceInfo < Data.define(:version, :commit, :modifications, :modified_on, :contact, :source_url)
  REPOSITORY = "https://github.com/plainprogrammer/trucebearer".freeze
  VERSION_SHAPE = /\A\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?\z/
  COMMIT_SHAPE = /\A[0-9a-f]{40}\z/
  DATE_SHAPE = /\A(\d{4})-(\d{2})-(\d{2})\z/

  def self.current = build(ENV)

  # The build arguments count only as a pair (D2): a version or a commit that cannot be backed up is not kept.
  def self.build(env)
    read = ->(name) { env[name].to_s.split.join(" ").presence }
    version = read.("TRUCEBEARER_VERSION")
    commit = read.("TRUCEBEARER_COMMIT")
    published = version&.match?(VERSION_SHAPE) && commit&.match?(COMMIT_SHAPE)
    new(version: (version if published), commit: (commit if published),
        modifications: read.("TRUCEBEARER_MODIFICATIONS"),
        modified_on: parse_date(read.("TRUCEBEARER_MODIFIED_ON")),
        contact: read.("TRUCEBEARER_OPERATOR_CONTACT"),
        source_url: valid_url(read.("TRUCEBEARER_SOURCE_URL")))
  end

  def self.parse_date(text)
    match = DATE_SHAPE.match(text.to_s) or return nil
    Date.new(*match.captures.map(&:to_i))
  rescue Date::Error
    nil
  end

  def self.valid_url(text)
    uri = URI.parse(text.to_s)
    text if uri.is_a?(URI::HTTP) && uri.host.present? && uri.userinfo.nil? # never a link that carries a password or a token
  rescue URI::InvalidURIError
    nil
  end

  def published? = version.present?
  def modified? = modifications.present?
  def short_commit = commit[0, 12]
  def tag = "web-v#{version}"
  def tag_url = "#{REPOSITORY}/tree/#{tag}"
  def commit_url = "#{REPOSITORY}/commit/#{commit}"
  def ref = published? ? tag : "main"
  def file_url(path) = "#{REPOSITORY}/blob/#{ref}/#{path}"
  def trademarks_url = "#{REPOSITORY}/blob/main/TRADEMARKS.md"

  # D5: the project's repository is offered as the source only for an instance that reports no modifications.
  def source_link_url = source_url || (REPOSITORY unless modified?)
end

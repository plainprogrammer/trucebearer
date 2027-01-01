# The links an operator gives to their own privacy policy and terms of service. It reads those two settings and nothing else,
# because the footer of every page asks, and no other setting may stop a page from drawing
# (docs/behavior/about-and-self-hosting.md, "The operator's privacy policy and terms").
class OperatorPolicies < Data.define(:privacy_url, :terms_url)
  def self.current = build(ENV)

  def self.build(env)
    new(privacy_url: https_url(env["TRUCEBEARER_PRIVACY_URL"]), terms_url: https_url(env["TRUCEBEARER_TERMS_URL"]))
  end

  # The address on one line, or nil when it is not one to show. ASCII is checked first, because a value whose bytes are not text
  # cannot even be split into words.
  def self.https_url(value)
    text = value.to_s
    return unless text.ascii_only?

    text = text.split.join(" ")
    return if text.include?(" ") # two addresses pasted together; Ruby's parser lets a space through after a "?"

    uri = URI.parse(text)
    text if uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil? # never a link that carries a password or a token
  rescue URI::Error
    nil
  end
  private_class_method :https_url

  # Label and address of each one that is set, privacy first.
  def links = [ [ "Privacy policy", privacy_url ], [ "Terms of service", terms_url ] ].select { |_, url| url }
end

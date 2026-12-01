namespace :sign_in do
  desc "Print a sign-in link for an address: bin/rails sign_in:link EMAIL=you@example.org"
  task link: :environment do
    email = Account.normalize_email(ENV["EMAIL"])
    abort "Give an address: bin/rails sign_in:link EMAIL=you@example.org" unless Account.email_shaped?(email)

    # No code: a code is bound to the browser that asked, and nobody asked. The link works from any browser, once, for 15 minutes.
    _row, token, _code = SignInLink.issue!(email, with_code: false)
    host = SignInSettings.value("TRUCEBEARER_HOST")
    path = "/sign-in/link?token=#{ERB::Util.url_encode(token)}"
    puts host ? "https://#{host}#{path}" : path
    warn "TRUCEBEARER_HOST is not set, so only the path is printed. Put your site's address in front of it." unless host
  end
end

# Request-spec helpers for reading cookies and for comparing two responses (docs/behavior/secrecy.md, "The stranger response").
module ResponseHelpers
  def cookie_lines(response) = Array(response.headers["Set-Cookie"]).flat_map { |header| header.to_s.split("\n") }

  def cookie_line(response, name) = cookie_lines(response).find { |line| line.start_with?("#{name}=") }

  # What every stranger response is compared on (docs/behavior/secrecy.md, "The stranger response"): status, body, three headers, and the host_, seat_ and step_in_ cookie lines. The game id in a
  # cookie name is replaced by ID, and the session cookie is left out (its value differs on every response). The header's account
  # link ("Sign in" or "Account") is the same word in the body whatever the page is for, since an account can be signed in (spec 043).
  def comparable(response, id)
    cookies = cookie_lines(response).grep(/\A(?:host|seat|step_in)_/).map { |line| line.sub(id, "ID").sub(/=[^;]*/, "=VALUE") }.sort
    headers = %w[Content-Type Cache-Control Referrer-Policy].map { |name| response.headers[name] }
    body = response.body.gsub(/\s+/, " ").sub(%r{<a class="app-header__link" href="/(?:account|sign-in)">(?:Account|Sign in)</a>}, "ACCOUNT LINK")
    [ response.status, body, headers, cookies ]
  end
end

RSpec.configure { |config| config.include ResponseHelpers, type: :request }

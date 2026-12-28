# The one narrow way back from sign-in. The cookie holds a path built by server code and matching a target, whole.
module SignInReturn
  extend ActiveSupport::Concern

  RETURN_COOKIE = :sign_in_return
  TARGETS = {
    claim: %r{\A/games/[A-Za-z0-9]{12}/host-link(?:\?token=[A-Za-z0-9_-]{1,64})?\z},
    game: %r{\A/games/[A-Za-z0-9]{12}\z},
    account: %r{\A/account\z},
    new_game: %r{\A/games/new\z},
    invitation: %r{\A/invitation\?token=[A-Za-z0-9_-]{32}\z}
  }.freeze

  def self.return_path?(path) = path.is_a?(String) && TARGETS.each_value.any? { |pattern| pattern.match?(path) }

  private

  def store_return(path)
    return unless SignInReturn.return_path?(path)

    cookies.encrypted[RETURN_COOKIE] = { value: path, expires: 30.minutes.from_now, httponly: true, same_site: :lax,
                                         secure: !!(Rails.configuration.force_ssl || Rails.env.production?) }
  end

  # Whether the cookie already holds a path that still matches a target; reads it, deletes nothing.
  def return_stored? = SignInReturn.return_path?(cookies.encrypted[RETURN_COOKIE])

  # Reads and deletes the cookie, whatever it held; the path only if it still matches a target.
  def take_return
    path = cookies.encrypted[RETURN_COOKIE]
    cookies.delete(RETURN_COOKIE)
    path if SignInReturn.return_path?(path)
  end
end

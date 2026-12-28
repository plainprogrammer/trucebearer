# The invite-only setting is checked once, at boot. lib/ is autoloaded only after the initializers have run, so the file is required here,
# the way config/initializers/sign_in_settings.rb requires its own.
require_relative "../../lib/invite_only"

# A mistyped value stops the app with a clear message rather than leaving the instance open by accident.
InviteOnly.on?

# The native app setting is checked once, at boot. lib/ is autoloaded only after the initializers have run, so the file is required here,
# the way config/initializers/sign_in_settings.rb requires its own.
require_relative "../../lib/native_association"

# A malformed value stops the app with a clear message rather than serving a file Apple would refuse.
NativeAssociation.ios_app_id

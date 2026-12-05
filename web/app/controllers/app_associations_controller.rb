# The association file for the one iOS app the instance names. Like the navigation rules, it does not inherit ApplicationController, so
# it turns no browser away, reads no cookie and sets none: Apple's servers fetch it with no session
# (docs/behavior/native-shells.md, "The association file").
class AppAssociationsController < ActionController::Base
  # An instance that names no app has no such file, and the address is an ordinary 404: a RoutingError draws the page an unknown path gets.
  # The router strips a trailing slash before the action runs, so the address as the client sent it is checked here.
  def show
    app_id = NativeAssociation.ios_app_id
    raise ActionController::RoutingError, "Not Found" unless app_id && request.original_fullpath.split("?", 2).first == NativeAssociation::FILE_PATH

    body = JSON.generate(NativeAssociation.ios_association(app_id))
    # `fresh_when` is not used: its etaggers read the flash, which loads the session and can set a cookie on a public response.
    expires_in 5.minutes, public: true
    response.weak_etag = body
    request.fresh?(response) ? head(:not_modified) : render(json: body)
  end
end

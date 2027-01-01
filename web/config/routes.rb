Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Development and test only. See config.x.styleguide. Never linked from any page.
  constraints(->(_request) { Rails.configuration.x.styleguide }) do
    get "styleguide" => "styleguide#show"
  end

  # The About page. Unconditional: no setting removes it.
  get "about" => "about#show", as: :about, format: false

  # Games and joining.
  get "games/new", to: "games#new", as: :new_game
  post "games", to: "games#create"

  scope "games/:public_id", constraints: { public_id: %r{[^/]+} }, format: false do
    get "/", to: "games#show", as: :game
    get "host", to: "hosts#show", as: :game_host
    get "history", to: "histories#show", as: :game_history # every seat and the host, never a stepped-in page
    # The board map, a seat's alone. The image's address carries the fingerprint of what it draws, matched in the controller,
    # so a stale or made-up one reaches the same access check as any other.
    get "board", to: "board_maps#show", as: :game_board
    get "board/:fingerprint.svg", to: "board_maps#image", as: :game_board_image, constraints: { fingerprint: %r{[^/]+} }
    get "host-link", to: "host_links#show", as: :game_host_link
    post "host-link", to: "host_links#create"
    get "seat-link", to: "seat_links#show", as: :game_seat_link
    post "seat/claim", to: "seat_claims#create", as: :game_seat_claim # a guest claims the seat their cookie holds, with their account
    get "host/close", to: "closings#show", as: :game_close
    post "host/close", to: "closings#create"
    get "host/retire", to: "retirements#show", as: :game_retire
    post "host/retire", to: "retirements#create"
    get "host/seats/:power/reissue", to: "reissues#show", as: :game_reissue
    post "host/seats/:power/reissue", to: "reissues#create"
    get "host/seats/:power/qr", to: "reissues#qr", as: :game_seat_qr

    # Stepping into another seat. The confirmation and the record carry the phase number, as the reveal does.
    get "host/seats/:power/phases/:number/step-in", to: "step_ins#show", as: :game_step_in, constraints: { number: %r{[^/]+} }
    post "host/seats/:power/phases/:number/step-in", to: "step_ins#create", as: nil, constraints: { number: %r{[^/]+} }
    delete "host/seats/:power/step-in", to: "step_ins#destroy", as: :game_leave_step_in
    get "host/seats/:power/phases/:number/orders", to: "seat_orders#show", as: :game_step_in_orders, constraints: { number: %r{[^/]+} }
    put "host/seats/:power/phases/:number/orders", to: "seat_orders#update", constraints: { number: %r{[^/]+} }
    get "host/seats/:power/phases/:number/orders/:province", to: "order_pickers#show", as: :game_step_in_picker,
                                                             constraints: { number: %r{[^/]+}, province: %r{[^/]+} }

    # A seat's flag that the board does not match the table. The number is the phase the form was drawn for.
    post "phases/:number/board-flag", to: "board_flags#create", as: :game_board_flag, constraints: { number: %r{[^/]+} }

    # The host dismisses one open flag, by its id. The number is the phase the banner was drawn for.
    post "host/phases/:number/board-flags/:id/dismiss", to: "board_flag_dismissals#create", as: :game_dismiss_board_flag,
                                                         constraints: { number: %r{[^/]+}, id: %r{[^/]+} }

    # Phases. A phase number is matched strictly in the controller, so a dot in it is a stranger, not a 404 page.
    get "phases/:number/orders", to: "seat_orders#show", as: :game_seat_orders, constraints: { number: %r{[^/]+} }
    put "phases/:number/orders", to: "seat_orders#update", constraints: { number: %r{[^/]+} }
    get "phases/:number/orders/:province", to: "order_pickers#show", as: :game_order_picker,
                                           constraints: { number: %r{[^/]+}, province: %r{[^/]+} }
    # Results of a revealed phase. An open, later or unknown phase is the stranger response.
    get "phases/:number/results", to: "results#show", as: :game_seat_results, constraints: { number: %r{[^/]+} }
    get "host/phases/:number/results", to: "host_results#show", as: :game_host_results, constraints: { number: %r{[^/]+} }
    # The results a reopening replaced: the last segment is the reopening's number among its phase's, 1 for the first.
    get "phases/:number/replaced/:reopening", to: "replaced_results#show", as: :game_replaced_results,
                                              constraints: { number: %r{[^/]+}, reopening: %r{[^/]+} }
    get "host/phases/:number/reveal", to: "reveals#show", as: :game_reveal, constraints: { number: %r{[^/]+} }
    post "host/phases/:number/reveal", to: "reveals#create", as: nil, constraints: { number: %r{[^/]+} }
    # The host takes back the latest reveal. The number is the phase to reopen, as a reveal's is.
    get "host/phases/:number/reopen", to: "reopenings#show", as: :game_reopen, constraints: { number: %r{[^/]+} }
    post "host/phases/:number/reopen", to: "reopenings#create", as: nil, constraints: { number: %r{[^/]+} }
    # The host ends the game by a draw the table agreed. The number is the latest revealed phase, the phase the draw follows.
    get "host/phases/:number/draw", to: "draws#show", as: :game_draw, constraints: { number: %r{[^/]+} }
    post "host/phases/:number/draw", to: "draws#create", as: nil, constraints: { number: %r{[^/]+} }

    # The host's position editor. Host only; the phase number is matched in the controller, as the reveal's is.
    scope "host/phases/:number/position", constraints: { number: %r{[^/]+} } do
      get "/", to: "positions#show", as: :game_position
      get "units/new", to: "position_units#new", as: :new_game_position_unit
      post "units", to: "position_units#create", as: :game_position_units
      get "units/:province", to: "position_units#show", as: :game_position_unit, constraints: { province: %r{[^/]+} }
      patch "units/:province", to: "position_units#update", constraints: { province: %r{[^/]+} }
      delete "units/:province", to: "position_units#destroy", constraints: { province: %r{[^/]+} }
      get "owners", to: "position_owners#show", as: :game_position_owners
      put "owners", to: "position_owners#update"
      get "date", to: "position_dates#show", as: :game_position_date
      put "date", to: "position_dates#update"
    end
  end

  get "join", to: "joins#index", as: :join
  post "join", to: "joins#create"
  get "join/:code", to: "joins#show", as: :join_game, constraints: { code: %r{[^/]+} }, format: false
  post "join/:code/seat", to: "join_seats#create", as: :join_seat, constraints: { code: %r{[^/]+} }, format: false

  # Signing in and accounts. Passkeys, the emailed link and the typed code; every route here is
  # classified in spec/support/secrecy_routes.rb and none shows an order.
  get "sign-in", to: "sign_ins#show", as: :sign_in, format: false
  scope "sign-in", format: false do
    post "email", to: "sign_in_emails#create", as: :sign_in_email
    get "check", to: "sign_in_checks#show", as: :sign_in_check
    post "code", to: "sign_in_codes#create", as: :sign_in_code
    post "again", to: "sign_in_agains#create", as: :sign_in_again
    post "passkey/options", to: "passkey_sign_ins#options", as: :sign_in_passkey_options, defaults: { format: :json }
    post "passkey", to: "passkey_sign_ins#create", as: :sign_in_passkey, defaults: { format: :json }
    get "link", to: "sign_in_links#show", as: :sign_in_link
    post "link", to: "sign_in_links#create"
  end
  # The admin area. Only an account the admins:add rake task marked gets anything but the stranger response; an id is any one
  # segment, so a bad one is answered by the app and not by Rails' own page.
  scope "admin", module: "admin", format: false do
    get "/", to: "home#show", as: :admin
    get "invitations", to: "invitations#index", as: :admin_invitations
    get "invitations/new", to: "invitations#new", as: :new_admin_invitation
    post "invitations/email", to: "invitation_emails#create", as: :admin_invitation_email
    get "invitations/link", to: "invitation_links#show", as: :admin_invitation_link
    post "invitations/link", to: "invitation_links#create"
    get "invitations/:id/withdraw", to: "invitation_withdrawals#show", as: :admin_invitation_withdraw, constraints: { id: %r{[^/]+} }
    post "invitations/:id/withdraw", to: "invitation_withdrawals#create", constraints: { id: %r{[^/]+} }
    get "invitations/:id/delete", to: "invitations#delete", as: :delete_admin_invitation, constraints: { id: %r{[^/]+} }
    delete "invitations/:id", to: "invitations#destroy", as: :admin_invitation, constraints: { id: %r{[^/]+} }
    get "hosts", to: "hosts#index", as: :admin_hosts
    get "hosts/:id/remove", to: "hosts#remove", as: :remove_admin_host, constraints: { id: %r{[^/]+} }
    delete "hosts/:id", to: "hosts#destroy", as: :admin_host, constraints: { id: %r{[^/]+} }
    get "games", to: "games#index", as: :admin_games
  end

  # The page an invitation link opens, and the accept it posts.
  get "invitation", to: "invitation_acceptances#show", as: :invitation, format: false
  post "invitation", to: "invitation_acceptances#create", format: false
  get "account", to: "accounts#show", as: :account, format: false
  patch "account", to: "accounts#update", format: false
  # Deleting the signed-in account: the confirmation, the code that proves it is the person, and the deletion.
  get "account/delete", to: "account_deletions#show", as: :account_delete, format: false
  post "account/delete", to: "account_deletions#create", format: false
  get "account/delete/code", to: "account_deletion_codes#show", as: :account_delete_code, format: false
  post "account/delete/code", to: "account_deletion_codes#create", format: false
  scope "account", format: false do
    get "passkeys/new", to: "passkeys#new", as: :new_account_passkey
    post "passkeys/options", to: "passkeys#options", as: :account_passkey_options, defaults: { format: :json }
    post "passkeys", to: "passkeys#create", as: :account_passkeys, defaults: { format: :json }
    get "passkeys/:id/remove", to: "passkeys#remove", as: :remove_account_passkey, constraints: { id: /\d+/ }
    get "passkeys/:id/rename", to: "passkeys#rename", as: :rename_account_passkey, constraints: { id: /\d+/ }
    patch "passkeys/:id", to: "passkeys#update", constraints: { id: /\d+/ }
    delete "passkeys/:id", to: "passkeys#destroy", as: :account_passkey, constraints: { id: /\d+/ }
    # Releasing a claimed seat: a seat is named by its game's public id, which is unique for an account.
    get "seats/:public_id/release", to: "seat_releases#show", as: :release_account_seat, constraints: { public_id: %r{[^/]+} }
    delete "seats/:public_id", to: "seat_releases#destroy", as: :account_seat, constraints: { public_id: %r{[^/]+} }
  end
  delete "session", to: "sessions#destroy", as: :session, format: false
  delete "session/others", to: "other_sessions#destroy", as: :other_sessions, format: false

  root "home#index"

  # The web app manifest, served as JSON from /manifest.json by the framework's PWA controller.
  get "manifest.json" => "rails/pwa#manifest", as: :pwa_manifest, defaults: { format: :json }, format: false
  # The navigation rules the native shell may fetch, versioned by the shape it reads (docs/behavior/native-shells.md, "The address").
  get "native/path-configuration/v1.json" => "native_path_configurations#show", as: :native_path_configuration_v1, defaults: { format: :json }, format: false
  # The file that lets a native app use this instance's passkeys and open its links, served only when the instance names an app
  # (docs/behavior/native-shells.md, "The association file"). The literal address, no format suffix, as Apple requires.
  get ".well-known/apple-app-site-association" => "app_associations#show", as: :apple_app_site_association, format: false
  # No service worker, on purpose: nothing registers one, and this route stays out until a spec decides what the app may do offline.
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  # root "posts#index"
end

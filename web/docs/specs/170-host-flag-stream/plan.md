# Plan 170: Push board flags live to the host page

Spec: `spec.md` (v1.1.0, approved). Working document, deleted with the spec by the shipping pull request. All commands run in `web/`. One test run at a time. Test first: each step writes the failing spec, sees it fail for the right reason, then writes the code.

## Files

**Create**
- `app/channels/application_cable/connection.rb`: identifies `account_id`, never rejects.
- `app/channels/host_flags_channel.rb`: the third channel.
- `spec/channels/application_cable_connection_spec.rb`, `spec/channels/host_flags_subscription_spec.rb`
- `spec/models/host_flags_broadcast_spec.rb`: when the broadcast is and is not sent, and the marker.
- `spec/requests/host_flags_stream_spec.rb`: who carries the name; marker equals the drawn flags; the `data-turbo` opt-outs.
- `spec/system/host_flags_live_spec.rb`, `spec/system/host_flags_media_spec.rb` (`media: true`)

**Change**
- `app/models/game.rb`: `hosted_by?(account_id)`, `open_flag_marker`, `broadcast_host_flags_refresh`; rename `results_refresh_message` to `refresh_message`; call the broadcast from `flag_board!`, `dismiss_board_flag!`, `edit_position!` (the last needs to know whether a flag ended: `BoardFlag.end_open!` returns the number it ended).
- `app/models/board_flag.rb`: `end_open!` returns the count of flags ended (grep first for any reader of its value).
- `app/channels/results_channel.rb`: the renamed method only.
- `app/views/hosts/show.html.erb`: the stream element, after `@flags` is built.
- `app/views/board_flags/_drift_flag.html.erb`: the Dismiss button's form opts out of Turbo.
- `app/views/sign_in_checks/show.html.erb` (code form), `app/views/sign_in_links/show.html.erb` (link form), `app/views/accounts/show.html.erb` (Sign out): `data-turbo="false"`.
- `app/javascript/controllers/passkey_controller.js`: sign-in navigates with `location.replace`; registering is untouched.
- `app/controllers/concerns/authentication.rb`: the header comment (three readers now).
- Existing specs the design inverts or that name the renamed method (spec FR-8, found by grep for `broadcast_stream_to`, `results_refresh_message`, `two streams`, `ResultsChannel` and `seat_status` in `spec/`): `spec/models/status_broadcast_scan_spec.rb`, `spec/requests/board_flag_secrecy_spec.rb` (the "sends nothing over the cable" example and the renamed method), `spec/requests/results_stream_spec.rb` (the exact sources of the host page), `spec/requests/order_secrecy_spec.rb` (the two `contain_exactly` pairs, at both places), `spec/support/secrecy_routes.rb` (the `MOUNT /cable` row's reason), and the renamed-method mentions in `spec/models/game_name_scan_spec.rb`, `spec/models/game_draw_spec.rb`, `spec/models/draw_boundary_spec.rb`, `spec/requests/draw_spec.rb`, `spec/channels/results_subscription_spec.rb`, `spec/system/reveal_results_spec.rb`. Step 7 re-greps and lists anything else before it is closed.
- Docs, in the last step: `docs/behavior/live-updates.md`, `secrecy.md`, `access.md`, `board.md` (the "Board drift flags" section only: the #200 worker edits the position-editor section), `web/README.md` (cable origins), `CHANGELOG.md`. The spec folder is deleted.

## Steps (one commit each)

1. **Rename `results_refresh_message` to `refresh_message`.** Pure rename across `app/` and `spec/`. Proof: `bundle exec rspec spec/models spec/channels spec/requests/draw_spec.rb spec/requests/board_flag_secrecy_spec.rb` is as green as before.
2. **The connection.** First failing spec: a signed `account_session` cookie for a live session connects with that `account_id`; no cookie, unsigned, another key's, tampered, unknown token and an expired session connect with nil and are not refused; connecting leaves `last_seen_at` unchanged. Then `ApplicationCable::Connection`.
3. **Game predicates and marker.** First failing spec (`host_flags_broadcast_spec.rb`, model part): `hosted_by?` is false for nil and for a game with no host account, true only for the host account's id; `open_flag_marker` is `"0"` with no open flag, the ascending ids joined by `-` with some, and nil for an over game; ended flags and flags of a revealed phase are not in it. Then the methods; `host_access_scan_spec` stays green (the predicate lives in `game.rb`).
4. **The broadcast and its three senders.** First failing spec: exactly one `broadcast_stream_to(:host_flags, public_id, content: refresh_message)` for a flag raised, for a dismissal that ended a flag, and for an edit that ended one or several flags; none for a repeat flag, a flag on a revealed or removed phase, an over game, a dismissal of a cleared flag, a refused edit, an edit that ends none, a reveal, a reopening and a draw; a raising cable call does not fail the write and logs one warning with the class only; it follows the commit. Then the code.
5. **The channel.** First failing spec: every proof of AC-2.x (host confirmed and streams; a connection with no account holding the real name rejected; a signed-in non-host; the host of another game; another game's name; the malformed and foreign names; a game with no host account; a marker mismatch gets exactly one refresh, a current one none; every transmission and broadcast byte-equal to the refresh). Then `HostFlagsChannel`.
6. **The host page.** First failing request spec: the host page of an open game carries one `HostFlagsChannel` source whose verified name is `host_flags:<id>:<marker>`, the marker equal to the ids of the banners drawn in any order; no other response carries it (seat page, reveal screen, stepped-in page, over game's host page, stranger responses, headers, JSON, flashes); the status and results sources are unchanged. Update the existing request specs that list sources. Then the view.
7. **The scans and the old-rule specs.** Update `status_broadcast_scan_spec.rb`: three channel files, the `broadcast_` lookahead, the `transmit` and `stream_from` counts, the new broadcast's three callers, the channel names no order, submission or render, and only the connection file reads the `account_session` cookie outside the access concern. Update the `MOUNT /cable` reason and the other specs listed under Files. Then run `grep -rn "two streams\|two channel\|channels read no account\|not_to receive(:broadcast_stream_to)" spec app docs` and add any hit to the list. Run `host_access_scan_spec` and `spec/docs`.
8. **Full loads on session changes.** First failing request or view spec: the three forms and the Dismiss button carry `data-turbo="false"`; the passkey controller source navigates with `location` for sign-in. Then the edits. **Proof that the sign-in specs stay green:** run `bundle exec rspec spec/requests/sign_in* spec/requests/passkey_sign_in_spec.rb spec/requests/sessions* spec/system/sign_in* spec/system/passkey_sign_in_spec.rb spec/system/host_accounts*` before and after, and read each system spec that submits one of the forms or taps Sign out for an assumption about a Turbo response (a `turbo-frame`, a stream, or a flash that survives a redirect). A `data-turbo="false"` form is a normal form post and redirect, so requests specs are unchanged; the system specs now see a full load.
9. **System specs.** `host_flags_live_spec.rb` with `with_viewport(360)`: AC-5.1 (a seat in a second session flags; the host's banner appears without a reload), 5.2 (another host session dismisses; an edit ends one), 5.3 (consumer closed through the module turbo-rails exports, as `catch_up_spec.rb` does, then reopened: the banner appears; a current page re-renders nothing), 5.4 (guest seat page, signed in by the code form, then the host page: the stream element becomes `connected`, and a new flag shows live), 5.5 (a seat browser with the host's stream element injected is never `connected`), 5.7 (dismiss on the same phone: the "Dismissed" banner is still there after two seconds), 6.2 (passkey sign-in with the virtual authenticator of the passkey system spec) and 6.3 (after sign-out an injected element never connects). Then `host_flags_media_spec.rb`.
10. **Docs.** Fold the spec into the five documents, with no D, FR or AC numbers; delete `docs/specs/170-host-flag-stream/`; add the `CHANGELOG.md` line. `spec/docs` passes (retired specs, doc pointers, design system).
11. **Merge main, then the whole suite and `bin/rubocop`.** Push the draft pull request, run `bin/pr-media --only spec/system/host_flags_media_spec.rb <N>`, put the Markdown under "Screenshots", get the Opus implementation review, record it in the description, mark ready after CI is green.

## Commands that prove each "Done when" item

- Host-only stream; a seat cannot subscribe: `bundle exec rspec spec/channels/host_flags_subscription_spec.rb spec/channels/application_cable_connection_spec.rb spec/system/host_flags_live_spec.rb -e "never connected"`
- A new flag, a dismissal and an ending update the banner live: `bundle exec rspec spec/system/host_flags_live_spec.rb spec/models/host_flags_broadcast_spec.rb`
- Nothing else leaked or changed: `bundle exec rspec spec/requests/order_secrecy_spec.rb spec/requests/results_stream_spec.rb spec/requests/board_flag_secrecy_spec.rb spec/models/status_broadcast_scan_spec.rb spec/models/host_access_scan_spec.rb`
- Decision recorded; "No live push" replaced; spec retired: `grep -n "No live push" docs/behavior/board.md` prints nothing, `bundle exec rspec spec/docs`, and `ls docs/specs` has no `170-*` folder.
- Everything: `bundle exec rspec` (one run) and `bin/rubocop`.

## Risks to watch

- The system specs use the in-process test adapter, so they prove Turbo and the page, not Solid Cable's delivery or its subscribe window; the docs say so.
- `end_open!` returning a count changes a method whose result may be read elsewhere: grep before editing.
- If `identified_by` with a nil value misbehaves in the channel test helpers, `stub_connection(account_id: nil)` is the fallback in specs.
- The #200 worker is editing `board.md`'s position-editor section; merge `origin/main` before the push and keep both sides.

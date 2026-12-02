# Feature 170: Push board flags live to the host page

**Status:** Approved
**Version:** 1.1.0 (after review round 1)
**Created:** 2026-12-02
**Issue:** #170
**Branch:** `web/170-host-flag-stream`

This is a working document. The pull request that ships the feature folds its lasting rules into `docs/behavior/live-updates.md`, `secrecy.md`, `access.md` and `board.md` (replacing "No live push, and why") and deletes this folder.

## Problem statement

A board flag ("This doesn't match the table", `board.md`, "Board drift flags") shows on the host page only when the page is next loaded. A host at the table can miss a flag until they reload, and a flag that is dismissed or ended by a board edit on another phone stays on screen as a banner that is no longer true. The two cable streams the app has cannot carry a flag: each is game-wide, its signed name is drawn on every seat's page, and each channel accepts any holder of the name. A flag, or the fact that a seat raised one, must not reach a seat.

## Goals

- A new flag, a dismissal and an ending by a board edit each update every open host page of that game, without a reload.
- Only the game's host can subscribe to the stream that does it. A seat cannot, even holding a copy of the host page's signed name.
- Nothing secret is on the wire: the note, the power, the time and the count of flags stay on the page, drawn by the page's own authorized request.
- A host phone that slept or lost its connection is caught up when it resubscribes, as the two existing streams are.
- The decisions are recorded where the next reader looks: `live-updates.md`, `secrecy.md`, `access.md` and `board.md`.

## Non-goals

- The note, the power or the count on the wire (D2).
- A live update of the reveal screen, which also draws flag blocks (`board.md`, "The reveal warning", keeps saying there is no live push to an open reveal screen), of a seat page, of the history, or of a stepped-in page. Only the host page subscribes.
- A push to a seat that its flag was dismissed or ended. The seat page reads that when it is drawn, as before.
- Notifications outside the page (push notifications, sounds, the badge).
- A change to the two existing streams, their channels or their proofs.
- Any change to who may flag, dismiss or edit, to a flag's lifecycle, or to the rules engine.

## Decisions

**D1. A third stream, `host_flags:<public id>`, with its own channel.** The status stream's payload is proved to be exactly the seven rows, and the results stream carries only "a phase was revealed" (`live-updates.md`). Adding flags to either would change a proof, and both names are on every seat's page. A stream of its own means the name that carries the news appears on exactly one response, the host page.

**D2. The stream sends a content-free refresh, not the flag.** The message is the same one the reveal sends, `<turbo-stream action="refresh"></turbo-stream>` with no request id, built by the one method that builds it. Each host page that receives it reloads itself through its own request, so the host check, the `no-store` header and the one partial that draws a flag decide what appears, and a morph keeps the scroll position and focus. Why not stream the flag block: it would be a second rendering path to prove, it would put the player's note (the one free-text field in the app) on the wire, and a payload would have to be re-proved for every change to the banner. The cost is one more request per event for each open host page, at most a handful of events per phase. Streaming only "a power and a time" was rejected for the same reason: the fact that France flagged is exactly what a leak must not show (`board.md`, "No live push, and why", before this change).

**D3. Host access is proven by the cable connection, not by the name alone. (Recommended: option a.)** Two options were weighed.

- **(a) The connection reads the account session and the channel checks the game's host on subscribe.** The cable connection identifies the account behind the `account_session` cookie (the browser sends cookies with the socket handshake; the cookie is `HttpOnly`, `SameSite=Lax`, signed). It never refuses a connection: a guest or a signed-out browser connects with no account, as before, so the two existing streams are unchanged. `HostFlagsChannel` accepts a subscription only when the signed name verifies and the connection's account is the game's host account. The name is still needed to say which game, but it is not the capability.
- **(b) A host-only name accepted by holding it, nothing read from the account.** Simpler: no connection class, no staleness rule (below), and `access.md`'s rule that channels read no account stays true. What a leaked or copied name would expose, given a content-free refresh: that "a flag was raised, dismissed or ended in this game, and when" (the time of each event) to the holder, and nothing else; no power, no note, no count. A seat that copied the name from a host's screen, or a stranger who saw a screenshot of page source, could then watch the host's flag activity for as long as the app's secret key base stays the same (Turbo's verifier has no expiry).

Chosen: (a). The Issue says "only a request that holds the game's host access can subscribe", and (b) lets a seat subscribe with a copy. The price of (a) is the documented rule that "the channels read no account" (`access.md`, "Accounts and signing in" and "The host"), which this feature changes: **the cable connection becomes the third reader of the account session, after `host?` and `seat_of`, and it reads it for identification only.** The seat and step-in cookies are still never read by the cable, because they are named per game and a connection cannot know which game a subscription means; the account cookie is one cookie for every game, which is why it can be read at connect time.

**D4. The name carries the ids of the flags the page was drawn with.** The signed name is `host_flags:<public id>:<marker>` where `<marker>` is the ascending ids of the open flags the page drew, joined by `-`, or `0` when it drew none. The channel streams from `host_flags:<public id>` (every broadcast is unchanged by the marker). On subscribe, it compares the name's marker with the game's current marker, and transmits the same refresh when they differ. This is the catch-up, and it is the same shape as the results name carrying a phase number. The marker holds flag row ids: sequential database ids, which are already on the host page in the Dismiss route, and the name appears only on that page. At most seven flags can be open in a phase (one for each seat), so the marker is short.

**D5. Which writes send.** After the commit, from the three places that change the set of open flags: `Game#flag_board!` (a row was written), `Game#dismiss_board_flag!` (only when it ended a flag), and `Game#edit_position!` (only when the edit ended at least one flag). A refused write, a repeat flag, a stale request, and an edit that ends no flag send nothing. A reveal, a reopening and a draw already refresh every page that subscribes to the results stream, and a flag's openness follows the open phase, so they send nothing here. A failed cable call is rescued with one warning that names the exception class only, as the other two broadcasts do; the change has been committed.

**D5a. The dismissing phone's own page is not refreshed by its own broadcast.** The dismissal redirects to the host page with a flash ("Dismissed France's flag. The board is unchanged."), and that page subscribes. Its own broadcast, delivered a moment later, would refresh it again, fetch it with the flash already used, and wipe the sentence. Turbo's own guard (ignore a refresh that carries the request id of this client's recent request) is gone, because the message carries no request id (D2). So the Dismiss button opts out of Turbo (`data-turbo="false"`): the old document is left by a full load, its subscription ends, and the new document subscribes after the message was written. In production a new subscription hears nothing written before it started, and in the test adapter the message is delivered at once to the subscribers that exist, which no longer includes the old page. Nothing else redirects to the host page after a flag event: a seat's flag returns to the seat page, and an edit returns to the editor. Allowing a validated request id on this stream was rejected: it would put a client-chosen string on the wire and make the message differ from the reveal's.

**D6. A browser that signs in or out reaches the next page by a full load.** An open socket keeps the account it was identified with at its handshake. Turbo Drive keeps one socket across visits, so a phone that opened a seat page as a guest and then signed in by a Turbo visit would keep an anonymous socket and the host page's subscription would be rejected until a reload. So every response that starts or ends an account session is reached by a full page load: the code form, the link form and the sign-out button opt out of Turbo (`data-turbo="false"`), and the passkey controller navigates with `location` instead of `Turbo.visit`. A new document makes a new socket, with the new cookie. Why not `turbo-visit-control: reload` on the host page: Turbo applies it to a refresh as well, so every flag refresh would become a full reload and lose the morph. What stays accepted, each with the same reason (what such a socket can receive is the content-free refresh, and the page it triggers is authorized as any load): a socket identified before its session ended elsewhere (sign out of other devices, removing a passkey, the 30-day expiry, a host reassigned) keeps its subscription until the page is left or reloaded; and a tab that was open as a guest when the emailed link signed the browser in from another tab keeps an anonymous socket, so its host page is correct as loaded and not live until it is reloaded (the new tab the link opened is a new document and is live). Only the passkey sign-in path changes in the passkey controller; registering a passkey does not change the session.

## Functional requirements

- **FR-1 The connection.** `ApplicationCable::Connection` identifies `account_id` from the signed `account_session` cookie through `Session.find_live`, and sets it to nil when the cookie is absent, forged, unsigned, tampered, expired or unknown. It never rejects a connection and writes nothing (it does not touch the session's last-seen time).
- **FR-2 The channel.** `HostFlagsChannel < Turbo::StreamsChannel` accepts a subscription only when all hold: the signed name verifies; its value is a string matching `\Ahost_flags:(<id>):(0|[1-9]\d*(?:-[1-9]\d*)*)\z` anchored at both ends, `<id>` being the shape of a public id; the game exists; the connection has an account and it is the game's host account (a game with no host account has no host, so nil is never a match). Otherwise it rejects and transmits nothing. The host test is one predicate of `Game` (the channel never names `host_account_id`: the host-column scan lists the files that may), and the stream name is built from the verified name's own captures, so no quoted `host_` string appears in the channel (the host-cookie naming scan matches one).
- **FR-3 Streaming and catch-up.** An accepted subscription streams from `host_flags:<public id>` and transmits the refresh once when the name's marker differs from the game's current marker. A marker that is not the current one covers a flag raised, dismissed or ended after the page was drawn, an open phase that changed, and a game that has ended (an over game has no current marker: the method returns nil, which no name's marker equals, so a page drawn while the game was open is refreshed). The current marker is read from the open phase's open flags by one method of `Game`; the channel names no order, submission or saved order.
- **FR-4 The broadcast.** `Game#broadcast_host_flags_refresh` sends the one refresh message to `host_flags:<public id>`, after commit, from the three places in D5 only, rescued as D5 says. The refresh message has one builder shared by the two senders of a refresh (the results broadcast and this one) and the two channels that catch a subscriber up: the existing `Game#results_refresh_message` is renamed `refresh_message`, with `ResultsChannel`, the scan and the specs that name it following. Behaviour of the results stream and its channel does not change.
- **FR-5 The host page.** The host page of an open game draws the signed name (marker from the flags it drew, in the same request) with `turbo_stream_from :host_flags, game.public_id, marker, channel: HostFlagsChannel` (the morph refresh setting comes from the results partial the page already renders, and is not repeated, because setting it twice duplicates the meta tags). The name is in no other response: not a seat page, the reveal screen, a stepped-in page, the host page of an over game, a stranger response, a header, a JSON body or a flash. The host page already sends `no-store`.
- **FR-6 Words.** No new words, component, colour or glyph. A banner that appears is the existing warning banner (`role="alert"`, so a screen reader announces it); one that is removed simply goes.
- **FR-7 Session changes load fully.** The code form, the link form, the sign-out button and the passkey controller's sign-in each end in a full page load (D6). The Dismiss button opts out of Turbo (D5a).
- **FR-8 Secrecy proofs and the specs that change.** See the acceptance criteria. The source scan allows `app/channels/host_flags_channel.rb` as the third file that may transmit, stream, and name the Turbo streams channel (only as its parent), and allows `app/channels/application_cable/connection.rb` to read the account cookie. These existing checks assert what this feature changes, and change with it (the plan lists each edit): `spec/models/status_broadcast_scan_spec.rb` (the channel list, the `broadcast_` lookahead, the `transmit` and stream counts, the message names), `spec/requests/board_flag_secrecy_spec.rb` (the example that a flag and a dismissal send nothing over the cable), `spec/requests/results_stream_spec.rb` (the exact stream sources of the host page), `spec/requests/order_secrecy_spec.rb` (the two name and channel pairs on a page), `spec/support/secrecy_routes.rb` (the note that the app has two streams), and the comment in `app/controllers/concerns/authentication.rb` that says no stream reads the session.

## Acceptance criteria

**Connection**
- AC-1.1 A cookie that verifies for a live session identifies its account; no cookie, an unsigned value, a value signed with another key, an unknown token and an expired session identify nobody; none of them refuses the connection.
- AC-1.2 Connecting writes nothing (the session's last-seen time is unchanged).

**Channel proofs (channel specs)**
- AC-2.1 The game's host account, with the name for its game and the current marker, is confirmed, streams from `host_flags:<public id>` and is sent nothing.
- AC-2.2 A seat (a connection with no account) holding the real host name is rejected and sent nothing. So is a signed-in account that is not the host, and a connection whose account is the host of another game.
- AC-2.3 A name for another game is rejected for the host of this one, and the name for this game is rejected for the host of another.
- AC-2.4 Rejected, with nothing transmitted: an unsigned name, a name signed with another key, no name, a verified name for another stream (the status name, the results name, the game's general stream), a name with no marker, a marker with a leading zero, a trailing `-`, a non-digit, or a trailing newline, a name for a game that does not exist, an id with a suffix, and values that are not strings.
- AC-2.5 A game with no host account (a playtest game not yet claimed) rejects every subscription, including one from a connection with no account.
- AC-2.6 A marker that differs from the current one gets exactly one refresh (a flag raised after the page; a flag dismissed after the page; the game ended); a current marker gets none. The marker `0` is current when no flag is open.
- AC-2.7 Every transmission and every broadcast is byte for byte `<turbo-stream action="refresh"></turbo-stream>`: one attribute, no child, whatever the flags' notes, powers or counts are.

**Broadcast**
- AC-3.1 Raising a flag broadcasts once to `host_flags:<public id>`, after the commit. A repeat flag, a flag on a revealed or removed phase and a flag in an over game broadcast nothing.
- AC-3.2 A dismissal that ends a flag broadcasts once. A dismissal of a flag that is already ended, a stale one, and a refused one broadcast nothing.
- AC-3.3 A board edit that ends a flag broadcasts once, however many flags it ends; an edit that ends none, and a refused edit, broadcast nothing.
- AC-3.4 A reveal, a reopening and a draw send nothing to this stream.
- AC-3.5 A failed cable call does not fail the write, and logs one warning with the exception class only.
- AC-3.6 The scan spec fails if anything other than `flag_board!`, `dismiss_board_flag!` and `edit_position!` calls the broadcast, if a fourth file transmits or streams, or if the channel names an order, a submission or a render.

**Pages**
- AC-4.1 The host page of an open game carries the stream element with the name for its flags; no other response does (the invariance sweep and a response scan for the name, as for the two other names). The seat page, the reveal screen, a stepped-in page and an over game's host page do not.
- AC-4.2 A marker in the page's name equals the ids of the banners the page drew, whatever order the banners are in.
- AC-4.3 The invariance sweep still holds: the host page is the same for each viewer other than England after England changes its orders (the name depends on flags only).

**Live behaviour (system specs, phone width)**
- AC-5.1 A host page open at 360 px shows a banner for a flag a seat raises in another session, without a reload, and the banner's words are the page's own.
- AC-5.2 The banner goes when another host phone dismisses the flag, and when a board edit ends it.
- AC-5.3 A host phone whose socket was closed while a flag was raised shows the banner when the socket comes back; a phone whose page is current has nothing re-rendered.
- AC-5.4 A browser that opens a seat page as a guest, signs in as the host by the code form without a reload step in between, and opens the host page has a live subscription (the stream element becomes connected) and sees a new flag live.
- AC-5.5 A seat's browser that somehow holds the host page's stream element (injected in the page) is never connected.
- AC-5.6 Capture: a media-tagged system spec records the phone-width host page, the banner appearing after a seat flags, and a short GIF of it.

- AC-5.7 After the host dismisses a flag on the same phone, the "Dismissed France's flag. The board is unchanged." banner is still shown after the refresh debounce window (more than a second) has passed.

**Session changes**
- AC-6.1 The code form, the link form and the sign-out button carry `data-turbo="false"`, the passkey controller navigates with `location` after a sign-in, and the host page's Dismiss button carries `data-turbo="false"`.
- AC-6.2 After a passkey sign-in (the virtual authenticator of the passkey system spec) the host page's stream element becomes connected.
- AC-6.3 After signing out, a stream element injected into the page is never connected.

## Error scenarios

- A flag raised between the page's render and its subscribe: the marker differs, one refresh is sent, the page is drawn again with a current marker, and the next subscribe sends nothing. A refresh cannot loop: the page it fetches draws the marker it holds.
- The host's phone offline during an event: it shows the old page until it reconnects and is refreshed (AC-5.3), or is reloaded. A phone that misses the message while mid-navigation (Turbo drops a refresh then) is corrected by the next load, and the new page's subscribe compares the marker.
- A subscription rejected because the connection has no account (a stale socket, D6): the page is correct as loaded, only the live update is missing, and a reload fixes it. No error is shown.
- The cable origin refuses the socket (`TRUCEBEARER_CABLE_ORIGINS`): pages stay correct on every load. Origin checking stays on in every environment, and it is what stops another site from opening a socket that carries the host's cookie.
- Two flags and a dismissal racing: each commit sends one refresh; the host page may reload twice and ends on the current state.
- On Solid Cable the stream starts listening asynchronously, so a flag committed between the marker read in `subscribed` and the stream going live can be missed by that one subscriber, and the next event may be a long way off. The window is about a millisecond, and a reload repairs it; the same limit is accepted for the status list (`live-updates.md`, "Catching up").
- In production, Solid Cable delivers within about a second, and a phone that reconnects at the very moment of an event may get both the catch-up and the broadcast: two refreshes that do the same.

## Open questions

None. A host whose own seat flags sees the banner like any other, as the host page already draws every open flag.

## Out of scope

Everything under "Non-goals".

## Folds into (the shipping pull request)

- `live-updates.md`: a section for the host-flag stream beside "Live status" and "The reveal refresh" (what it sends, who may subscribe, when it is sent, catch-up, limits); the connection and its identification; "Catching up" gains the third channel; "The rule every line of channel code carries" says three channel files; the full-load rule for session changes.
- `secrecy.md`: what the new stream carries (nothing), the route table's cable line, the name's one response, and the proofs.
- `access.md`: the account session has a third reader, the cable connection, for identification only; the lines that say the channels read no account.
- `web/README.md`: the cable origin check now also guards a socket that carries the account cookie.
- The folded text carries no D, FR or AC numbers, and no code comment or test names this spec.
- `board.md`: "No live push, and why" is replaced by the live-update rule; "The note's reach" and "nothing new is broadcast" say what is now true (the note is still not over the cable; one content-free refresh is).
- `CHANGELOG.md`: one line under "Unreleased".

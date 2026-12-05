# Feature 229: Session forms through Turbo

**Status:** Approved
**Created:** 2026-12-04
**Branch:** `web/229-session-forms-through-turbo`
**Issue:** [#229](https://github.com/plainprogrammer/trucebearer/issues/229)
**PRD:** [prd.md](prd.md)

---

## Problem Statement

Three forms opt out of Turbo: the typed sign-in code, the emailed link's confirmation and "Sign out". Inside a native shell a form sent without Turbo loads its next page in place, so the shell cannot route that page: the native title and Back button are wrong, a page meant to be a sheet fills the screen, and the start page does not reset the stack. The forms opt out so that the browser's next cable socket is made with the new account cookie, and that guarantee must survive, in a browser and in a shell.

## Goals

- The three forms are sent through Turbo for every client, so the page each redirects to is a Turbo visit.
- A document that signs in or out through one of the three forms makes its next cable subscription on a socket identified with the new cookie.
- Every client gets the same markup and the same behavior; nothing is chosen by user agent.
- With JavaScript off, the three forms work as ordinary posts.
- No page kept from before a sign-in or sign-out is shown afterwards as it was (the Issue's own concern about a cached page that still says "Sign in").
- `docs/behavior/live-updates.md` states the rule as it now is.

## Non-Goals

- Passkey sign-in keeps its full page load (#217 decides passkeys inside a shell).
- The host page's Dismiss button keeps its opt-out.
- Another tab or web view that was open while a different one signed in or out keeps its old socket until it is reloaded. In a shell a sheet runs in its own web view; none of the three forms is on a sheet.
- No change to any server response, to the navigation rules or to `mobile/`.

## Users and Context

**Primary users:** A person who signs in with the typed code or the emailed link, or signs out, inside a native shell.
**Secondary users:** A host, in a browser or a shell, who signs in and then watches the host page for board flags. A person in a browser, who must see no difference.
**Usage context:** At the table, on a phone. Signing in happens once per device in most sessions; the host page stays open through a game.
**User mental model:** "I signed in, so the next screen is the right one, and my host page updates by itself." Nobody thinks about sockets or page loads.

## User Stories

### Story 1: The next page is a visit a shell can route

**As a** person using a native shell
**I want** the page after I sign in or out to arrive as a normal visit
**So that** the shell shows it with the right title, as a sheet where it is one, and with the stack reset at the start page

**Acceptance criteria:**

- [ ] **AC-1.1** Given a browser that asked for a sign-in link When it opens "Check your email" Then the typed-code form carries no Turbo opt-out
- [ ] **AC-1.2** Given a valid emailed link When its confirmation page is opened Then the confirmation form carries no Turbo opt-out
- [ ] **AC-1.3** Given a signed-in person When they open their account page Then the "Sign out" form carries no Turbo opt-out
- [ ] **AC-1.4** Given a browser on "Check your email" with a valid code for an existing account When the person submits the code Then they arrive at the page they would have reached before (the saved return address, or else the start page), signed in, and the document is the one the form was in (no full page load)
- [ ] **AC-1.5** Given a valid code for an address with no account When the person submits it Then they arrive at the add-a-passkey page, signed in, without a full page load
- [ ] **AC-1.6** Given the confirmation page of a valid emailed link When the person taps "Sign in" Then they arrive at the same page as before, signed in, without a full page load
- [ ] **AC-1.7** Given a signed-in person on their account page When they tap "Sign out" Then they arrive at the start page, signed out, without a full page load
- [ ] **AC-1.8** Given a request from a native shell's user agent and the same request from a browser When each of the three pages is drawn Then the three forms' markup is the same for both

### Story 2: The next socket carries the new account

**As a** host
**I want** my host page to be live after I sign in, and to stop being served after I sign out
**So that** board flags reach me without a reload and reach nobody who has signed out

**Acceptance criteria:**

- [ ] **AC-2.1** Given a guest whose browser has an open cable socket from a seat page When they sign in with the typed code as a game's host and go to the host page by ordinary visits, with no reload Then the host page's streams all connect and a board flag raised by a seat appears on it live
- [ ] **AC-2.2** Given the same guest, whose document reaches the link's confirmation page by a Turbo visit (as a shell's deep link would), so the document still holds its open socket When they tap "Sign in" and go to the host page with no reload Then the document is still the same one, the host page's streams all connect and a board flag appears on it live
- [ ] **AC-2.3** Given a host with a connected host page When they go to their account page, tap "Sign out" and arrive at the start page Then, on that page with no visit in between, a subscription to that game's host-flag stream is not accepted, and a subscription to a stream that needs no account (the game's status stream) made at the same time does connect, which shows the socket is live and anonymous, not closed
- [ ] **AC-2.4** Given a document signed in as one account with an open socket, which reaches by a Turbo visit the confirmation page of a link for a second account that hosts a game When the person taps "Sign in" and goes to that game's host page with no reload Then the document is still the same one and the host-flag stream is accepted for the second account
- [ ] **AC-2.5** Given a guest with an open socket whose sign-in has a saved return address of their game's seat page When they sign in with the typed code Then the redirect lands directly on the seat page, without a full page load, and the seat page's own streams connect
- [ ] **AC-2.8** Given a guest with an open socket whose sign-in has a saved return address of a game's host link, for the account that hosts the game When they sign in with the typed code Then they land on the host page without a full page load, all of its streams connect and a board flag raised by a seat appears on it live
- [ ] **AC-2.9** Given a browser whose socket is still connecting (not yet open) on "Check your email" When a valid code is submitted Then the connecting socket is not the one the next page's streams use: they connect on a socket made after the sign-in, and that socket reconnects by itself after a drop
- [ ] **AC-2.10** Given a guest with an open socket whose saved return address answers an error (a game page that answers 404, or a host link that answers 429) When they sign in with the typed code Then the error page is shown, the person is signed in, and the document's old socket has been ended
- [ ] **AC-2.6** Given a browser with an open socket on "Check your email" When a wrong code is submitted and refused Then the socket is the same one and is still open
- [ ] **AC-2.7** Given a browser that has opened no cable socket When the person signs in or out through one of the three forms Then no socket is opened until a page that draws a stream is visited

### Story 3: Everything else stays as it is

**As a** person in a browser, with or without JavaScript
**I want** signing in and out to work as before
**So that** the change is invisible to me

**Acceptance criteria:**

- [ ] **AC-3.1** Given a client that posts each of the three forms as an ordinary request, with no Turbo When the request succeeds Then the answer is the same redirect (303) to the same address as before, with the same cookies set or deleted
- [ ] **AC-3.2** Given a signed-in person on their account page When the page is drawn Then "Sign out of other devices" is sent through Turbo as before, and using it does not close the document's socket
- [ ] **AC-3.3** Given the passkey sign-in When it succeeds Then it still reaches the next page by a full page load, and registering a passkey still stays on Turbo
- [ ] **AC-3.4** Given a host page with an open board flag When it is drawn Then the Dismiss button still carries its Turbo opt-out
- [ ] **AC-3.5** Given the changed rule When the suite runs Then every code comment and spec description that points at `docs/behavior/live-updates.md` leads to a real heading
- [ ] **AC-3.6** Given a person who signed out from their account page When they go Back Then no page is shown as it was when signed in: the account page sends them to sign in, and the start page offers "Sign in"
- [ ] **AC-3.7** Given a person who signed in with the typed code When they go Back to the start page Then it shows them as signed in
- [ ] **AC-3.8** Given forgery protection switched on and a person with a new account who has just signed in with the typed code and arrived at the add-a-passkey page with no reload When they add a passkey Then it is accepted (the page's form token is the new session's)

## Functional Requirements

### FR-1: The three forms are sent through Turbo

The typed-code form (`POST /sign-in/code`), the link-confirmation form (`POST /sign-in/link`) and the "Sign out" button (`DELETE /session`) are ordinary Turbo forms.

**Must:**
- Draw the same markup for every client.
- Keep each form's fields, labels, address and method as they are.

**Must not:**
- Choose the markup by user agent.
- Change any controller's response.

### FR-2: A successful session form ends the document's socket

When one of the three forms is answered with a redirect, the document's cable connection is ended. The next subscription made in that document opens a new connection, which the server identifies from the cookies of that moment. The redirect is the sign that the session changed: each of the three controllers redirects exactly when it has started or ended a session, and draws a page with an error status otherwise.

**Must:**
- Close the connection before the redirected page's stream elements subscribe. A close that came after would leave that page with a closed socket and no reconnection.
- Act when the form's own request was redirected, whatever status the page it lands on answers. A landing page that answers an error (a saved return address that is now a 404 or a 429) comes after the cookie has changed, so the connection is still ended.
- Leave the connection alone when the form's request was not redirected: a refused code or link (422), a rate-limited try (429) and a request that got no answer.
- End the old connection in whatever state it is in: open, still connecting, or waiting to reopen. A socket that was connecting when the session changed carries the old cookie and must not be the one the next subscription uses.
- Give the next subscription a connection that reconnects by itself after a drop, as any connection does.
- Act only for the three forms.
- Leave a document that has opened no connection without one.

**Must not:**
- Reload the page or leave the document.
- Open a connection on a page that draws no stream.
- Depend on being inside a shell or a browser.

### FR-3: The rule relies on the landing page's streams being new

The connection is reopened by the next element that subscribes, so an element that survived the visit would not subscribe again.

**Must:**
- Hold today's facts: none of the three forms' pages draws a stream, no stream element is kept across visits, and none of the three redirects lands on the page it left.
- State these facts in `docs/behavior/live-updates.md` beside the rule, so a later change that breaks one is seen.

### FR-4: Without JavaScript the forms are ordinary posts

**Must:**
- Sign the person in or out and redirect to the same address when a form is posted with no script running. The full page load that follows makes a new socket by itself.

### FR-5: The documents and pointers say what is true now

**Must:**
- Rewrite the rule in `docs/behavior/live-updates.md`, "The host-flag stream", as a present-tense fact with its reason: the three forms go through Turbo and end the document's socket when they redirect; passkey sign-in ends in a full page load.
- Update every place that says the three forms end in a full page load. This is a review item, not a test: `app/channels/application_cable/connection.rb` (its comment), `app/javascript/controllers/passkey_controller.js` (its comment, which stays true for the passkey alone), `spec/requests/session_full_load_spec.rb`, `spec/system/host_flags_live_spec.rb` and `spec/system/passkey_sign_in_spec.rb` (their descriptions and comments), and `docs/behavior/live-updates.md`.
- Record the change under "Unreleased" in `CHANGELOG.md`.
- Delete this spec folder in the pull request that ships the feature (root `AGENTS.md`, "Specs").

**Must not:**
- Say what an earlier version did, or cite this spec's number, in a document, comment or test.

## Non-Functional Requirements

### Performance

- No extra request is made by signing in or out. A page that draws streams after a sign-in or sign-out makes one new socket handshake, as a full page load did.

### Security

- After "Sign out", no subscription made in that document is served on a socket identified with the signed-out account.
- After a sign-in, the socket's account is the one the cookie names at the new handshake; nothing about the account is sent by the page to choose it.
- The secrecy rules are unchanged: the three pages stay `no-store`, carry the Turbo no-cache tag, and show nothing new.

### Reliability

- If the script that ends the socket fails to load or run, the forms still sign the person in or out. The cost is the documented limit of a stale socket (a host page that is correct as loaded and not live until reloaded), never a wrong page or a lost sign-in.
- A phone that is offline when it submits is not signed in or out and its socket is not ended. Turbo shows nothing for a request with no answer: the button becomes usable again and the person can retry. A browser's own offline page, which a plain post showed, is no longer shown; this is accepted, as for every other Turbo form in the app.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| Wrong, spent or expired code | "Check your email" is drawn again with "That code didn't work." (422). The socket is not ended. |
| Invalid, spent or expired link at confirmation | The invalid-link page is drawn (422). The socket is not ended. |
| Too many code tries | The rate limit's page is shown (429). The socket is not ended. |
| The submit gets no answer (offline) | Nothing is shown and the button becomes usable again. The person is not signed in or out, and the socket is not ended. |
| Signed in, and the saved return address answers 404 or 429 | The error page is shown. The person is signed in, and the old socket is ended. |
| The socket is still connecting when the form succeeds | The connecting socket is ended too; the next subscription uses a new one. |
| "Sign out" when nobody is signed in | Redirects to the start page as today. The socket is ended and the next subscription opens an anonymous one, which is harmless. |
| The document has no socket yet | Nothing is ended and nothing is opened. |
| JavaScript is off | The form is an ordinary post followed by a full page load. |

## Open Questions

None.

## Out of Scope (Future Considerations)

- Sending passkey sign-in through the same mechanism, once #217 settles passkeys inside a shell.
- Correcting the socket of another tab or web view after a sign-in or sign-out elsewhere.
- The Dismiss button's opt-out inside a shell.
- How the shell presents the pages it can now route (#213, #233). One known case: after a new account's typed code, the add-a-passkey sheet opens over "Check your email", which is out of date if the sheet is dismissed. Refreshing the page beneath a sheet is #233.

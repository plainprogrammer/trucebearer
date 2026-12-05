# PRD: Session forms through Turbo

**Date:** 2026-12-04
**Feature:** 229-session-forms-through-turbo
**Issue:** [#229](https://github.com/plainprogrammer/trucebearer/issues/229)

## Problem

Three forms carry `data-turbo="false"`: the typed sign-in code (`POST /sign-in/code`), the emailed link's confirmation (`POST /sign-in/link`) and "Sign out" (`DELETE /session`). A form sent without Turbo is an ordinary page load inside the current web view, so a native shell never gets to route the page it lands on:

- After the typed code, the next page loads inside the "Check your email" screen. The native title and Back button stay as they were, and the add-a-passkey offer fills the screen where the navigation rules make it a sheet.
- After "Sign out", the start page loads under the title "Your account" with a Back button, and the stack is not reset to the start page.

Nothing is lost (the person is signed in or out correctly), but the shell shows the wrong frame until the person goes to the start page again.

The forms opt out for one reason (`docs/behavior/live-updates.md`, "The host-flag stream"): a cable socket keeps the account it was identified with at its handshake, and Turbo keeps one socket across visits. A full load makes a new socket with the new cookie, so the host-flag stream accepts the host who just signed in and stops serving the one who just signed out. A shell's web view keeps its socket across visits in the same way, so the reason holds there too.

## Users & Context

- **A person using a native shell** signs in with the typed code or the emailed link, and signs out. They expect each page to arrive as the navigation rules say: a push, a sheet, or the start page with the stack reset.
- **A host in a browser or a shell** signs in and opens the host page. They expect board flags to arrive live without reloading.
- **A person in a browser** sees no difference in what any page shows.

The feature touches the three forms' views, the app's JavaScript, the specs that pin the full load, and the rule in `docs/behavior/live-updates.md`. It changes nothing in `mobile/`, and no controller response changes.

## Goals

- The typed-code form, the link-confirmation form and the "Sign out" button are sent through Turbo, in a browser and in a shell alike, so the page they redirect to is a Turbo visit a shell can route.
- A browser or web view that signs in or out through one of the three forms still makes its next cable subscription on a socket identified with the new cookie.
- The behavior is the same for every client: nothing is chosen by user agent.
- With JavaScript off, the three forms still work as ordinary posts.

## Non-Goals

- Passkey sign-in keeps its full load (`location.replace`). Passkeys inside a shell are an open decision in #217.
- The host page's Dismiss button keeps `data-turbo="false"`. Its reason is different (its own broadcast would refresh the page it redirects to and wipe the flash), and it lands on the page it left, so a shell's title and Back button stay right.
- No change to what another tab or another web view does (in a shell, a sheet runs in its own web view; none of the three forms is on a sheet, so the socket closed is the main web view's): one that was open while a different tab signed in or out keeps its old socket until it is reloaded, as `live-updates.md`, "Limits", says today.
- No change to the navigation rules, to `mobile/`, or to any server response.

## Success Criteria

- None of the three forms carries `data-turbo="false"`, and submitting each one in a browser keeps the document (no full page load) and arrives at the same page as before.
- After signing in with the typed code or the link confirmation and going to the host page, without any reload, a board flag raised by a seat reaches the host page live.
- On the page reached right after "Sign out", and on any page visited after it without a reload, the host-flag stream is not subscribed with the old account.
- A refused code or link (422) does not close the socket.
- With JavaScript off, each of the three forms still signs the person in or out and arrives at the same page.
- A person who is signed in and confirms an emailed link for another account gets a socket identified as the new account.
- "Sign out of other devices", passkey sign-in and Dismiss behave as they do now.
- `docs/behavior/live-updates.md` states the rule as it now is, and every code comment and spec that points at it still leads to a real heading.

## Architecture Decisions

One decision was made, and it is recorded here in place of an ADR file: it is cheap to reverse (three attributes and a small script), it stays inside `web/`, and this repository keeps its lasting rules in the side's system documents (`AGENTS.md`, "Specs"). The pull request that ships the feature folds it into `docs/behavior/live-updates.md`.

- **One mechanism for every client: send the forms through Turbo and close the cable socket when one succeeds.** When one of the three forms finishes successfully, a small script closes the document's cable connection without reconnecting. The next page that subscribes opens a new socket, which carries the new cookie. Checked against the bundled code (turbo-rails 2.0.23, Action Cable 8.1.4.1):
  - `consumer.disconnect()` closes the socket with reconnection off, and adding a subscription calls `ensureActiveConnection()`, which opens a new one.
  - `turbo:submit-end` is dispatched before the redirected page is rendered. The close must land before that page's stream elements subscribe: a close that came after would leave the page with a dead socket and no reconnection.
  - The mechanism relies on the landing page's stream elements being newly connected. That holds: none of the three forms' pages draws a stream, no stream element is permanent, and no redirect lands on the page it left. An element that survived the visit would not subscribe again.
  - A response that is not a success (the 422 for a wrong code) does not close the socket.
  - Turbo clears its snapshot cache after any form that is not a GET, so no cached page still says "Sign in".
  - With no JavaScript the forms post normally and the full load makes a new socket, as it does today.
- **Rejected: drop the opt-out for the shell only** (by user agent). The shell's socket would stay identified with the old account, so it would need the same script anyway, and there would be two paths to test.
- **Rejected: keep the full load and let the shell cope.** A shell would need a special case for in-place loads, which goes against "Thin shells" in `docs/architecture.md`.
- **Left out: a marker of the signed-in account on every page that a script compares with the socket's.** It would also correct other tabs, but it needs a session-derived value in every page and must run before the new page subscribes. The documented limit for other tabs stays instead.

## Out of Scope

- Passkey sign-in and passkeys inside a shell (#217).
- The Dismiss button's opt-out.
- Correcting the socket of another tab or web view.
- Anything in `mobile/`: how the shell presents the pages it is now able to route is the shell's own work (#213, #233).

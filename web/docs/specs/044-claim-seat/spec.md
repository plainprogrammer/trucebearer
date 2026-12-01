# Feature 044: Claim a guest seat with an account

**Status:** Draft
**Version:** 0.1.0
**Created:** 2026-12-01
**Last Updated:** 2026-12-01
**Issue:** #44 ("A guest can claim their seat with an account, so the seat follows them across devices and sessions")
**Branch:** `web/44-claim-seat`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 0.1.0 | 2026-12-01 | First draft, for review and Gate A. Five product answers are still with the maintainer; each is marked **pending** where it is decided (D3, D4, D5, D6, D8, D9) and holds the recommended answer until then |

## Problem Statement

A guest seat is held by a random token in a signed cookie (spec 021, `docs/architecture.md` "Guest seats"). That is exactly right for joining at a table: no account, one scan. But a cookie lives on one phone. A player who clears their site data, gets a new phone, or wants to look at their seat from a laptop loses the seat, and only the host can give it back (a reissue, spec 022 D9, which also deletes the seat's saved orders). Accounts now exist (spec 042). The maintainer's Issue is that a guest can claim their seat with an account so that the seat follows them: the same seat opens on any device the account signs in on.

Claiming is a choice the guest makes after they are already playing. Joining and playing never need an account, and a player who never signs in sees no change. Order secrecy does not change: a claimed seat's orders are visible only to that seat, and the host sees none before the reveal.

## Goals

- A guest who holds a seat can claim it with their account, in one tap when signed in (D2, D3).
- A claimed seat opens, as the same seat with the same orders, on any device where the account is signed in, including a device that has never held the seat's cookie (D5).
- The guest cookie keeps working on the phone that has it (D6).
- A host's reissue of a claimed seat ends the claim, so a seat that changes hands does not stay with the old player's account (D7).
- One account holds at most one seat in a game (D8).
- A person can see their claimed seats on their account page and release one (D9, D15).
- The signed-out guest is led to sign in and back to the seat (D4).
- `.callout` is built, shown on `/styleguide` and in the design-system catalog (D14).

## Non-Goals

- Requiring an account to join, play or host. Hosts signing in is #43; this Issue does not touch host access (D10, D16).
- Showing anyone but the account's owner that a seat is claimed, or by whom (D11).
- Transferring a claim from one account to another, or to a guest, other than by a reissue (D7).
- Claiming a seat without holding its cookie: an account alone never takes a guest seat (D2).
- Notifying a player that a reissue ended their claim (Known limits).
- Changing a seat's token, orders, submissions, reissue or step-in rules, except where this spec says so (D7, D10).
- A list of every game an account was ever in. "Your games" for hosts is #43; the home page lists claimed seats beside the games the browser's cookies name (D12).

## Users and Context

**Primary users:** a player on a phone who joined as a guest and wants to keep the seat across devices, and the same player later on a second phone or a laptop.
**Secondary users:** the host, who reissues seats and sees nothing of accounts except one sentence on the reissue confirmation (D7).
**Usage context:** a 360-pixel phone, at the table or between phases. The claim happens once, usually on the seat page, in a moment of free attention.
**Mental model:** "Save this seat to my account, so I can open it anywhere I sign in."

## Decisions

**D1. A claim is one column on the seat.** A seat has an optional account (`seats.account_id`, null for a guest seat). The token, its digest, `held_since` and every other fact of a seat are unchanged. A seat has at most one account, so the claim of one account on a seat shuts every other account out of it (D2). Nothing is stored about the claim except who holds it and, through the existing rows, nothing new about orders.

**D2. Who can claim.** A claim is made by a request that is all of: signed in (spec 042 D7); holding the seat by its own valid cookie, so the seat is the one `seat_of` finds from the cookie and never one reached through a step-in or through the account; for a seat nobody has claimed; and by an account that holds no other seat in the same game (D8). It writes the account on the seat in one conditional write that also checks the seat's token digest, so a seat reissued while the request ran is not claimed (AC-1.6). A signed-out request, a request with no seat cookie, a request on a stepped-in URL, a seat already claimed (by anyone, the requester's account included) and a second seat of the same account are each refused and write nothing. Claiming a seat of an over game, and the host's own seat, is allowed like any other. It does not change `held_since`, a submission, a saved order or the status list.

**D3. The offer: a `.callout` on the seat page** *(pending the maintainer: Q1)*. Recommended: the seat page of a seat the viewer holds by cookie shows one `.callout`, after the board check and before the host section, never in `.app-actions` and never above the "Enter orders" link. It does not appear on a stepped-in page (the host acting for a seat is not that seat's player, D10), on the host page, or to a viewer whose seat came from the account alone (the claim is already theirs, and the callout says so, below). One tap claims, with no confirmation page: a claim only adds a way in and is undone from the account page (D9). After the claim the page reloads with a one-line `info` banner and the callout in its claimed state. The alternative (a confirmation page through `.confirm` for every claim) is not chosen because nothing is lost by a claim that cannot be undone more simply. The callout has five states, each in the Words section: **offer, signed in** (the button "Claim this seat"); **offer, signed out** (a link to sign in, D4); **held by this account**; **claimed, viewer is not that account** (no button, no name); **account already holds another seat here** (a sentence and a link to the account page).

**D4. The signed-out path** *(pending the maintainer: Q1; depends on #43)*. A signed-out cookie holder taps "Sign in to claim this seat" and goes to `/sign-in`. Spec 042 D7 gives sign-in no return address on purpose (no open redirect). #43 is adding one, to bring a person back to a game page after signing in. This Issue reuses that mechanism and does not build a second: the link's return address names the seat page, which the mechanism accepts only if it is the page of a game of this app. After signing in the person is on the seat page again, now signed in, and the callout offers the button. Until #43's mechanism is on `main` this spec's plan falls back to the account page and the home page (a signed-in person on the home page finds the game by its cookie, spec 028). The plan states which of the two applies when it is written.

**D5. Opening a claimed seat on another device** *(pending the maintainer: Q2)*. `GameAccess#seat_of(game)` answers the seat from the cookie as today. When the cookie gives no valid seat and the request is signed in, it answers the one seat of this game the account holds, if any (D8 makes it at most one). The cookie, when valid, always wins, so a browser behaves exactly as before and the fallback only ever adds a way in. Every page that reads `seat_of` (the game page, the order screen and the pickers, results, history, the join page's redirect for a game the person already holds, the board flag, resuming from the home page) gets the fallback by that one change and no page reads the account itself. Opening a seat by the account sets no cookie: the access lasts as long as the session, and signing out, or "Sign out of other devices" (spec 042 D7), ends it on that device. The cleanup of a seat cookie that fails verification (`stranger!`) uses the cookie alone, so a stale cookie is still deleted when the account opens the seat. The streams are untouched: a page subscribes with signed stream names it was drawn with (spec 024 D4).

**D6. The guest cookie still works** *(pending the maintainer: Q2)*. Recommended: yes. Claiming deletes nothing and revokes nothing: the phone that holds the cookie keeps opening the seat with no sign-in, so a phone at the table never loses its seat because someone signed out or an email did not arrive. The claim is a second way in. The alternative (a claim that retires the cookie, so only the account opens the seat) is safer after a lost phone and is not chosen because it would let a signed-out or expired session lock a player out of a game in progress. A lost phone is handled by the host's reissue (D7), as today.

**D7. A reissue unclaims.** `Game#reissue_seat!` clears the seat's account in the same transaction that replaces the token, so the seat is a new, unclaimed seat from that moment. The old account no longer opens it. A reissue is how a seat changes hands (spec 022 D9, spec 048 D9: a stand-in player), and a claim must not keep a seat for a player the host has taken it from. The reissue confirmation (spec 022) says so when the seat is claimed (Words); the host learns only that a claim exists, never by whom. A reissue of an unheld seat has nothing to clear. The reissue record, the history and the host page are unchanged.

**D8. One seat per account per game** *(pending the maintainer: Q4)*. Recommended: no second seat. The unique index on the game and the account (where the account is present) is the rule; the claim controller maps its failure to the sentence in Words. The host's own seat is a seat like any other, so an account that claimed its host seat cannot also claim another power's seat in that game. A person who wants to move a claim releases it first (D9).

**D9. A claim can be undone from the account page** *(pending the maintainer: Q5)*. Recommended: yes. "Release" on the account page's seat list opens a small confirmation (`.confirm`, spec 022) and then clears the account from that seat. It touches nothing else: the cookie, the orders and the submission stay, and a phone that still holds the cookie still opens the seat. Releasing is the account's own act: a seat the account does not hold is the same answer as a seat that does not exist, and nothing is revealed about other accounts' claims.

**D10. Step-in, the host, and secrecy.** The host's step-in (spec 026) is unchanged: it is recorded, the seat's owner is told (a claimed seat's owner is told like any other, on whichever device they open it), and the host sees the seat's orders only inside the recorded step-in. A claim does not make the seat "held" (it already is) and so does not end a step-in the way a seat becoming held does (spec 048 D7, AC-4.15): `held_since` does not move. The step-in is never a claim path (D2, D3). A browser that holds the host cookie and whose signed-in account holds a seat of that game other than the host's own seat is treated as a foreign seat by `send_to_step_in` (spec 026 D5): it is sent to that seat's step-in confirmation and no account cookie is deleted. So the host's browser never reads another seat's orders without the confirmation and the record. Hosting itself, and requiring a host to sign in, stay with #43.

**D11. What anyone but the owner sees.** The account holder sees their own claim on the seat page (D3), the home page (D12) and the account page (D15). No other person sees anything of the account: not its email, its display name, or its presence. The seat page of a claimed seat to a viewer who is not that account says that an account holds it and offers nothing; the host's reissue page says the seat is claimed. Spec 042 D1 said where #44 shows the account's name was this Issue's decision: it is shown nowhere beyond the account page. Spec 042 is amended (AC-10.4).

**D12. The home page.** A signed-in browser's home page lists each game in which its account holds a seat, in the same card as a game found by cookie, linked to the game page. A game named by both a cookie and the account is listed once. The list reads the claimed seats through #43's second source for `ResumableGames` (a single added line); the account's seats come from the account, never from a cookie, and an unclaimed or reissued seat is not listed by the account.

**D13. Order secrecy is unchanged.** No new page shows an order. The seat's pages show the same content to the account-opened seat as to the cookie-opened one (D5), the host sees none before the reveal, and every new route is classified in `spec/support/secrecy_routes.rb` (`shows: :none`), so the secrecy sweeps cover it. The boundary spec (`rules_engine_boundary_spec.rb`) is untouched, because nothing here names the gem.

**D14. The component.** `.callout` is a block on `ice-pale` with the page's spacing, as the host section is, and the five states of D3 are its content: the heading, one or two sentences and at most one control, in the page's `.stack`. To spend as few stylesheet bytes as possible it shares the host section's rule (one selector added to the existing rule, no new declarations); any rule of its own is the fewest that the 34,816-byte limit allows and is added only after #174 (stylesheet trim) is on `main`. Until then the markup carries the class and the page works unstyled by it. It is built from `.stack`, `.button` and `.banner`; it is added to the catalog in `docs/design-system.md` (the row for #44 becomes "built") and to `/styleguide` with each of its five states, and its text and ground are already a documented pair (`text` on `ice-pale`).

**D15. The account page: "Your seats".** The account page (spec 042) gains a section "Your seats" listing each seat the account holds, in the order the claims were made: the game's name or, with none, its start date (spec 121, `game_started`), the power's badge and name, a link "Open" to the game page and "Release" (D9). With none it says "You have not claimed a seat." The page is the account's own, as it is today, and reads only the account's seats.

**D16. Guest play is untouched.** A browser that never signs in sees the same pages as before, apart from the callout (D3). The new routes are separate from the host, seat and step-in cookies, none requires an account to play, and the claim and release routes are the only ones that need one. Spec 042 D14 says no access check reads the account session; this spec amends it: the seat check reads it as a second way in (D5), and nothing else does.

## Words

| Where | Text |
|---|---|
| Callout heading, offer | "Keep this seat" |
| Offer, signed in | "Claim it with your account to open it on any phone you sign in on. This phone keeps working too." Button: "Claim this seat" |
| Offer, signed out | the same sentence; link-button: "Sign in to claim this seat" |
| Claimed, viewer is this account | heading "Your account holds this seat"; "Sign in on another phone to open it there." |
| Claimed, viewer is not this account | heading "An account holds this seat"; "Sign in with it to open this seat on another phone." No button. Never a name or an email |
| Another seat held here | "Your account already holds {Power} in this game. Release that seat on your account page to claim this one." Link: "Your account" |
| After a claim | banner `info`: "Your account now holds this seat." |
| A refused claim | "That seat couldn't be claimed. Reload the page and try again." (stale token, seat already claimed, signed out between the page and the tap) |
| Reissue confirmation, claimed seat | "An account has claimed this seat. Reissuing it removes the claim, so that account no longer opens the seat." |
| Account page | heading "Your seats"; row: game name or start date, the power, "Open", "Release"; empty: "You have not claimed a seat." |
| Release confirmation | heading "Release {Power}?"; "Your account will stop opening this seat. A phone that already holds it keeps it. You can claim it again from the seat page." Buttons: "Release the seat", cancel |
| Release done | banner `info`: "Released {Power}." |

Every sentence is in the app's own words.

## User Stories

### Story 1: A signed-in guest claims their seat (the first test)

As a guest who is signed in, I want to claim my seat with one tap, so that it follows me.

- [ ] **AC-1.1** Given a guest holding France by cookie, signed in, with no other seat in the game When the seat page is drawn Then one `.callout` with the heading "Keep this seat" and a "Claim this seat" button is on it, after the board check and before the host section, and not inside `.app-actions`
- [ ] **AC-1.2** Given AC-1.1 When the guest taps the button Then the seat has the account, the response is a redirect to the seat page, which shows the banner "Your account now holds this seat." and the callout "Your account holds this seat", and `held_since`, the token digest, the saved orders and the submissions are unchanged
- [ ] **AC-1.3** Given a seat page with no seat cookie (the account alone opens it, Story 2) When it is drawn Then it shows the callout "Your account holds this seat" and no button
- [ ] **AC-1.4** Given a stepped-in page, the host page, an unauthorized request (the stranger response) or a signed-out request to the claim route When each is requested Then there is no claim: the first shows no callout, and each write is refused and changes no row (D2)
- [ ] **AC-1.5** Given a seat already claimed (by this account or another) When its holder by cookie posts a claim Then it is refused with "That seat couldn't be claimed. Reload the page and try again.", nothing is written, and the account that holds it is unchanged
- [ ] **AC-1.6** Given a claim request that carries a cookie whose seat was reissued before the write When the claim runs Then it claims nothing, and Given a reissue and a claim race Then at most one of them is the seat's final state: either the new token with no account, or the claim of the old token that then fails (no state has the new token and an account)
- [ ] **AC-1.7** Given the host's own seat held by cookie and a signed-in host When they claim it Then it succeeds as any seat does, and the host page and the host cookie behave as before
- [ ] **AC-1.8** Given a seat of an over game When its holder claims it Then it succeeds, the over-game page shows the callout state, and no order or status is drawn that was not drawn before

### Story 2: The claimed seat opens on another device

As a player, I want to sign in on another phone and be in my seat, so that I need no cookie and no host.

- [ ] **AC-2.1** Given a seat claimed by an account and a browser with no cookie of this game, signed in as that account When it requests the game page, the order screen, a picker, a results page, the history and the board-flag form Then each answers for that seat as the cookie would, with the same content
- [ ] **AC-2.2** Given AC-2.1 When the response is read Then no `seat_<id>` cookie was set and nothing is stored about this browser
- [ ] **AC-2.3** Given the same browser signed out, or signed in as another account When it requests the game page Then it gets the stranger response
- [ ] **AC-2.4** Given the account signed in on the other phone and the same account's session ended by "Sign out of other devices" (spec 042 D7) When that phone requests the game page Then it gets the stranger response
- [ ] **AC-2.5** Given a browser whose seat cookie is valid and another seat claimed by its signed-in account in the same game When it requests the game page Then the cookie's seat answers (the cookie wins, D5)
- [ ] **AC-2.6** Given a browser with a seat cookie that fails verification but a signed-in account that holds the seat When it requests the game page Then the page answers for the account's seat and the failed cookie is deleted
- [ ] **AC-2.7** Given an account that holds a seat and the join page of that game When it is requested Then the visitor is redirected to the game page, as a cookie holder is
- [ ] **AC-2.8** Given the page of a seat opened by the account When the seat's orders are saved and its pages are drawn Then the seat's saved orders, submission and the status list are the seat's own, as for a cookie

### Story 3: The guest cookie keeps working

- [ ] **AC-3.1** Given a claimed seat and the phone that holds its cookie, signed out When it requests the game page Then the seat opens as before
- [ ] **AC-3.2** Given a claimed seat When the account signs out, its session expires or it is signed out of other devices Then the cookie's phone is unaffected and the seat is still claimed

### Story 4: A reissue unclaims

- [ ] **AC-4.1** Given a claimed seat When the host reissues it Then the seat's token is replaced and its account is cleared in one transaction, and Given a failure in either Then neither change is stored
- [ ] **AC-4.2** Given AC-4.1 When the previous account requests the game page Then it gets the stranger response, and Given it requests the home page Then the game is not listed
- [ ] **AC-4.3** Given a claimed seat When the host's reissue confirmation is drawn Then it carries "An account has claimed this seat. Reissuing it removes the claim, so that account no longer opens the seat." and no name, email or id of the account; and Given an unclaimed seat Then the sentence is absent
- [ ] **AC-4.4** Given an unheld seat (spec 048 D7) When it is reissued Then there is no claim to clear and the reissue is as before
- [ ] **AC-4.5** Given a reissued seat When its new holder signs in and claims it Then the claim succeeds (the seat is unclaimed)

### Story 5: One seat per account per game

- [ ] **AC-5.1** Given an account that holds a seat in the game When its browser holds a second seat of that game by cookie and requests a claim Then it is refused, nothing is written, and the second seat's callout says "Your account already holds {Power} in this game. Release that seat on your account page to claim this one." with a link to the account page
- [ ] **AC-5.2** Given two claims by one account for two seats of one game at the same moment When both run Then exactly one succeeds
- [ ] **AC-5.3** Given an account with a seat in each of two games When it claims in both Then both succeed

### Story 6: The signed-out guest

- [ ] **AC-6.1** Given a cookie holder signed out When the seat page is drawn Then the callout has the heading "Keep this seat" and the link "Sign in to claim this seat" and no claim button
- [ ] **AC-6.2** Given AC-6.1 and #43's return address on `main` When the guest follows the link and signs in Then they arrive on the seat page, signed in, with the claim button
- [ ] **AC-6.3** Given a claimed seat and a cookie holder who is signed out or signed in as another account When the seat page is drawn Then the callout says "An account holds this seat" with no button, and no page, link or attribute holds a name or an email
- [ ] **AC-6.4** Given a browser that never signs in When it joins and plays a whole game Then every page is as before apart from the callout

### Story 7: The account page and release

- [ ] **AC-7.1** Given an account with two claimed seats When the account page is drawn Then "Your seats" lists them in the order of claim with the game's name or start date, the power, "Open" and "Release"; and Given none Then it says "You have not claimed a seat."
- [ ] **AC-7.2** Given "Release" for a seat the account holds When tapped Then a confirmation page says "Release {Power}?" with its sentence and two controls
- [ ] **AC-7.3** Given AC-7.2 When confirmed Then the seat has no account, the response redirects to the account page with "Released {Power}.", and the cookie, the orders and the submission are unchanged
- [ ] **AC-7.4** Given a release request for a seat the account does not hold, a seat that does not exist, or no session When requested Then it is the same answer in each of the first two (the stranger response or a redirect to the account page, as the plan decides once for both), nothing is written, and the third goes to sign-in
- [ ] **AC-7.5** Given a released seat and its cookie holder When the seat page is drawn Then the offer callout returns

### Story 8: The home page

- [ ] **AC-8.1** Given a signed-in browser with no cookies and an account with two claimed seats When the home page is drawn Then both games are listed with their cards, and Given the same account and a cookie for one of them Then that game is listed once
- [ ] **AC-8.2** Given a signed-out browser When the home page is drawn Then claimed seats are not listed

### Story 9: Step-in, the host and secrecy

- [ ] **AC-9.1** Given a claimed seat and an active step-in by the host When the seat's owner opens the seat on the other device Then the owner's notice shows as for any seat (spec 026 D6)
- [ ] **AC-9.2** Given an active step-in into a held seat When the seat's account claims it Then the step-in is still active, because `held_since` did not move (spec 048 D7, AC-4.15 end a step-in only when a seat becomes held)
- [ ] **AC-9.3** Given a browser with the host cookie and a signed-in account that holds another seat of the game When it requests the game page Then it is sent to that seat's step-in confirmation, as with a foreign seat cookie, and Given it holds the host's own seat Then it is the host's own seat
- [ ] **AC-9.4** Given a claimed seat with saved orders in an open phase When the host requests every host page and every route Then no order of the seat is in any response (spec 022 FR-9, the secrecy sweeps), and the new routes are classified `shows: :none`
- [ ] **AC-9.5** Given the sweeps of `order_secrecy_spec.rb` and `resume_secrecy_spec.rb` When they run with an account-opened seat as a viewer Then the account-opened seat's pages equal the cookie-opened seat's byte for byte, apart from the callout
- [ ] **AC-9.6** Given `rules_engine_boundary_spec.rb` When it runs Then it passes, and nothing outside `RulesEngine` names the gem

### Story 10: The component, the amendments and the documents

- [ ] **AC-10.1** Given `/styleguide` When it is drawn Then it shows `.callout` in each of its five states, and the design-system catalog row for #44 says "built"
- [ ] **AC-10.2** Given the stylesheet When its size is measured Then it is within the limit of spec 020 FR-1 as it stands when the CSS is added, and `.callout` shares an existing rule or adds the fewest declarations (D14)
- [ ] **AC-10.3** Given a 360-pixel viewport When each state of the callout and the "Your seats" section is drawn Then there is no sideways scroll and every control is at least 44 pixels tall
- [ ] **AC-10.4** Given the specs this Issue amends When they are read Then each has a changelog row naming this Issue and what it changed, and `spec_amendments_spec.rb` checks them: 042 (D1: where the name is shown, D14: the seat check reads the account), 022 (D9: a reissue clears a claim), 028 (the home page lists claimed seats), and 026 (a claimed seat's owner is told of a step-in on any device)
- [ ] **AC-10.5** Given `web/CHANGELOG.md` and `web/README.md` When read Then "Unreleased" has this Issue's entry and the README's "Signing in" says what a claim does

## Functional Requirements

### FR-1: The claim
A migration adds `seats.account_id` (nullable, a foreign key) and a unique index on the game and the account where the account is present. The seat model has the account and a method to claim and release; the claim is one conditional write that checks the token digest and that no account is present, inside a transaction, and its failure to write is the refusal of AC-1.5, AC-1.6 and AC-5.2. A claim controller handles `POST /games/:public_id/seat/claim`. It reads the seat from the cookie alone, never from the account or a step-in (D2).

### FR-2: Opening by account
`seat_of` answers the cookie's seat, then the account's seat; `stranger!` uses the cookie alone (D5). No other code reads `Current.account` for access.

### FR-3: Reissue
`Game#reissue_seat!` clears the account with the token (D7). The reissue confirmation shows the claimed sentence from one boolean on the seat.

### FR-4: The callout and the pages
One partial, `seats/_callout`, is its only writer, with the five states; the seat page renders it, the stepped-in page and the host page do not (D3). The account page's "Your seats" and the release confirmation are views of the account's own seats only. The release routes are `GET /account/seats/:id/release` (confirmation) and `DELETE /account/seats/:id`; both find the seat through the account's own seats.

### FR-5: The home page
`ResumableGames` takes the account's claimed seats as a second source and lists each game once (D12).

### FR-6: The sign-in path
The signed-out link uses #43's return address (D4).

### FR-7: Words and classification
Every sentence is in the Words table. Every new route is classified in `spec/support/secrecy_routes.rb`.

## Non-Functional Requirements

### Security
- A claim needs both a session and the seat's own cookie: proof of the seat and of the account. Neither alone claims, and no guess is possible without the token, so the claim route needs no rate limit of its own beyond the session and token checks.
- The account's access to a seat is exactly the claim: it is lost when the claim is released or reissued, when the session ends, or when the account is signed out of other devices.
- The claim, the release and every page that shows a claim are CSRF-protected as other writes are, and are `no_store` where they show a claim.
- Nothing about an account (email, name, id) is in any page of a seat or a game, in a stream, in a log line the app writes, or in the history.
- A step-in remains the host's only way to read a seat's orders, with its confirmation and record (D10).

### Reliability
- A claim, a release and a reissue are each one write or one transaction; a race has one winner (AC-1.6, AC-5.2).
- Resolving the account's seat costs one query per request.

### Accessibility and layout
- The callout is a section with a heading, in the page's reading order, and its control is a real button or link of at least 44 pixels. Colour is never the only cue. Widths hold at 360 pixels (AC-10.3).

### Performance
- The home page reads the account's claimed seats in one query, with the games.

## Error Scenarios

| Scenario | Behavior |
|---|---|
| Claim while signed out | Redirect to sign-in, nothing written (D2) |
| Claim with no seat cookie, or a stranger's cookie | The stranger response |
| Claim of a seat already claimed | "That seat couldn't be claimed..." and the page; nothing written |
| Claim after a reissue made the cookie stale | The stranger response, as any stale cookie |
| Claim by an account that already holds a seat here | The refusal sentence of AC-5.1 |
| Release of a seat the account does not hold | The same answer as for a seat that does not exist (AC-7.4) |
| Reissue of a claimed seat | The claim ends with the token (D7) |
| The account's session expires | The seat stops opening by account; the cookie phone is unaffected (AC-3.2) |
| Opening a seat by account while a cookie names another seat of the game | The cookie's seat answers (D5) |

## Known limits

- A reissue ends the claim without telling the old account: the game simply no longer lists. A later Issue may tell them.
- A browser that holds a valid cookie for one seat of a game and whose account holds another seat of it always sees the cookie's seat. The account's seat opens from a browser with no cookie for the game.
- Opening by account sets no cookie, so a signed-out or expired session loses the access until signing in again.
- Account deletion does not exist (spec 042); a claim persists until released or reissued.
- Two phones that hold the same cookie and one account see one seat: nothing here tells the table apart.

## Open Questions

- **Q1 (pending):** whether the offer needs a confirmation, and where it sits (D3, D4). Recommended: no confirmation, a callout after the board check.
- **Q2 (pending):** whether the guest cookie keeps working after a claim (D5, D6). Recommended: yes.
- **Q5 (pending):** whether a claim can be undone from the account page (D9). Recommended: yes.
- **Q4 (pending):** whether one account may hold two seats in a game (D8). Recommended: no.
- **#43's return address:** D4 and AC-6.2 depend on it being on `main` before the plan (Open until it merges).
- Q3 (a reissue unclaims) was recommended by the coordinator and is D7.

## Out of Scope (Future Considerations)

- Requiring hosts to sign in, retiring the host link, and "Your games" (#43).
- Telling a player that a reissue ended their claim.
- A host-side list of which seats are claimed.
- Claiming a seat by a link, without holding its cookie.
- Merging or transferring claims between accounts.

## Follow-up for the root documents

`docs/architecture.md`, "Guest seats" and "Accounts and sign-in", gets a sentence each: a guest seat can be claimed by an account, the cookie keeps working, and a reissue ends the claim; and "no admin role" and sign-in stay as they are. A follow-up root pull request makes the change; this Issue does not edit root files.

## Traceability

| Issue point | Where |
|---|---|
| A guest can claim their seat with an account | D1, D2, D3, Story 1 |
| The seat follows them across devices and sessions | D5, D6, Story 2, Story 3 |
| Joining and playing never need an account | D16, AC-6.4 |
| Order secrecy unchanged | D10, D13, Story 9 |
| `.callout` built and on `/styleguide` | D14, Story 10 |
| Reissue and step-in behave as decided | D7, D10, Story 4, Story 9 |

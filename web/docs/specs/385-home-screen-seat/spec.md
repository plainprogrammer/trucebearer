# Feature 385: Carrying on in a Home Screen web app

**Type:** architectural
**Status:** Approved
**Version:** 1.0.0
**Created:** 2026-12-28
**Last Updated:** 2026-12-28
**Branch:** `web/385-home-screen-seat`

---

## Problem Statement

On an iPhone, an app added to the Home Screen from Safari keeps its own cookies. A player who joined in Safari and then opens the icon finds no seat and no session, and the app's only advice there ("Lost your seat? Ask the host for a new QR code.") leads to a reissue that clears their saved orders and whose QR code, scanned on that phone, does not open the icon. The player needs to be told plainly how to get their seat into the Home Screen app without losing anything.

## Device check

iOS 27.3 simulator (iPhone 17 Pro), the app served on `http://localhost:3385`, Safari. A real phone was not used.

| # | What was done | What happened |
|---|---|---|
| 1 | In Safari: took France, signed in, then Add to Home Screen ("Open as Web App" is on by default) | The icon opens with no game and signed out ("Sign in"). Repeated with a second icon added after the seat was claimed and Safari was signed in: the same. Nothing is copied when the icon is added. |
| 2 | "Sign in with a passkey" inside the app, with a passkey made in Safari | The system sheet offers it; Face ID signs the app in. |
| 3 | Signed in inside the app, seat not claimed | "You have no games yet. Create one, or join one with a code." |
| 4 | Claimed the seat in Safari ("Claim this seat"), then reloaded the app | The France game card appears. The existing claim is enough. |
| 5 | Typed the emailed 8-digit code inside the app | The app is signed in and shows the claimed seat. |
| 6 | Opened the emailed sign-in link from outside the app | It opens Safari, not the app, at "Sign in as <address>". |
| 7 | Opened a seat link from outside the app | It opens Safari ("You hold France"), not the app. |
| 8 | Inside the app, signed out, joined by typing the game's code | France, held in Safari, shows as "Taken", and the app let the same person take Germany: a second seat for one player. |
| 9 | Looked for a way to open a link inside the app | There is no address bar. A seat or join link can only be followed from a link on an app page. The code field on the join page works. |
| 10 | Looked for the claim offer on the seat page | It is at the bottom, below the status list and the board check. |

Also seen: reopening the web app resumes the old page without loading it again.

**Not checked, and owed on a real iPhone:** the Camera app reading a QR code and a tap on a link in Mail (both approximated with `simctl openurl`); passkeys on a real domain with iCloud Keychain sync; whether a join link opened from outside behaves as the seat link did (expected: the same system behavior).

**What the platforms document:**

- iOS: each installed icon has its own storage and shares none with Safari, so a sign-in must be repeated ([web.dev, Detection](https://web.dev/learn/pwa/detection)). Since iOS 26 every Home Screen icon opens as a web app unless "Open as Web App" is switched off ([WebKit, Safari 26.0](https://webkit.org/blog/17333/webkit-features-in-safari-26-0/)). No Apple or WebKit page says cookies are copied to an iOS icon when it is added (WebKit says so only for "Add to Dock" on macOS, [WebKit, Safari 17](https://webkit.org/blog/14205/news-from-wwdc23-webkit-features-in-safari-17-beta/)). No official source says a link from another app ever opens in an iOS web app.
- Android (not tried here): an installed Chrome app (WebAPK) uses Chrome's profile, so cookies are shared, and links inside its scope open in the installed app ([web.dev, WebAPKs](https://web.dev/articles/webapks)). So the problem is expected to be iOS only. A plain Home Screen shortcut on Android is not documented either way.
- The native shells: on an instance that names its app, every link to the instance, a scanned QR code included, opens the shell when it is installed, and the shell keeps its seats apart from the browser (`docs/architecture.md`, "What the association does"; tried on no phone). So no sentence may say where a new code will open.

## Options

**The maintainer chose option A** (28 December 2026).

The claim already moves a seat without losing anything: it changes no order or submission (`docs/behavior/access.md`, "Seat claims"), and the app opened the claimed seat on the simulator. What is missing is that nobody is told.

| Option | Rules it changes | Cost and risk |
|---|---|---|
| **A. Tell people, using the claim** (recommended) | Words on the home, stranger, join, sign-in, seat and host pages. No new way into a seat. | Small: views and one check on the sign-in link page. A player signs in twice (Safari to claim, the app to open), usually with two emailed codes, since an account made from the claim offer is not asked to add a passkey. On an instance with no mail the codes are in the operator's log (Security). |
| **B. A transfer code** (A plus a move without an account) | A new way into a seat: a short-lived single-use code made on the seat page and typed into the app, which moves the seat (the old cookie stops working) and is written in the game history. New routes, secrecy classification, rate limit, rules for the host, reissue and claim. | Large. It adds a second path off the phone that needs no account. A claim made on a briefly unlocked phone is possible today and is quieter still (no history row, the old cookie keeps working), so B is not the weaker of the two, but it is one more thing to get right. |
| **C. Claim the host's own seat automatically** (A plus this) | The host's seat is claimed when the game is created. | Small. But the host's own orders would then open on a shared screen signed in as the host, without the host having chosen that. |

"Make signing in inside the app smooth" needs no rule change: a passkey and the typed code already work there. Only the emailed link misleads, and A covers it.

**One wording in every browser.** The pages could instead pick their words by display mode (a stylesheet rule), showing more only inside an installed app. That is not proposed: the same trap runs the other way (a seat that lives in the app, then a QR code that opens Safari), and in a native shell; conditional sentences are true everywhere; and a request spec can prove them, which headless Chrome cannot do for a display mode.

## Goals

- A player who joined in one browser can get the same seat, with its orders, in the Home Screen app (or the reverse) by following words the app shows them there.
- Nothing the app says leads a player without their seat to clear their own orders or take a second power without being warned.
- No new way to reach a seat, and no change to what anyone may read.

## Non-Goals

- Moving a guest seat without an account.
- Making emailed, seat or join links open in the Home Screen app (the system decides, and offers the app no way), or making the reissued seat's printed link tappable.
- Choosing words by display mode, user agent or platform.
- Changing the native shells or anything in `mobile/`.
- Changing `guide/` (an Issue asks for the wording it needs).
- A service worker, or a change of the manifest's `display`.

## Users and Context

**Primary users:** players at the table with an iPhone, mostly guests with no account.
**Secondary users:** the host, whose own seat is also held by a cookie.
**Usage context:** they join or open a seat link in Safari, later add the site to the Home Screen and open the icon.
**User mental model:** "the icon is the same app, so my game is there".

## User Stories

### Story 1: Get my seat where I am

**As a** player who joined in Safari
**I want** the app to tell me how to get my seat here
**So that** I carry on without losing orders

**Acceptance criteria:**

- [ ] **AC-1.1** Given any viewer When the home page is shown Then it carries the lost-seat words of FR-1, with "sign in here" as a link to the sign-in page and "check again" as a link to the home page
- [ ] **AC-1.2** Given any viewer When the stranger page is shown Then it carries the same words, and its bytes are identical for every viewer and for an existing and a missing game
- [ ] **AC-1.3** Given a guest holding a seat with saved orders When they claim it and then sign in from a session with no cookies Then the order screen there shows the same saved orders
- [ ] **AC-1.4** Given a seat page showing the claim offer or either claimed state When it is shown Then the callout names an app on the Home Screen as a place to sign in

### Story 2: Sign in without falling into the link

**As a** player signing in inside the app
**I want** to know to type the code
**So that** I do not sign in Safari by mistake and spend the code

**Acceptance criteria:**

- [ ] **AC-2.1** Given "Check your email" When the page is shown Then the code field's hint says the link may open a different browser or app and to type the code to sign in here
- [ ] **AC-2.2** Given a link that has a code, opened where the pending sign-in cookie does not list it When the confirmation page is shown Then it carries the warning of FR-1 and nothing is consumed
- [ ] **AC-2.3** Given a link opened where the pending sign-in cookie lists it When the confirmation page is shown Then there is no warning
- [ ] **AC-2.4** Given a link with no code (the `sign_in:link` task) When the confirmation page is shown Then there is no warning

### Story 3: Do not make things worse

**As a** player or host without my seat on this screen
**I want** to be warned before I take another power or reissue a seat
**So that** I do not end up with two seats or cleared orders

**Acceptance criteria:**

- [ ] **AC-3.1** Given any viewer of the code page (a refused code included) or the power picker When it is shown Then it warns, above the form, not to join again if another browser or app has the seat
- [ ] **AC-3.2** Given a signed-in host on the host page of a game in play whose own seat is not open here When it is shown Then it says to claim the seat where it is before it offers a reissue, and says a reissue clears the saved orders, that the new code may not open here, and that on this phone its printed link can be copied into the browser

### Story 4: The record

**As a** maintainer
**I want** the rules written down and the guide asked
**So that** the next change and the players' guide agree with the app

**Acceptance criteria:**

- [ ] **AC-4.1** Given the finished branch When the system documents are read Then `access.md` ("Accounts and signing in": the hint and the link warning; "Seat claims": the callout's words), `games-and-joining.md` ("A lost cookie", "Joining a game", the host with no seat), `secrecy.md` ("The stranger response") and `design-system.md` ("Brand icons and the manifest", and the catalogue's lost-seat part) state the new words or rules, and `access.md`, "Seat claims", states both reaches of a claim named under Security
- [ ] **AC-4.2** Given the finished branch When the pull request is opened Then an Issue labeled `guide` asks for the players' wording, naming: the claim-then-sign-in path, the no-mail reach, the remedy for a second power, the sign-in limit a whole table can meet, and the guide's present lost-seat advice

## Functional Requirements

### FR-1: The words

The maintainer approved the wording (28 December 2026). Two changes that came from the second review were accepted too: the host page's last sentence (it had said the new code opens in your browser, which is not true on a phone with a native app), and "sign in here" becoming a link. Each string is shown in every browser, installed app and native shell.

| Page | When | Words | Drawn as |
|---|---|---|---|
| Home and stranger pages (the lost-seat line) | always | "Lost your seat? If another browser or app has it, claim it there (at the bottom of your seat's page), then sign in here and check again. Otherwise ask the host for a new QR code. A new code clears your saved orders for this phase." ("sign in here" links to the sign-in page, "check again" to the home page) | the muted paragraph of the lost-seat partial, with links in running text |
| Code page and power picker | above the form | "Already playing this game in another browser or app? Don't join again here. Claim your seat there, then sign in here." | a plain paragraph above the form, after any error |
| Check your email (the code field's hint) | always | "Eight digits. The link may open a different browser or app, so type the code to sign in here." | the field's hint, as now |
| Sign-in link confirmation | the link has a code and the pending cookie does not list it | "Did you ask somewhere else, such as another app or device? This button signs you in here only, and the code stops working. To sign in there, don't tap it: type the code there." | a warning banner above the button |
| Claim offer, signed in | as now | "Claim it with your account, {email}, then sign in with it on another phone, or in an app on your Home Screen, to open it there. This phone keeps working too." | the callout, as now |
| Claim offer, signed out | as now | The same sentences without the address, keeping one comma: "Claim it with your account, then sign in with it..." | the callout, as now |
| Claimed by you | as now | "Sign in on another phone, or in an app on your Home Screen, to open it there." | the callout, as now |
| Claimed by another | as now | "Sign in with it to open this seat on another phone, or in an app on your Home Screen." | the callout, as now |
| Host page, own seat not open here | as now | "Your seat isn't open here. If another browser or app has it, claim it there with this account, then check again. It then opens wherever you are signed in, a shared screen included. Otherwise reissue your own seat from the Seats list: that clears its saved orders for this phase. The new code may open in a different browser or app; to use it on this phone, copy the link under the code into your browser." ("check again" links to the host page) | the muted paragraph, as now |

**Must:**
- Keep the lost-seat words one partial with one answer for everyone.
- Keep every sentence conditional, so it is true for a viewer who has no seat anywhere.

**Must not:**
- Choose words from the user agent, the display mode or a new parameter.

### FR-2: The link warning

**Must:**
- Show the warning exactly when the row the link names has a code and the request's pending sign-in cookie does not list that row (`docs/behavior/access.md`, "Accounts and signing in").
- Leave the `GET` changing nothing: no row is consumed, the pending sign-in cookie is neither written nor deleted, and no account or seat cookie is set.

**Must not:**
- Say anything about the account or the row that the page does not say already.

A browser that asked still sees the warning if it has since asked for another address, signed in or out, or asked more than five times (the cookie keeps the newest five). The warning is a question, so it stays true there.

### FR-3: Nothing else moves

**Must not:**
- Add a route, a cookie, a column or a token.
- Change who may claim a seat, when a claim is offered or where the callout sits.
- Change what a claim, a reissue or a step-in does.

## Design and Contracts

### Data Model

- No change.

### Interface Contracts

- No new or changed address, parameter or status code.
- The stranger response stays one set of bytes for every viewer and for an existing and a missing game (`docs/behavior/secrecy.md`, "The stranger response").
- Native shells show the same new words on the same pages. No path-configuration change.
- No stylesheet rule is added.

## Non-Functional Requirements

### Performance

- No new database query: the link page already loads the row, and the check compares its id with the pending cookie.

### Security

- No route, token or check changes. The seat reaches the app only through the account claim, which is stored on the seat, offered only to the cookie holder, refused for the host's foreign seats, removed by a reissue, and shown to others only as "An account holds this seat".
- A claimed seat opens wherever its account signs in, with no history row. That is the claim's existing rule. These words lead more players to use it, so two existing reaches matter more: a shared screen signed in as the host opens the host's claimed seat, and **on an instance with no mail the sign-in link and code are in the operator's log, so the operator (often the host) can sign in as a player and read a claimed seat's orders unrecorded.** The second is accepted as `access.md`, "Accounts and signing in", already accepts that the log's reader can sign in as anyone; the guide Issue says so too.

### Reliability

- No new failure path.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| Nothing holds the seat any more | Ask the host; the reissue clears that seat's saved orders for the phase |
| A new code is scanned, on a phone with the app | It opens wherever the phone sends it; if that is not where the seat is wanted, claim it there and sign in there |
| A host with one phone reissues their own seat | The code is on the only screen that could scan it: copy the link printed under it into the browser (the link is plain text, shown once) |
| Many players at one table ask for sign-in links at once | Past 10 requests in 3 minutes from one address, "Too many tries"; wait. A link already sent stays good for 15 minutes. The limits are unchanged (FR-3) |
| A second power was already taken in the app | That cookie wins there. The host reissues the extra seat; its cookie stops working and the account's seat opens |
| Another account holds the seat, or this account holds another seat in the game | The existing callouts; release on the account page, or ask the host |
| The game is retired | It is on no home list; Account, "Your seats", "Open" |
| The instance has no mail | The code is in the operator's log (Security) |
| The link's button was already pressed somewhere else | The typed code is refused with "That code didn't work"; "Send again" gives a new one |

## Open Questions

None.

## Out of Scope (Future Considerations)

- A transfer code (option B), if tables turn out to have players who will not give an email address.
- Moving the claim callout higher on the seat page.
- Showing the site's address in the lost-seat words.
- A tappable seat link on the reissued seat's page.
- Changing the signed-in home page's "You have no games yet" box, which shows above the lost-seat line.

## Manual checks owed

On a real iPhone, by the maintainer: with no native app installed, a QR code read by the Camera app and a link tapped in Mail both open Safari and not the icon; a passkey made in Safari signs the icon in.

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2026-12-28 | Initial draft |

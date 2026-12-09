# Navigation

Which pages push onto the stack, which open as sheets, and why. These rules bind both shells: the bundled rules live in one file both platform libraries read, and a copy the server serves can replace them. A shell's own navigation code goes no further than the start page's Server button, the Account button, the Close control on every sheet, the flag that loads a page fresh when Back reveals it after a sheet, the push of Sign in when a warm sheet's page redirects to it, the removal of the sign-in pages from the stack when a sign-in form redirects away, switching servers, and the "Can't reach" screen (`server.md`).

## The rules file

`mobile/path-configuration.json` is in Hotwire Native's path-configuration format, which the iOS and Android libraries both read. It is bundled in each app, and it is the first source of rules and the fallback.

**A served copy replaces the bundled rules.** The current server's own copy, when it has one, applies in place of the bundled file for that server's pages; the two are never merged, because the served document is complete and a merge would keep a rule the web release has removed. The shell fetches it at launch and after each server switch and stores no copy (`server.md`, "The served rules"), so a copy from one server never applies to another. Anything but a direct 200 with a JSON object holding a `rules` list is no served copy, and neither is a document the library cannot decode: the bundled rules stay in force. A page the served rules do not name pushes. Rules that arrive after a page has been proposed apply from the next visit: the page on screen and the pages already on the stack keep the presentation they were given, because the library reads a page's rules only when a visit begins. The one exception is a page whose web view the library rebuilds after the web content process is terminated: it re-reads the rules and replaces the page with a fresh visit of the same location, so a page pushed under the bundled rules can come back under the served ones.

**The tables below describe the bundled rules at an app release.** A served copy may differ from them, and that drift is expected and harmless: a web release changes its sheets without an app release, and a shell that cannot get the served copy is still correct, only as of the app's release.

Each rule has a list of regular-expression `patterns` and a set of `properties`. Every rule whose pattern matches a page's location applies, in the order the file lists them, and a later rule's property replaces an earlier one's. The file has three rules, in this order:

| Rule | Patterns | Properties | What it does |
|---|---|---|---|
| Every page | `.*` | `context: default`, `pull_to_refresh_enabled: true` | Pushes the page, and lets a person pull down to reload it |
| The start page | `^/$` | `presentation: replace_root` | Resets the stack to the start page |
| Sheets | one pattern per sheet page (below) | `context: modal`, `pull_to_refresh_enabled: false` | Opens the page as a sheet. Pull to refresh is off because pulling down is how a person dismisses a sheet |

The file's `settings` are empty.

**Sheet patterns are anchored at both ends.** Each starts with `^` and ends with `/?(\?.*)?$`, so it matches the page with or without a trailing slash and with any query string, and nothing longer. The library matches a rule against the path and the query string together, so a pattern without that ending would miss a sheet page that carries a query, and a pattern without `^` would match the same words deeper in another path. Game pages are written `^/games/[^/]+/…`, where `[^/]+` stands for the game's public id or another single path segment; an order picker's province is `[^/?]+`, so a query string is never read as part of it.

**The rules are pinned by a test.** A table of paths, each marked as a sheet, a push or the start page, is checked against the bundled file on every run. A path added to or taken from the sheets below changes that table in the same pull request.

## Pushing, and going back

- **A page pushes by default.** Any location no rule marks as a sheet pushes onto the stack, with the platform's Back to return.
- **Unknown paths push.** A page the file has never heard of gets the catch-all rule, so an older or newer web release never breaks a shell: the worst case is a form that pushes instead of opening as a sheet.
- **The library's own stack behavior is kept.** Going to the page directly below the top one pops back to it, and going to the page already on top replaces it. No shell adds navigation code for this.
- **The start page resets the stack.** Exactly `/` replaces the whole stack with itself. An older web release draws a header with a "Trucebearer" link on every page, even inside a shell, and the `^/$` rule keeps a person who follows it from piling a second start page on top of a deep stack. The current web release leaves the header out of a shell's pages, so the rule costs nothing there.
- **The start page is the current server's.** A shell recognises the start page by an exact match between the location and the current server's start URL (its origin followed by `/`). Only that page carries the "Server" button (`server.md`, "Reaching the Server screen").
- **Sign-in pushes.** `/sign-in` and its steps (`/sign-in/check`, `/sign-in/link` and the rest) are not sheets. Signing in takes several steps and ends on a different page from the one it started on, so a sheet would buy nothing. Once a sheet's web view has loaded a page, a redirect from that sheet to Sign in pushes it too, so Back returns to the page the sheet opened over (see "Sheets").
- **A sign-in form ends as a visit.** The typed sign-in code, the emailed link's confirmation and "Sign out" are Turbo forms, so each ends as a visit to the page the web app redirects it to, whichever screen the form was on ("Check your email", "Your account"). When that page is the start page, as it is for "Sign out" and for a code or a link with nowhere else to send the person, the `^/$` rule resets the stack to it: the person lands on it with no Back and with the "Server" button, signed in after the code or the link and signed out after "Sign out". That visit fetches the page, so it shows the new state without a pull. A code or a link usually has somewhere else to send the person, and "Sheets", "After a sign-in form", says what the stack holds then. The web app turns Turbo off on none of these forms, so a shell never loads a page in place after one.
- **Back shows the page as it was left, except a page that opened a sheet.** Going back restores the page underneath from Turbo's cache without asking the server, scroll position included, so the person sees the page as they left it. The one page that cache does not cover is a page that opened a sheet: it loads fresh (see "Sheets"). Pulling down reloads a page that allows it.
- **Links to another host open in the system's in-app browser.** This is the library's default, and no rule changes it. On iOS that browser is Safari's view controller; on Android it is a Custom Tab.

## The Account button

The web app leaves its own header out of a shell's pages, and that header holds the only link to "Sign in" and "Account". A button in the native bar takes its place, on the trailing side of the start page and of every page that pushes.

- **One button, one target.** It opens the current server's `/account`, read at the tap, so a switched server is followed. The web app resolves the rest: signed in, `/account` is the Account page; signed out, it redirects to `/sign-in`. (`/sign-in` signed in redirects to `/account`, so either address would do.) The shell therefore holds no account state and asks nothing of its own, and the button has one label, "Account" for screen readers and a person icon, whether or not the person is signed in. The page that opens says which one it is.
- **One page.** The library replaces a followed redirect, so signed out the stack gets Sign in, not Account and then Sign in, and one Back returns to the page the person was on. Tapping the button while Account is on top replaces it with itself. Tapping it on Sign in pushes a page for `/account`, whose redirect matches the Sign in page below it, so the library pops back to that page and the one Sign in page stays. No shell code is involved; a redirect out of a sheet is the one case where the shell steps in ("Sheets").
- **After signing in.** The web app stores a return path for a signed-out visit to `/account`, so signing in lands the person on Account, with the pages they had before signing in beneath it and no Sign in or "Check your email" page among them ("Sheets", "After a sign-in form"). A web release that stores none sends a fresh sign-in where it sends any other: the offer to add a passkey on a first sign-in, else the start page. The button promises to reach Account or Sign in, nothing more.
- **Beside the other controls.** Server (start page) and Back (pushed page) are on the leading side, so the Account button never competes with them.
- **Not on a sheet.** A sheet is one form or confirmation a person finishes or dismisses, and Account opened inside it would leave them in a modal flow. The trailing side of a sheet's bar carries Close instead, so a sheet has no Account button, nor has the Server screen, which is outside the navigator. To reach Account from a sheet, close it first.
- **The screen, not the page.** The button belongs to the screen a visit opens. A visit that pushes opens a screen with the button, whatever page later loads in it, and a visit that opens a sheet opens a screen without it (see the sheet redirect below). The "Can't reach" screen and the library's error view cover a page whose bar still carries the button, which then only fails again.
- **An older web release** still draws its own header, with its own "Sign in" or "Account" link, inside a shell. Both then show and lead to the same pages. The shell hides nothing a page shows, and nothing detects such a release.

## Sheets

A page opens as a sheet when it is a single form or a confirmation, reached from another page. The sheet slides up over that page and leaves it in place underneath. Every sheet, and every step a sheet pushes inside itself, shows the system's Close item on the trailing side of its bar. It dismisses the whole sheet, as swiping it down does, and asks nothing first, because the web page owns whatever the person typed. The item is the system's, so the system labels it (VoiceOver reads "Close, button", in the person's language), sizes it and answers Switch Control and Voice Control for it; the shell sets no label of its own. A later step also has the sheet's own Back on the leading side, which goes back one step, so the two never compete. Close is on every sheet and not an extra because an iPhone in landscape presents a sheet full screen, where no swipe dismisses it, and Close is then the only way out. A sheet whose page fails to load keeps its bar, so it can still be closed. A link on the page such as "Back" or "Not now" dismisses the sheet too and returns the person to the page underneath.

**A sheet's bar title is its page's title, followed for as long as the sheet shows that page.** The sheet watches its web view's title while the web view is its own, so the bar follows a redirect or a form that changes the page inside the sheet, and a sheet that opens after one that showed Sign in says what its own page says ("New game" after signing in, not "Sign in"). The library's own copy of the title to the bar happens once, when a visit renders, and a web view reports a new title only after the page has swapped, so that copy can be the title of the page the web view showed before. The sheet stops watching when its web view is taken from it and when the sheet goes away, so it never follows a web view another page now owns. An empty title, which a page reports between loads, leaves the last title on the bar. Pushed pages keep the library's copy.

Finishing a sheet goes wherever the form sends them:

- **Back to the page underneath.** The library closes the sheet and reloads that page in place, with no second copy on the stack. The host's confirmations (revealing, closing joining) return to the host page this way, and the order picker's last choice returns to the orders list, which then shows the order.
- **To a page that pushes.** The library closes the sheet and pushes that page, as creating a game does with the game's host page, whose Back returns to the start page.
- **To another step of the same sheet.** A sheet page that links to itself with a different query, as the order picker does for each step of an order, pushes inside the sheet, with the sheet's own Back to the step before.
- **To Sign in.** A signed-out person who taps "Create a game" is sent to Sign in. The sheet shows it, or the shell pushes it, depending on the sheet's web view (below).
- **To the start page.** "Not now" on the offer to add a passkey (or, in an older web release, the header's "Trucebearer" link) closes the sheet and resets the stack to the start page.

**The page that opened a sheet loads fresh the next time Back reveals it after a push.** When a sheet opens, the shell flags the page on top of the stack. If a push later covers that page, then the first time Back reveals it, the shell clears the web view's Turbo snapshot cache just before the library's restore visit, so the page asks the server once and shows current content; the scroll position is still restored. The flag is cleared as it is used, and a Back swipe the person cancels sets it again, so the Back that completes still loads fresh. Back to any other page restores it from Turbo's cache as it was left. The flag is set when the sheet opens, not when it ends, because a form that redirects is proposed after the library has already closed the sheet, so nothing at the end says a sheet was up; the opening is the one moment every way of finishing a sheet shares. The price is that a page that opened a sheet which was closed with nothing finished loads fresh once on its next Back after a push: one unneeded request, accepted because a stale page is the worse fault. Closing a sheet makes no request, because the page beneath is still on screen. The cache is cleared whole, so a page deeper in the stack may also ask the server when Back reaches it.

**A sheet's redirect to Sign in is followed in the sheet, or pushed.** When a signed-out person taps "Create a game", `/games/new` redirects to Sign in, and what happens depends on the sheet's web view:

- **The first time since the app started, or since the server last changed, that a sheet loads a page,** the web view follows the redirect itself and the sheet shows Sign in, with Close and no Account button. The library proposes no visit, so the shell does nothing. The form's next step, "Check your email", pushes, so sending the email closes the sheet and pushes that page, and the start page beneath, flagged when the sheet opened, loads fresh when Back reaches it. The typed code then ends as a visit to the page the web app stored, the Create a game form, which opens as a sheet over the start page ("After a sign-in form", below).
- **Once the sheet's web view has loaded a page (a warm sheet),** Turbo follows the redirect and proposes Sign in as a replacement. The library has by then closed the sheet, and would replace the page beneath with Sign in, which would have no Back and, no longer being the start page, no "Server" button. The shell pushes Sign in instead. The page the person tapped from stays beneath it, and Sign in has Back and the Account button, as any pushed page does. Back returns to that page, which was flagged when the sheet opened and so loads fresh. Sending the email pushes "Check your email" on top of Sign in, and Back from there goes to Sign in and then to the page beneath while the person is still signing in. The typed code ends as a visit to the Create a game form, which opens as a sheet over the start page, with Sign in and "Check your email" removed ("After a sign-in form", below).

The shell keeps one fact for this: whether a sheet opened and no other proposal has been handled since. A redirect out of a sheet is the next proposal after the sheet's own, and a redirect in the main stack is always preceded by the proposal that began its visit, which clears the fact. A proposal is pushed instead of replacing when that fact holds, it is a followed redirect proposed as a replacement in the default context, and its destination is exactly the current server's `/sign-in`, whatever its query string. The shell then rejects the proposal and routes the same page as an advance, which pushes. A path rule cannot do this, because a rule sets a page's context and presentation and never the visit's action, and it would also apply to the main-stack redirects that must replace.

**After a sign-in form, no sign-in page stays beneath the destination.** The typed code, and the emailed link's confirmation once the app opens links, is a Turbo form on a sign-in page. The web app redirects it to where signing in lands: a return path an earlier visit stored (Account, Create a game, a game), else on a first sign-in the offer to add a passkey, else the start page. Whichever it is, no Sign in or "Check your email" page stays on the stack:

| The code lands on | The stack ends as | Back |
|---|---|---|
| The offer to add a passkey | The sheet "Add a passkey" over the start page, which loads fresh | None on the sheet. Close, a swipe and "Not now" show the start page. Adding a passkey ends with a visit to Account, which closes the sheet and pushes Account over the start page, whose Back shows the start page |
| Create a game | The sheet over the start page, signed in | None on the sheet; Close shows the start page |
| Account, or a game | The page pushed over the pages the person had before signing in | One Back shows the page before |
| The start page | The start page alone (its own rule resets the stack) | None |

Left alone, the library does not do this. It pops the form's page, "Check your email", when the destination opens as a sheet, on the assumption that it is a page the redirect pushed; that reveals Sign in, whose restore asks the server, is redirected to Account and closes the sheet, so the sheet never shows and Back leads to Sign in again. It pops nothing when the destination pushes, so Account sits over Sign in and "Check your email", and each Back lands on a page that redirects to Account again.

The shell acts when all of these hold: the proposal is a followed redirect proposed with `advance` (a form's; a link's is proposed with `replace` and keeps the library's behavior); no sheet is presented (a form inside a sheet is the library's); the page on top of the stack is a sign-in page; the destination is neither a sign-in page nor the start page; and the destination keeps the default presentation. A sign-in page is the current server's `/sign-in` or any path under `/sign-in/`, whatever the query string, and a page counts when either the address its screen was made for or the address its web view last held is one: a web view that follows a redirect before Turbo has started proposes nothing, so a screen made for `/account` can show Sign in. The decision is one pure function, and the shell then does one of two things, because the library has already done different things by then:

- **A destination that opens as a sheet.** The library has popped the form's page, so Sign in is on top. The shell resets the main stack to the start page with the library's `clearAll`, which ends with a visit that loads the start page from the server, and the sheet then opens over it. The page the person was on before signing in is not kept: the sheet opens over the start page.
- **A destination that pushes.** The library has popped nothing. The shell drops every sign-in page from beneath the top without animation (the top stays on screen, so nothing is shown or restored, and the stack's first page stays whatever it holds), then routes the destination again as a `replace` with the response it already has, and rejects the first proposal. The library replaces the form's page, and the new proposal passes the rule unchanged because it is not an `advance`. Resetting first and letting the library push afterwards is not used: both are visits of the main session, and the push cancels the reset's.

A rule in the path configuration cannot say this: a rule sets a page's context and presentation, never what happens to the stack.

**What this leaves alone.** Sign in's own steps keep Back: the email form pushes "Check your email" and "Send again" returns to Sign in. A form inside a sheet, a link that redirects, a form that ends on a page that pushes from a page that is not a sign-in page (creating a game), and "Sign out" (whose destination is the start page) behave as before. A web release that moves Sign in leaves the library's behavior, because the page is no longer recognized.

**Known gaps.** Signing in with a passkey is not a form: its page's script ends with a full page load inside the Sign in screen, which proposes nothing, so the rule cannot act and the landing page loads in the Sign in screen, which stays on the stack. The emailed link's confirmation is covered by the rule but cannot be reached until the app opens links (Issue #243).

**What the push leaves alone.** Every other redirect keeps the library's behavior: a form that ends on another page (creating a game) is proposed as an advance and pushes; a redirect to a sheet stays in the sheet; a redirect out of a warm sheet to any other page that pushes replaces the page beneath; and a redirect in the main stack, such as the Account button signed out or a pushed page that sends a signed-out visitor to Sign in, replaces the page that redirected, so one Sign in page stays. The library's stack rules still apply to the pushed page: with Sign in already on top it replaces itself, and with Sign in beneath the top the stack pops to it.

**Two visits start with no proposal, so the fact can still be set when their redirect arrives:** a Back restore of a page that is not in Turbo's cache, and a refresh of the page already showing, such as a live results page's. If either redirects to Sign in after a sheet was closed over a page and nothing else was handled, Sign in is pushed where the library would have replaced the page. The cost is one extra page.

**The shell does not rely on the sign-in path.** It is not among the paths the web app keeps stable (`docs/architecture.md`, "The boundary between the app and the native shells"). If a web release moves Sign in, the destination no longer matches and the library replaces the page beneath, as it would without this rule. Nothing breaks.

These pages are sheets (`:game` is a game's public id, and the other `:` names are single path segments):

| Page | Path |
|---|---|
| Creating a game | `/games/new` |
| Closing a game (host) | `/games/:game/host/close` |
| Revealing a phase (host) | `/games/:game/host/phases/:number/reveal` |
| Reopening a phase (host) | `/games/:game/host/phases/:number/reopen` |
| Drawing a game (host) | `/games/:game/host/phases/:number/draw` |
| Stepping in for a seat (host) | `/games/:game/host/seats/:power/phases/:number/step-in` |
| Reissuing a seat's link (host) | `/games/:game/host/seats/:power/reissue` |
| The order picker for one province | `/games/:game/phases/:number/orders/:province` |
| The order picker, while stepped in for a seat (host) | `/games/:game/host/seats/:power/phases/:number/orders/:province` |
| Adding a unit in the position editor (host) | `/games/:game/host/phases/:number/position/units/new` |
| Adding a passkey | `/account/passkeys/new` |
| Removing a passkey | `/account/passkeys/:id/remove` |
| Renaming a passkey | `/account/passkeys/:id/rename` |
| Releasing a claimed seat | `/account/seats/:game/release` |

Every other page pushes. In particular the game page, the host page, the history, the orders list, the results pages, the position editor and its other screens, the seat QR page, the host and seat link pages, the join pages, the account page, the About page and sign-in all push: each is a page a person reads or moves on from, not a single form they return from.

When a web release adds a page that is a single form or confirmation, or turns one into something else, the sheets here and in the bundled rules file change in a `mobile` pull request of their own (`docs/repository-layout.md`, "The native shells").

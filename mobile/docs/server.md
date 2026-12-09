# The server

Which server a shell talks to, how a person chooses another, and what a shell shows when its server cannot be reached. These rules bind both shells. Where a rule needs an iOS mechanism named, an "On iOS" note says so.

## The default

A shell opens `https://play.trucebearer.app`, the hosted instance, on first launch, with no questions asked. A person who plays on a self-hosted instance points the app at it from the Server screen (below), once.

## Addresses

The Server screen takes a host name, with or without a scheme, and an optional port. What it stores is an origin: a scheme, a host and a port, nothing else.

- **The stored form.** The scheme and host are lowercase, a port that is the scheme's default (443 for `https`, 80 for `http`) is dropped, and there is no trailing slash: `https://play.example.org`, `https://play.example.org:8443`, `http://localhost:3000`. An IPv6 host is written in brackets, `http://[::1]:3000`.
- **What is cleaned up.** Spaces around the text are ignored, as are a different case and a single trailing `/`. `  https://Play.Example.org/  ` is stored as `https://play.example.org`.
- **A bare host gets `https`.** `play.example.org` becomes `https://play.example.org`, and `192.168.1.20:3000` becomes `https://192.168.1.20:3000`.
- **`http` only on the local network.** Plain `http` is kept only when the person types it and the host is on their own network: `localhost`, a name ending in `.local`, an IPv4 address in 127.0.0.0/8, 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 or 169.254.0.0/16, or the IPv6 loopback `::1`. Any other `http` address is refused. This lets a person reach a development server (`bin/rails server`) without the app ever sending a session cookie in clear text over the internet.
- **Leading zeros are not local.** An IPv4 address with a leading zero in any part, such as `010.0.0.5` or `192.168.01.20`, never counts as local, because different resolvers read such a part differently, some as octal: `010.0.0.5` can reach the public address `8.0.0.5`. Over `http` it is refused; over `https` it is kept as typed.
- **What is refused as more than a host.** A path (`play.example.org/games`), a query, a fragment, or a user name or password (`https://user@play.example.org`).
- **What is refused as not an address.** Empty text, text with a space inside it, a scheme other than `http` or `https`, a scheme with no host, a port outside 1 to 65535, a host name with a trailing dot or two dots in a row, and a host with characters a plain ASCII host name never holds, which includes an internationalised name typed in its own script.

How an address is shown back to the person: an `https` origin without its scheme (`play.example.org`), and an `http` origin in full (`http://localhost:3000`), so the insecure scheme is always visible.

## Remembering the server

- **Where it is kept.** The current server's origin is stored in the app's preferences under the key `ServerOrigin`.
- **Read once, at launch.** A shell reads the preference when it starts and keeps the current server in memory from then on. A missing value, a value that is not a string, and a string that is not exactly an origin in the stored form above all mean the default server, so a damaged preference never strands the app.
- **Saved only after a check.** A new server is saved only once it has answered (below). Saving updates the server in memory and the preference together.

**On iOS.** The preference is `UserDefaults`. A launch argument `-ServerOrigin <origin>` sits in the argument domain, which shadows the stored key for the whole launch. That is how the UI tests point the app at their fixture server with no test-only code in the app, and how the scheme's Test action keeps the app that hosts the unit tests off the hosted instance (`-ServerOrigin http://127.0.0.1:59999`). It is also why the store keeps the current server in memory: under such an argument, a value saved during the launch can never be read back from the preferences in that launch.

## The check

Before a server is saved, the shell asks it whether it answers.

- **The request.** `GET <origin>/up`, the web app's health route. `docs/architecture.md`, "The boundary between the app and the native shells", records that the app keeps it answering 200 with no session.
- **Fresh, bare and bounded.** The answer never comes from a cache, so a server that has gone away is not taken for one that answers. No cookie goes with the request, because the question needs no session and a server not yet chosen gets nothing from the app. The whole check takes at most ten seconds, not ten seconds between bytes, so a server that answers slowly cannot hold Save, Cancel and the sheet disabled indefinitely.
- **Only a direct 200 counts.** Any other status is no answer. A redirect is not followed and counts as no answer, because a server that sends the app elsewhere is not the server the person asked for. A failure to connect, a timeout and a certificate the system does not trust are no answer too.
- **What it proves.** That a server answers at that address, not that it runs Trucebearer. Any server that answers 200 at `/up` passes; the person chose the address, and the pages that load next show what it is.

## The served rules

A shell also asks the current server for its navigation rules, and uses them in place of the bundled ones (`navigation.md`, "The rules file").

- **The request.** `GET <origin>/native/path-configuration/v1.json`. `docs/architecture.md`, "The boundary between the app and the native shells", records that the web app serves it with no session.
- **When it runs.** At launch, which includes the system rebuilding the app's window, for the server the shell opens on, and again after each switch, for the server it switches to. Nothing else starts it: not foregrounding, not "Try again", not a timer. A server that was down at launch keeps the bundled rules until the next launch or switch. It never holds up a page, which loads at once under the bundled rules, and a failure shows no error.
- **Fresh, bare and bounded, like the check.** No cache answers it, no cookie goes with it, and the whole fetch takes at most ten seconds. A redirect is refused, because a server that sends the app elsewhere is not the server the person chose.
- **What counts as no served copy.** Anything but a direct 200 whose body is a JSON object holding a `rules` list: another status, a redirect, a body that is not JSON or has no list, a body over 512 KiB, a timeout, a failure to connect, a certificate the system does not trust. A document the library cannot decode counts too. The bundled rules stay in force. A document whose list is empty is a served copy: the person chose the server, and the shell does not second-guess a document beyond this, so only the library's own default rules apply with it.
- **Nothing is kept.** The copy lives in memory for the server it came from. A switch, and a new launch, start from the bundled rules, and an answer for a server the person has already left is dropped, so one server's rules never apply to another.
- **HTTP caching headers are ignored on purpose.** The shell makes one request per launch and one per switch, and honouring `Cache-Control` or `ETag` would need a stored copy keyed by a URL every server shares. The document is small and a launch is rare, so a web release reaches a shell at its next launch or switch.

**On iOS.** The shell fetches the document itself with an ephemeral session and hands the library its bytes as a data source after the bundled file, which the library loads synchronously and replaces the bundled rules with. It never uses the library's server source: that source writes one cache file named for the last part of the address, which every server shares, so one instance's rules would apply to another and would survive a failed fetch.

## Reaching the Server screen

The Server screen opens as a sheet from two places only:

- **The "Server" button** in the native bar of the start page, the current server's `/` (`navigation.md`, "Pushing, and going back"). No other page has it, so it is never inside a sheet and never competes with Back. Going Back through the stack returns to it, and so does an older web release's header "Trucebearer" link from any page.
- **"Change server"** on the "Can't reach" screen (below).

## The Server screen

| Part | Copy | What it does |
|---|---|---|
| Title | Server | |
| Cancel | Cancel (the platform's own cancel button) | Closes the screen. Nothing changes |
| Field | labeled "Server" for screen readers | Starts with the current server, shown as above. A URL keyboard with no autocorrection, autocapitalization or spell checking |
| Use the default | Use the default | Puts `play.trucebearer.app` in the field and clears any message. It saves nothing |
| Save | Save | Checks the address in the field. The keyboard's Go key does the same |

**Saving.** Save first checks that the text is an address (above). If it is not, a message says why and the server is not asked. If it is, the shell asks the server (above). Nothing is saved on a refusal or when no server answers; the message stays under the field until the next Save or "Use the default", and it is announced to screen readers.

| When | Message |
|---|---|
| The field is empty, or the text is not an address | Enter a host name, such as play.example.org. |
| The text has a path, query, fragment or user name | Enter only the host name, with nothing after it. |
| The text is `http` to a host that is not on the local network | Use https, unless the server is on your own network. |
| The server did not answer with a 200 | No server answered at that address. |

**While the check runs** Save shows that it is working, and the field, "Use the default", Save and Cancel are disabled. The sheet cannot be swiped away either. Nothing on the screen can start another change or leave it, so an answer never arrives after the person has backed out.

**When the server answers,** the sheet closes with its controls still disabled, so nothing can be tapped on the way out, and then the shell saves the new server and switches to it. Switching rebuilds navigation from nothing on the new server's start page, so no page or history from one server survives into another. Cookies are kept per host by the system's web data store, which switching does not clear, so a person who switches back finds themselves still signed in.

## The "Can't reach" screen

When a page cannot load because no usable HTTP answer came back, a shell covers the page with its own screen in place of the library's error view. That includes a connection that failed or timed out, a certificate the system does not trust, a request the system's transport security blocked, and too many redirects:

| Part | Copy | What it does |
|---|---|---|
| Message | Can't reach `<server>`. (the current server, shown as above) | |
| Try again | Try again | Removes the screen and loads the page again. A load that fails again shows the screen again |
| Change server | Change server | Opens the Server screen over it. Cancelling there leaves the "Can't reach" screen in place |

When the server did answer, the library's own error view stays: an HTTP error status from the server, or a page whose Turbo JavaScript did not load. "Change server" would not help there. If a reload ends that way, the library's view replaces the screen.

- **The screen goes when the page loads.** A page that renders has loaded, so the screen over it is removed, whatever started the load: "Try again", Back returning to the page, or the library reloading the page by itself after its web view's process ended or when the app returned to the foreground. Unless the person tapped "Try again", a screen reader is told that the screen changed (below).
- **Leaving lets the page go.** Whichever way the person leaves (Back, closing the sheet the page is in, "Change server", or the stack being replaced), the page and its web view are released. The screen holds nothing that holds the page.

**On iOS.** "Try again" asks the page, which the screen holds weakly, to reload through its session (`Visitable.reloadVisitable()`). It does not keep the retry handler the library passes with a failure, because that handler holds the page and the screen is a subview of the page, so the two would keep each other alive after the person left. `ShellWebViewController`, the base of every page the shell shows, removes the page's screen in `visitableDidRender()`. The screen shows for every `HotwireNativeError.web`, which covers the failures above, both on a page's first load and on a visit inside a loaded page; `.http` and `.load` keep the library's error view. `Info.plist` sets App Transport Security's `NSAllowsLocalNetworking`, the system's narrow exception for local-network hosts, rather than allowing `http` everywhere, and `NSLocalNetworkUsageDescription` gives the reason the system shows the first time the app reaches a server on the person's own network.

## Large text and screen readers

At the largest accessibility text size, in portrait and landscape, on the smallest supported phone, the Server screen and the "Can't reach" screen both scroll and nothing on them is cut off. Every control can be reached and tapped, and a screen that fits does not scroll: the "Can't reach" screen is then centered in the safe area, and the Server screen stays at the top.

- **The keyboard.** With the keyboard up, the Server screen's controls scroll into view, and so does its message after an invalid Save, so the person never types or reads behind the keyboard.
- **The "Can't reach" screen is announced.** When it appears, a screen reader is told that the screen changed and moves to its message, "Can't reach `<server>`.", so a person who cannot see the screen learns that the page did not load. Each time the screen is shown it is announced once. When it goes away because the page loaded, and not because the person tapped "Try again", a screen reader is told that the screen changed, so it does not keep a focus on controls that are gone.
- **The page behind it cannot be reached.** The screen covers the page, so a screen reader would otherwise still find the page's content under it. The content is hidden from the screen reader while the screen shows. The native bar stays reachable (its title, Back and the "Server" button), so the person can still leave.

**On iOS.** The "Can't reach" screen's stack of views sits in a scroll view pinned to the safe area, which is what lets it scroll at large sizes and stay centered when it fits. The screen posts `UIAccessibility.Notification.screenChanged` with its message once its page is in a window and no transition is running: a page that is mid-push is announced when the transition completes, and a page not yet in a window is announced when it gets one. `accessibilityViewIsModal` hides the page's content from VoiceOver. The UI tests launch the app with `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL` to check both screens at the largest size.

## Signing in inside a shell

A shell signs in with the web app's own pages, and the session cookie lives in the shell's web data store, apart from the phone's browser, so it lasts across launches and a person signed in in the browser is not signed in in the app.

- **The typed code works.** "Sign in" and "Check your email" push, and typing the eight-digit code from the email signs the person in inside the shell. A person reaches Sign in from the Account button in the bar of the start page and of every pushed page (`navigation.md`, "The Account button"). The code ends as a visit to the page the web app redirects to (a stored return path such as Account or Create a game, else the offer to add a passkey on a first sign-in, else the start page), and no Sign in or "Check your email" page stays beneath it (`navigation.md`, "Sheets", "After a sign-in form"). Signing in with a passkey is the exception: it ends with a page load inside the Sign in screen, which stays on the stack.
- **The emailed link leaves the app.** The shell has no associated domains, so the link opens the phone's browser and signs in the browser, not the app. The typed code is the way in inside the shell.
- **Whether a passkey is offered depends on the instance, and it fails in the simulator either way.** A web view hands passkeys only to an app its site is associated with, so the web app offers an iOS shell passkeys only on an instance that names the app in `TRUCEBEARER_IOS_APP_ID` (`web/docs/behavior/native-shells.md`, "Passkeys in a shell"). With it unset, as on a local server started without it, the shell sees one sentence, "Passkeys work in your browser on this server, not in this app.", on the Sign in page in place of "Sign in with a passkey", on Account in place of the "Add a passkey" link, and on the add-a-passkey page in place of its control; the typed code signs in as ever, and a new account lands on the start page unless a return path was stored. With it set, even to a team ID and bundle identifier the shell is not signed with, the same pages show "Sign in with a passkey", "Add a passkey" and "Add a passkey on this device". Tapping that in the iOS simulator against a local server asks the server for its options and then fails at once, with no system prompt, and the page says "That was cancelled. You can try again, or use the email link." The shell has no associated domains, so it fails whatever the instance names. Issue #243 gives it them.

Not yet known: what a passkey and the typed code do on a real iPhone against the hosted instance, which signing in there settles.

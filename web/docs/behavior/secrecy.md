# Secrecy

What the app keeps from people who have no right to see it, in one place: what a stranger is shown, how guessing is slowed, how pages and cookies are protected, and how the specs prove it. The instance can be reached from the internet (`docs/architecture.md`, "Hosting"), so every control here is tested in a request spec.

## Order secrecy

Not yet written: lands with the #182 phase lifecycle pull request.

## The stranger response

One page answers every request that has no right to a game page, host page or link: "We can't find that page.", with status 404, a link to the home page, and the lost-seat line "Lost your seat? Ask the host for a new QR code." (`games-and-joining.md`, "The home page"). The line is part of that one answer, the same for everyone, so it reveals no game.

- **When it is shown, identically:** for an unknown game, a known game with no cookie, a cookie that does not match, a host page asked by a seat cookie and a seat page asked by the wrong kind of cookie, a bad link token, a missing token, and the old cookie or old token of a reissued seat. A stranger is never redirected to the code page and never told that a game exists, is closed or has seats. Join codes, which are a different door, have their own matching rule (`games-and-joining.md`, "Joining a game").
- **What "the same" means.** The responses for a game that exists and a game that does not have the same status, body, `Content-Type`, `Cache-Control`, `Referrer-Policy` and the `host_` and `seat_` `Set-Cookie` lines (with the game id in a cookie name replaced by a placeholder), under each of four conditions: no cookie, a junk cookie for the id, a cookie for another game, and the seat cookie on a host page. Rails' own session cookie is left out of every comparison, because it is set on every page that has a form token and its value differs each time.
- **Cookies a stranger page deletes.** It deletes a `host_` or `seat_` cookie that the request presented for the id in its path only when that cookie fails verification for that id; a game that does not exist counts as a failure. So junk cookies are deleted the same way for a game that exists and one that does not, and the `Set-Cookie` header tells a stranger nothing. A cookie that verifies is never deleted by a stranger page or a bad link, so nobody can strip a host's or a player's cookie by sending them to the wrong URL.
- **A cookie that cannot be verified, for any reason,** shows the stranger page and never an error page.
- **A game's name is no oracle.** A named game and a missing game still answer identically.

## Guessing is slowed down

Rails' `rate_limit` is used, keyed by the client's address. A refusal is a page with status 429 whose only text besides the header is "Too many tries. Wait a few minutes and try again.", the same for every bucket.

| Bucket | Requests | Limit |
|---|---|---|
| Code lookup: `POST /join` and `GET /join/<code>` | together | 30 per minute |
| Taking a power: `POST /join/<code>/seat` | | 30 per minute |
| Creating a game: `POST /games` | right or wrong | 10 per 5 minutes |
| Opening a link: the seat link and the host claim link | together | 20 per minute |

Signing in has its own limits (`access.md`, "Accounts and signing in").

- Every request in a bucket counts, whether it succeeds or not. A bucket shared by two controllers has an explicit shared scope, and two limits in one controller have different scopes or names, because Rails keys a bucket by scope, name and address.
- A client is its IPv4 address, or the first 64 bits of its IPv6 address (so two addresses in one /64 share a bucket), and an IPv4-mapped IPv6 address counts as its IPv4 address. Behind the tunnel, `remote_ip` is the player's address as Rails reads it from `X-Forwarded-For` through the proxies it trusts, so players behind the proxy do not share one bucket. If the proxy chain changed so every request seemed to come from one address, all strangers and players would share one bucket; whether the real instance gets the client's address through kamal-proxy and the tunnel is checked on the instance by the maintainer after a deploy.
- The refusal is rendered by giving `rate_limit` a `with:`, because Rails' default raises an exception and the app has no 429 page of its own.
- The cache store must remember. In production it is the Solid Cache store; in the test environment it is the in-memory store, cleared before every request spec and system spec (one process and one address serve the whole suite, so examples would otherwise share buckets), and a spec fails if the store is the null store, because `rate_limit` does nothing with it.
- The limits leave room for seven phones behind one address to join in a minute (about 14 lookups and 7 takes, plus mistyped codes).
- Code lookups do not take constant time. The defense is the rate limit and the size of the code space, not timing. A stranger can still make requests that cost the server something, up to these limits; the app adds no firewall.

## Forgery protection and cookies

- Forms keep Rails' forgery protection. A create, join, take, close or reissue request sent without the form's token is refused and changes nothing. Every route that changes a game is a POST, PUT, PATCH or DELETE. The two link routes (the seat link and the claim link) set a cookie or show a page on GET, because a QR code can only open a URL; that exception is accepted because opening one needs a token that only its holder has.
- The seat and step-in cookies are `HttpOnly`, `SameSite=Lax` and `Secure` when `force_ssl` is on or the app runs in production; the session cookie that carries the one-time flash is `HttpOnly` and `SameSite=Lax`. A cookie's value is a signed payload and never the token in the clear (`access.md`, "Seat tokens and cookies").
- Production turns on `assume_ssl` and `force_ssl` (with `/up` excluded from the redirect). With `force_ssl` on, Rails' SSL middleware marks every cookie of the response `Secure`, the session cookie included, and sends HSTS. Plain http in production is unsupported.
- The seat link and the claim link send `Referrer-Policy: no-referrer`, because their query string holds a token. Pages that show a token once (the reissued seat's QR page) send `Cache-Control: no-store` and the Turbo no-cache tag, so Back does not bring a token out of a snapshot. A token in a query string can still reach a proxy's or tunnel's logs and the browser's history, which the app's log filter cannot clean; that is accepted and written in `web/README.md`.
- No page reveals a token after the one page that shows it, and no log holds a token or the passphrase (`passphrase` and `token` are in the log filter).

## No-store pages

Not yet written: lands with the #182 phase lifecycle pull request.

## What the sweeps prove

- **The home page shows each browser its own games and nothing else.** A request spec builds several games and several cookie sets (a seat, a host and a seat of different games, no cookie, and every kind of bad cookie: another game's raw value, a value re-signed under another name, a host cookie holding a seat token, a reissued seat's old token, an unsigned value, a tampered value, a cookie for a game that does not exist) and asserts that each browser's page names exactly its own games, with their names, and nothing of the others, from the cards' links and from the raw body.
- **A game's name reaches only the pages allowed to show it.** The invariance sweep names its game, requests every readable GET route of the secrecy table as each of its six viewers, in a game as created and in a game after one reveal (where the real results pages are served), and asserts an exact set: the name is in a response if and only if it is the home page to a viewer whose cookies or account prove the game, or the host page to the host. Every other response holds no name, and every allowed pair is shown to hold it, so the check can neither pass because the name appears nowhere nor miss a new page. The sweep's name is a made-up word that appears nowhere else in the app.
- **The invariance sweep checks the home page of each of its six viewers** (another seat, the host with a seat, the host with no seat, a stranger, the host wearing another power's cookie, the host stepped into another seat): each lists exactly the games its own cookies and account prove, with the right link, and the stranger lists none.
- **The home page shows no order.** `GET /` is classified as showing no order, and its response is the same before and after any seat saves or submits orders, apart from the form token.

# Access

Who may do what in a game: accounts, the host, guest seats and the cookies that hold them, seat claims, and reissuing a seat. What a stranger is shown, and how guessing is slowed, are in `secrecy.md`.

## Accounts and signing in

Not yet written: lands with the #182 access pull request.

## Hosts

Not yet written: lands with the #182 access pull request.

## Seat tokens and cookies

A guest holds a seat by a secret token kept in a cookie. The server keeps only a digest of the token, so it cannot show a token again: a token is shown once, when it is made.

- **Tokens** are random: 24 bytes (192 bits) from `SecureRandom`, written as URL-safe base64 (32 characters). A fast digest is enough because the token is random and long, so there is nothing to guess and no weak secret to stretch; a slow password hash would only slow every request.
- **Only the SHA-256 digest is stored,** as a hex string. No column of any table, log line, or flash value that outlives the next request holds a token.
- **Comparison** is `ActiveSupport::SecurityUtils.secure_compare` on digests of equal length, never `==`. A presented seat token is compared against each of the game's seats in turn (seven at most) and a seat is never looked up by digest; the unique index on a digest is a safeguard, not a lookup.
- **The cookie** is named `seat_<public id>`, signed, permanent, `HttpOnly` and `SameSite=Lax`, and `Secure` when `force_ssl` is on or the app runs in production (which it does in production). Its value is the token, signed. A phone holds at most one per game.
- **A cookie whose token does not match** is a stranger's: the stranger response deletes it (`secrecy.md`, "The stranger response").
- **A seat** has a game and a power (one of the seven the rules engine reports, checked in the model as well as by the database's unique index on game and power). It has a token digest (unique) and `held_since`, the time it first had a token; a power nobody holds has a seat with neither, a check keeps the two together, and the unique index on the digest allows several such seats because SQLite allows several nulls. It may also name the account that claimed it, one seat for each account in a game (`Seat claims`, below). Nothing shows a player another seat's token, digest or phone.
- The token is never put in a cookie in the clear, in a response header, or in a path. It is in a query string, so the log filter hides it.

## Seat links and reissue

A seat link is `/games/<id>/seat-link?token=<token>`. It is how a seat reaches a phone: the QR code the host shows after a reissue holds it.

- **Opening a seat link** with the right token stores the seat cookie, redirects to the player's page, and sends `Referrer-Policy: no-referrer`. A wrong token, no token or an unknown game is the stranger response and sets no cookie. A host browser that opens another seat's link is sent to that seat's step-in confirmation and stores nothing (`orders.md`, "Stepping into a seat").
- **Reissuing a seat** gives a power to a new phone with a new QR code, so a player whose phone is lost or broken can carry on and the old phone cannot. Only the host can. The host's own seat can be reissued like any other.
  - The confirmation page says the old phone loses the seat at once and that the seat's saved orders for the open phase are deleted with it. The orders go because otherwise the host could read a seat's orders by reissuing it.
  - Posting it replaces the seat's token digest in one step, so the old token stops working at once. In the same transaction it ends any account claim on the seat, deletes the seat's saved orders and submission for the open phase, and writes one append-only reissue record (the phase, the seat and the time) that the game's history shows. A seat nobody held becomes held.
  - The response redirects to a page that shows a QR code for the seat, with the power's badge as its caption and the link as text, once, with `Cache-Control: no-store` and the Turbo no-cache tag. The token reaches that page in the one-request flash, held in the encrypted session cookie, so a reload does not make a second token; a reload shows no code and sends the host back to the host page with a sentence saying a new code can be issued.
  - The old cookie gets the stranger page and is deleted on its next request; the old token in a seat link is the stranger response.
  - A power with no seat, a power that is not one of the seven, and a request from anyone but the host are the stranger response and change nothing. A game that is over has no phase to reissue in: the request goes to the host page.
  - The confirmation also says: "If you open the new link on your own phone, that counts as stepping into this seat: you will be asked to confirm, and it is recorded." (`orders.md`, "Stepping into a seat", "The reissue gap").
  - No page shown to a seat mentions the reissue.
- **The Seats list** on the host page shows all seven powers. A seat that is held links to its reissue page. A seat nobody holds (made by a step-in into a power nobody holds) links there too, saying "Nobody holds this seat". A power with no seat says "Open" while joining is open, and "Nobody holds this seat" after. In a game that is over the rows have no links: a held seat says "Seated".

## Seat claims

Not yet written: lands with the #182 access pull request.

## Releasing a claimed seat

Not yet written: lands with the #182 access pull request.

## Playtest games and claiming

Not yet written: lands with the #182 access pull request.

## Pages and URLs

| Path | Method | What it is |
|---|---|---|
| `/games/<id>/seat-link?token=` | GET | Open a seat link. Sets the seat cookie |
| `/games/<id>/host/seats/<power>/reissue` | GET, POST | Confirm reissuing, and reissue |
| `/games/<id>/host/seats/<power>/qr` | GET | The reissued seat's QR code, shown once |

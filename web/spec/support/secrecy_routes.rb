# Which routes can show what about orders. Every route the app answers is classified here; the secrecy spec
# fails on a route that is not, so a later Issue that adds a page (#25 and its results) must say what
# the new page can show. `shows: :own` means a seat's own orders to that seat and no one else; `:stepped_in` means one seat's orders to the host, only inside a recorded
# step-in into that seat; `:count` means one number only, the total of the open phase's saved orders, to the host on the reopening's and the draw's
# confirmation pages and never a word of any order; `:none` means no order data at all.
# `sweep` gives the path the invariance sweep requests for a readable GET; `fresh` means each request is made in a session of its
# own, because the route sets a cookie. A route with `shows: :count` is not swept for equality (its page differs with the number of orders by design):
# it carries `sweep: :count_page`, a symbol, and has an example of its own in the secrecy spec.
module SecrecyRoutes
  # open: the open phase's number; revealed: the revealed phase's, when a sweep also asks for it. pending_invitation,
  # finished_invitation and account are record ids for the admin area's pages; a sweep with no admin viewer leaves them at 1.
  Context = Struct.new(:id, :code, :host_account, :france_token, :open, :revealed, :pending_invitation, :finished_invitation, :account, keyword_init: true) do
    def initialize(open: 1, revealed: nil, pending_invitation: 1, finished_invitation: 1, account: 1, **rest)
      super(open: open, revealed: revealed, pending_invitation: pending_invitation, finished_invitation: finished_invitation, account: account, **rest)
    end
  end

  APP = {
    "GET /up" => { shows: :none, revealed: :none, sweep: ->(_c) { "/up" }, why: "health check" },
    "GET /" => { shows: :none, revealed: :none, sweep: ->(_c) { "/" }, why: "home page; lists the games the request's own verified seat cookies belong to, and a legacy host cookie's claimable game as a claim card, each as the game's name (or its start date), its open phase's title and the viewer's power, never an order, a count or a submitted state (the name is shown only on a card of a game the browser proves); the signed-in account's own hosted games and the games it holds a claimed seat in are listed too, whether or not the browser holds any cookie of them: only the account's own, each as the game, its phase and the viewer's own power, never an order, another seat or another account. A retired game is on none of these lists, and an account whose only games are retired is told it has none in play" },
    "GET /styleguide" => { shows: :none, revealed: :none, sweep: ->(_c) { "/styleguide" }, why: "static samples" },
    "GET /about" => { shows: :none, revealed: :none, sweep: ->(_c) { "/about" }, why: "instance information: the build, the operator's own text, the license map and the notices; no game data and no game cookie" },
    "GET /manifest.json" => { shows: :none, revealed: :none, sweep: ->(_c) { "/manifest.json" }, why: "the web app manifest: static, the same for every viewer, no cookie" },
    "GET /native/path-configuration/v1.json" => { shows: :none, revealed: :none, sweep: ->(_c) { "/native/path-configuration/v1.json" }, why: "the native shell's navigation rules: one static document, the same for every viewer, no cookie read or set, no game data" },
    "GET /.well-known/apple-app-site-association" => { shows: :none, revealed: :none, sweep: ->(_c) { "/.well-known/apple-app-site-association" }, why: "the association file for the native app an instance names: one document, the same for every viewer, no cookie read or set, no game data; a 404 when no app is named" },
    "GET /sign-in" => { shows: :none, revealed: :none, sweep: ->(_c) { "/sign-in" }, why: "the sign-in page: a form and a passkey button; no game data" },
    "GET /account" => { shows: :none, revealed: :none, sweep: ->(_c) { "/account" }, why: "the signed-in account's own page; a signed-out browser is redirected, and no game cookie is read; its Your seats section lists the account's own claimed seats by the game's name or start date and the power, never an order; its Retired games section lists the games the account hosts and has retired, each by name or start date and the day it was retired, to that account only" },
    "GET /account/seats/:public_id/release" => { shows: :none, revealed: :none, sweep: ->(c) { "/account/seats/#{c.id}/release" }, why: "the release confirmation of a seat the signed-in account holds, by its game's public id: the game's name or start date and the power, never an order; any other game is a 404 and a signed-out browser is redirected" },
    "DELETE /account/seats/:public_id" => { shows: :none, revealed: :none, why: "clears the signed-in account's own claim on a seat of that game and nothing else; redirects to the account page" },
    "GET /account/delete" => { shows: :none, revealed: :none, sweep: ->(_c) { "/account/delete" }, why: "the confirmation of deleting the signed-in account, to that account only: the seats it claimed by game name and power, each running game it hosts by name, phase title and the powers claimed by other accounts, and a count of the games it hosted that are over; it writes nothing and never shows an order or another account" },
    "POST /account/delete" => { shows: :none, revealed: :none, why: "deletes the signed-in account, only with the emailed code; shows no order" },
    "GET /account/delete/code" => { shows: :none, revealed: :none, sweep: ->(_c) { "/account/delete/code" }, why: "the form the code is typed on, carrying the choices; without a live code a redirect" },
    "POST /account/delete/code" => { shows: :none, revealed: :none, why: "sends the signed-in account a code to delete itself; shows no order" },
    "PATCH /account" => { shows: :none, revealed: :none, why: "sets or clears the signed-in account's own display name; the account is always the session's" },
    "GET /account/passkeys/new" => { shows: :none, revealed: :none, sweep: ->(_c) { "/account/passkeys/new" }, why: "the add-a-passkey page of a signed-in account; a signed-out browser is redirected" },
    "DELETE /session" => { shows: :none, revealed: :none, why: "signs the browser out of its account; touches no game cookie" },
    "DELETE /session/others" => { shows: :none, revealed: :none, why: "ends the account's other sessions" },
    "POST /sign-in/email" => { shows: :none, revealed: :none, why: "asks for a sign-in link; never looks an account up, so the answer is the same for every address" },
    "GET /sign-in/check" => { shows: :none, revealed: :none, sweep: ->(_c) { "/sign-in/check" }, why: "the check-your-email page, which needs the browser's own encrypted pending cookie; otherwise a redirect" },
    "POST /sign-in/code" => { shows: :none, revealed: :none, why: "spends a typed sign-in code, only from the browser whose encrypted cookie names the rows; a wrong code and a stranger's get the same answer" },
    "POST /sign-in/again" => { shows: :none, revealed: :none, why: "sends a new link for the address of this browser's own pending row, never one typed into a field" },
    "POST /sign-in/passkey/options" => { shows: :none, revealed: :none, why: "JSON: the passkey sign-in options and a challenge kept on the server; no account is named" },
    "POST /sign-in/passkey" => { shows: :none, revealed: :none, why: "JSON: verifies a passkey assertion and starts a session; one generic refusal" },
    "POST /account/passkeys/options" => { shows: :none, revealed: :none, why: "JSON: registration options for the signed-in account" },
    "POST /account/passkeys" => { shows: :none, revealed: :none, why: "JSON: verifies a passkey attestation and stores the passkey for the signed-in account" },
    "GET /account/passkeys/:id/remove" => { shows: :none, revealed: :none, sweep: ->(_c) { "/account/passkeys/1/remove" }, why: "a confirmation page for the signed-in account's own passkey; anything else is a 404 or a redirect to sign in" },
    "DELETE /account/passkeys/:id" => { shows: :none, revealed: :none, why: "removes the signed-in account's own passkey and ends its other sessions" },
    "GET /account/passkeys/:id/rename" => { shows: :none, revealed: :none, sweep: ->(_c) { "/account/passkeys/1/rename" }, why: "the rename form for the signed-in account's own passkey; anything else is a 404 or a redirect to sign in" },
    "PATCH /account/passkeys/:id" => { shows: :none, revealed: :none, why: "sets the label of the signed-in account's own passkey, or restores the default; ends no session" },
    "GET /sign-in/link" => { shows: :none, revealed: :none, sweep: ->(_c) { "/sign-in/link?token=sweep" }, why: "a page that names the address of a sign-in link and changes nothing; an unknown token is the same page for everyone" },
    "POST /sign-in/link" => { shows: :none, revealed: :none, why: "spends a sign-in link: makes the account if there is none and starts the session" },
    "GET /admin" => { shows: :none, revealed: :none, sweep: ->(_c) { "/admin" }, why: "links to the admin lists; anyone but an admin gets the stranger response" },
    "GET /admin/invitations" => { shows: :none, revealed: :none, sweep: ->(_c) { "/admin/invitations" }, why: "an admin's list of invitations: the address or the word Link, the state and its date, who sent and who accepted; no game data" },
    "GET /admin/invitations/new" => { shows: :none, revealed: :none, sweep: ->(_c) { "/admin/invitations/new" }, why: "a form" },
    "POST /admin/invitations/email" => { shows: :none, revealed: :none, why: "an admin emails an invitation; no game data" },
    "GET /admin/invitations/link" => { shows: :none, revealed: :none, sweep: ->(_c) { "/admin/invitations/link" }, why: "the link an admin just made, once; otherwise a redirect to the list" },
    "POST /admin/invitations/link" => { shows: :none, revealed: :none, why: "an admin makes an invitation link; no game data" },
    "GET /admin/invitations/:id/withdraw" => { shows: :none, revealed: :none, sweep: ->(c) { "/admin/invitations/#{c.pending_invitation}/withdraw" }, why: "a confirmation naming the invitation's address" },
    "POST /admin/invitations/:id/withdraw" => { shows: :none, revealed: :none, why: "withdraws a pending invitation" },
    "GET /admin/invitations/:id/delete" => { shows: :none, revealed: :none, sweep: ->(c) { "/admin/invitations/#{c.finished_invitation}/delete" }, why: "a confirmation naming the invitation's address" },
    "DELETE /admin/invitations/:id" => { shows: :none, revealed: :none, why: "deletes a finished invitation record" },
    "GET /admin/hosts" => { shows: :none, revealed: :none, sweep: ->(_c) { "/admin/hosts" }, why: "the accounts with host right by address, how each got it, and each of their games as name or start date, phase title and state; no seat or order" },
    "GET /admin/hosts/:id/remove" => { shows: :none, revealed: :none, sweep: ->(c) { "/admin/hosts/#{c.account}/remove" }, why: "a confirmation naming the account's address" },
    "DELETE /admin/hosts/:id" => { shows: :none, revealed: :none, why: "clears an invited account's mark when it has never hosted" },
    "GET /admin/games" => { shows: :none, revealed: :none, sweep: ->(_c) { "/admin/games" }, why: "every game as its name or start date, its host's address, its date, phase title and state: each a thing the game's host sees; no seat, code or order" },
    "GET /invitation" => { shows: :none, revealed: :none, sweep: ->(_c) { "/invitation?token=sweep" }, why: "the page an invitation link opens: it names the signed-in account's own address, or asks a signed-out browser to sign in, and writes nothing; an unknown token is the same page for everyone; no game data" },
    "POST /invitation" => { shows: :none, revealed: :none, why: "accepts an invitation for the signed-in account, once; shows no game data" },
    "GET /games/new" => { shows: :none, revealed: :none, sweep: ->(_c) { "/games/new" }, why: "a form" },
    "POST /games" => { shows: :none, revealed: :none, why: "creates a game with an optional name, redirects to the host page" },
    "GET /join" => { shows: :none, revealed: :none, sweep: ->(_c) { "/join" }, why: "a form" },
    "POST /join" => { shows: :none, revealed: :none, why: "looks a code up" },
    "GET /join/:code" => { shows: :none, revealed: :none, sweep: ->(c) { "/join/#{c.code}" }, why: "open powers only" },
    "POST /join/:code/seat" => { shows: :none, revealed: :none, why: "takes a power" },
    "GET /games/:public_id" => { shows: :own, revealed: :all, sweep: ->(c) { "/games/#{c.id}" }, why: "the board check: the seat's own power's units and supply centers read from the position, and its own flag's state; the seat's own count, never an order of the open phase (a move, a retreat, a build or a disband is an order); the status list of the seven powers, each Submitted, Not submitted, Not joined or Absent (nobody holds the power, from the seat; the word from whether this is the first phase) or, from the position alone, Nothing to do; the turn block, read from the seat's own duties, count and submission and from those same seven rows, which it also carries as one string, and which alone make its words about the others (to the host, that no row reads Not submitted); \"Game over\" and the winner when the game has no open phase, in place of any order link; in an over game a link to the board map, which holds only the public id already in the page's address; every power's orders of the latest revealed phase, with the absent and host-entered notes of its results; the notice that the host changed the board, a time only; the claim callout: one of five states chosen from the seat's own claim, naming only the signed-in viewer's own email, never another account's name, email or id. A seat opened by its claiming account answers exactly as the cookie does" },
    "GET /games/:public_id/host" => { shows: :none, revealed: :all, sweep: ->(c) { "/games/#{c.id}/host" }, why: "one banner for each open flag (board flags): the power, the time and the player's note, never an order; the game's name or start date (the page needs the signed-in host account), phase header, a link to the history page (the reveals, step-ins, reissues and board edits moved there), the reading view of the latest revealed phase with its dislodged units, the status list of the seven powers, each Submitted, Not submitted, Not joined, Absent or Nothing to do (live status), the Seats list, which says whether each power is held, and the list of seats to step into, which names the powers nobody holds; when no row reads Not submitted, a block above the results that says only that and leads to the reveal confirmation; none shows an order" },
    "GET /games/:public_id/history" => { shows: :none, revealed: :all, sweep: ->(c) { "/games/#{c.id}/history" }, why: "the game's history, to the host and every seat: each revealed phase as a title, \"revealed\" and a time with a link to its results page, and the events made in a phase once it is revealed (a step-in, a reissue, a board change, a board flag, a reopening, a draw) as a power or the words and a time, a board flag as a power, a time and how it ended and never a note; the host alone also reads the open phase's events and what a removed phase held, which includes its drift flags as a power and a time. It holds no order, count or token, and the orders themselves stay behind the results pages. Once the game is retired a seat also reads, of a phase that was reopened and never revealed again, its reopenings and draws and what was done in it before the reveal a reopening replaced, a flag only as it stood then" },
    "GET /games/:public_id/board" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/board" }, why: "the board map's page: the phase header or \"Final board\", the image's address, the seven power badges and the board in words, every power's units and supply centers and the centers nobody owns, read from the position alone (public after each reveal, a host's edit of the open phase included); never an order, a count or a submitted state; a seat of the game only, everyone else gets the stranger response" },
    "GET /games/:public_id/board/:fingerprint.svg" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/board/#{BoardMap.new(Game.find_by(public_id: c.id).map_board.position).fingerprint}.svg" }, why: "the board map's drawing: units, dislodged units, supply centers and their owners from the position alone, the same bytes for every seat; it holds no game id, name, seat or order; a seat only, and any fingerprint but the current one is a redirect to the current one" },
    "GET /games/:public_id/host-link" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host-link" }, why: "the claim page of a playtest game: a page for a claimable game, with the right proof (a token in the query or a valid legacy host cookie), naming the signed-in account's own address or telling a signed-out browser to sign in; the game's own host account is redirected and everyone else gets the stranger response; it never grants a right, never reads a seat cookie and never shows an order" },
    "POST /games/:public_id/host-link" => { shows: :none, revealed: :none, why: "claims a playtest game for the signed-in account, once, with the same proof as the page; redirects to the host page, to sign-in when signed out, or answers the stranger response; shows no order" },
    "GET /games/:public_id/seat-link" => { shows: :none, revealed: :none, fresh: true, sweep: ->(c) { "/games/#{c.id}/seat-link?token=#{c.france_token}" }, why: "sets a cookie and redirects; a host browser is redirected to the step-in confirmation instead and stores nothing" },
    "GET /games/:public_id/host/close" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/close" }, why: "a confirmation page" },
    "POST /games/:public_id/host/close" => { shows: :none, revealed: :none, why: "closes joining" },
    "GET /games/:public_id/host/retire" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/retire" }, why: "the host's confirmation page for retiring the game: what retiring does, the open phase's title and whether joining is open, and no order, count, power or submitted state; every other viewer gets the stranger response" },
    "POST /games/:public_id/host/retire" => { shows: :none, revealed: :none, why: "retires the game: stores the time, closes joining, sends one contentless refresh and redirects to the host page with no banner; nothing is read, removed or shown" },
    "GET /games/:public_id/host/seats/:power/reissue" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/seats/england/reissue" }, why: "a confirmation page; it says whether the seat is held or nobody holds it, and that the reissue deletes the seat's saved orders; no order; and, for a claimed seat, one sentence that an account has claimed it, never whose" },
    "POST /games/:public_id/host/seats/:power/reissue" => { shows: :none, revealed: :none, why: "replaces the token (an unheld seat gets its first, and is held from then on), deletes the seat's saved orders for the open phase, and writes a reissues row; redirects, shows no order" },
    "GET /games/:public_id/host/seats/:power/qr" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/seats/england/qr" }, why: "a one-time code; without the flash it redirects" },
    "GET /games/:public_id/host/seats/:power/phases/:number/step-in" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/seats/england/phases/#{c.open}/step-in" }, why: "a confirmation page; for a power nobody holds it says so, in the words of the unheld confirmation, and carries a hidden marker for the words read; it shows no order and writes nothing" },
    "POST /games/:public_id/host/seats/:power/phases/:number/step-in" => { shows: :none, revealed: :none, why: "records the step-in (into a power nobody holds it first makes the unheld seat), sets a cookie that names the row, redirects; shows no order" },
    "DELETE /games/:public_id/host/seats/:power/step-in" => { shows: :none, revealed: :none, why: "deletes the cookie and redirects" },
    "POST /games/:public_id/seat/claim" => { shows: :none, revealed: :none, why: "ties the seat the request's own cookie holds to the signed-in account, by one conditional write of the account id; redirects to the seat page and shows no order" },
    "POST /games/:public_id/phases/:number/board-flag" => { shows: :none, revealed: :none, why: "raises the seat's own flag that the board does not match the table, with an optional one-line note; the reply is a redirect to its own page and shows no order" },
    "POST /games/:public_id/host/phases/:number/board-flags/:id/dismiss" => { shows: :none, revealed: :none, why: "ends one open flag, by its id, for the host; shows no order; the optional return_to=reveal of the reveal screen's Dismiss sends the host back to the reveal page, and is honored as that one value only" },
    "GET /games/:public_id/phases/:number/orders" => { shows: :own, revealed: :none, numbered: true, sweep: ->(c) { "/games/#{c.id}/phases/#{c.open}/orders" }, why: "the seat's own orders, whether moves, retreats, builds or disbands, and the count of builds or disbands due (a number from the position, not an order); an over game is sent to the results; the notice that the host changed the board, a time only" },
    "GET /games/:public_id/phases/:number/orders/:province" => {
      shows: :own, revealed: :none, numbered: true,
      sweep: ->(c) { { "lon" => "/games/#{c.id}/phases/#{c.open}/orders/lon?draft%5Bkind%5D=support&draft%5Btarget%5D=edi",
                       "par" => "/games/#{c.id}/phases/#{c.open}/orders/par?draft%5Bkind%5D=support&draft%5Btarget%5D=bre",
                       "lon first" => "/games/#{c.id}/phases/#{c.open}/orders/lon",
                       "par first" => "/games/#{c.id}/phases/#{c.open}/orders/par" } },
      why: "the seat's own picker steps for a move, a retreat, a disband or a build; a province that is not the viewer's unit, dislodged unit or free home center is the stranger page"
    },
    "PUT /games/:public_id/phases/:number/orders" => { shows: :own, revealed: :none, why: "saves the seat's own orders (a retreat, a build or a disband is an order like a move); the reply and the redirect show only its own, and a seat with nothing to order is refused in words" },
    "GET /games/:public_id/host/seats/:power/phases/:number/orders" => {
      shows: :stepped_in, revealed: :none, numbered: true,
      sweep: ->(c) { { "england" => "/games/#{c.id}/host/seats/england/phases/#{c.open}/orders", "france" => "/games/#{c.id}/host/seats/france/phases/#{c.open}/orders" } },
      why: "one seat's own orders (moves, retreats, builds, disbands), to the host, only inside a recorded step-in into that seat"
    },
    "PUT /games/:public_id/host/seats/:power/phases/:number/orders" => { shows: :stepped_in, revealed: :none, why: "saves one seat's orders (moves, retreats, builds, disbands) for the host inside a step-in; the reply shows only that seat" },
    "GET /games/:public_id/host/seats/:power/phases/:number/orders/:province" => {
      shows: :stepped_in, revealed: :none, numbered: true,
      sweep: ->(c) { { "england lon" => "/games/#{c.id}/host/seats/england/phases/#{c.open}/orders/lon?draft%5Bkind%5D=support&draft%5Btarget%5D=edi",
                       "france par" => "/games/#{c.id}/host/seats/france/phases/#{c.open}/orders/par?draft%5Bkind%5D=support&draft%5Btarget%5D=bre",
                       "england lon first" => "/games/#{c.id}/host/seats/england/phases/#{c.open}/orders/lon",
                       "france par first" => "/games/#{c.id}/host/seats/france/phases/#{c.open}/orders/par" } },
      why: "one seat's picker steps (move, retreat, disband, build) for the host inside a step-in into that seat"
    },
    "GET /games/:public_id/phases/:number/results" => { shows: :none, revealed: :all, numbered: true, sweep: ->(c) { "/games/#{c.id}/phases/#{c.open}/results" }, why: "every power's orders of a revealed phase, to a seat, with a note on each power that was absent in the result (who, and what the rules' defaults did) or \"Entered by the host.\" on a power nobody held that the host ordered; while a phase is open, its title and a way back to the seat page; the open phase is the stranger page" },
    "GET /games/:public_id/host/phases/:number/results" => { shows: :none, revealed: :all, numbered: true, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/results" }, why: "the reading view of a revealed phase, to the host, with the same absent notes and \"Entered by the host.\" groups; the open phase is the stranger page" },
    "GET /games/:public_id/phases/:number/replaced/:reopening" => { shows: :none, revealed: :all, numbered: true, sweep: ->(c) { "/games/#{c.id}/phases/#{c.open}/replaced/1" }, why: "the results a reopening replaced, to the host (the reading view) and to a seat: every power's orders of a phase that was revealed once and is revealed again, as they were revealed; a phase that is open (unless the game was retired, which gives that record back), a number that is not plain and anyone else get the stranger page" },
    "GET /games/:public_id/host/phases/:number/reveal" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/reveal" }, why: "names the powers that have something to order and have not submitted, each \"Not submitted\" or, when nobody holds it, \"Not joined: nobody holds it\" in the first phase and \"Absent: nobody holds it\" after it (with \"(the host stepped in)\" after a step-in), then a sentence on civil disorder, or says no power has anything to order (read from the position); an over game is sent to the host page; when a board flag is open it also names each open flag, its power, its time and the player's note, never an order" },
    "POST /games/:public_id/host/phases/:number/reveal" => { shows: :none, revealed: :none, why: "reveals a movement, retreat or adjustment phase and opens what the rules engine names next, or none when a power has won; redirects to the host page; an over game is refused" },
    # The host's position editor. None is `numbered`: for a revealed number each answers a redirect with a flash that a sweep can't compare.
    "GET /games/:public_id/host/phases/:number/position" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/position" }, why: "the board: the units and supply-center owners of the open phase, never an order" },
    "GET /games/:public_id/host/phases/:number/position/units/new" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/position/units/new" }, why: "a form" },
    "POST /games/:public_id/host/phases/:number/position/units" => { shows: :none, revealed: :none, why: "adds a unit; clears every seat's saved orders without showing any, and tells the status list in a retreat or adjustment phase" },
    "GET /games/:public_id/host/phases/:number/position/units/:province" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/position/units/ber" }, why: "a unit's page (the sweep's host plays Germany, which holds Berlin); never an order" },
    "PATCH /games/:public_id/host/phases/:number/position/units/:province" => { shows: :none, revealed: :none, why: "moves a unit; clears every seat's saved orders without showing any" },
    "DELETE /games/:public_id/host/phases/:number/position/units/:province" => { shows: :none, revealed: :none, why: "removes a unit; clears every seat's saved orders without showing any" },
    "GET /games/:public_id/host/phases/:number/position/owners" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/position/owners" }, why: "a form" },
    "PUT /games/:public_id/host/phases/:number/position/owners" => { shows: :none, revealed: :none, why: "sets a supply center's owner; keeps every saved order in a movement phase and clears every seat's in an adjustment phase, without showing any" },
    "GET /games/:public_id/host/phases/:number/position/date" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/position/date" }, why: "a form" },
    "PUT /games/:public_id/host/phases/:number/position/date" => { shows: :none, revealed: :none, why: "sets the season and year; keeps every saved order" },
    "GET /games/:public_id/host/phases/:number/reopen" => { shows: :count, revealed: :none, sweep: :count_page, why: "the host's confirmation page for taking back the latest reveal: the total number of saved orders in the open phase, and how many step-ins, reissues and board changes it holds, and no order, province, seat or submitted state; the one sanctioned count, to the host only, drawn when the page is, stored nowhere; every other viewer gets the stranger response" },
    "POST /games/:public_id/host/phases/:number/reopen" => { shows: :none, revealed: :none, why: "takes back the latest reveal, removes the next phase with what it holds, writes the reopenings row and redirects to the host page with a banner that names phases and no count" },
    "GET /games/:public_id/host/phases/:number/draw" => { shows: :count, revealed: :none, sweep: :count_page, why: "the host's confirmation page for ending the game by a draw: the same total of saved orders in the open phase the reopening's confirmation gives, and how many step-ins, reissues and board changes it holds, and no order, province, seat or submitted state; the second sanctioned count, to the host only, drawn when the page is, stored nowhere; every other viewer gets the stranger response" },
    "POST /games/:public_id/host/phases/:number/draw" => { shows: :none, revealed: :none, why: "ends the game by a draw: removes the open phase with what it holds into the draws row, which holds no order, count or token, and redirects to the host page with a banner that names no phase and no count" },
    "MOUNT /cable" => { shows: :none, revealed: :none, why: "three streams, each behind a signed name that only pages behind a seat or the host account carry: the seven states, each Submitted, Not submitted, Not joined, Absent or Nothing to do, read from seats, held_since, submissions, the position and whether the phase is the first, and never from an order, also sent once when a join or a reissue gives a power a holder; a contentless refresh when a phase is revealed or reopened, or the game is ended by a draw or retired, which the board map's page names too; and, on a stream the host page alone names and only the host account's connection may join, the same contentless refresh when a board flag is raised, dismissed or ended by an edit; an over game sends the first stream nothing and its pages carry neither the first nor the third, and the pages that say how it ended (seat, host, history and the last results pages) name the second, with the reveal time of the phase that ended the game in whole seconds" }
  }.freeze

  # Routes Turbo and Rails draw themselves. They hold no game data.
  FRAMEWORK = [
    [ %r{\A(?:GET|POST|PUT|PATCH|DELETE) /rails/(?:info|mailers)(?:/|\z)}, "mailer previews and info pages: no game data" ],
    [ %r{\AGET /(?:recede|resume|refresh)_historical_location\z}, "Turbo's historical-location routes: empty pages" ]
  ].freeze

  def self.key_for(route) = "#{route.verb.presence || 'MOUNT'} #{route.path.spec.to_s.sub('(.:format)', '')}"

  def self.classified?(key) = APP.key?(key) || FRAMEWORK.any? { |pattern, _why| key.match?(pattern) }

  # The GET routes the sweep requests, as { key => entry }. An entry's `sweep` is a path, or a Hash of { label => path } when one
  # route needs several pages swept (the picker's own units, each with a deep draft).
  def self.readable = APP.select { |_key, entry| entry[:sweep].respond_to?(:call) }

  # Every page the sweep requests, as { label => { path:, entry: } }.
  def self.sweeps(context)
    passes = [ [ context, "" ] ]
    # The revealed number, for the numbered routes. The two confirmations are left out: for a revealed phase each answers with a redirect
    # and a flash banner that the next request would show, which a sweep cannot compare (the reveal and step-in specs test those redirects).
    passes << [ context.dup.tap { |c| c.open = c.revealed }, " (revealed)" ] if context.revealed
    passes.flat_map do |ctx, suffix|
      readable.select { |_key, entry| suffix.empty? || entry[:numbered] }.flat_map do |key, entry|
        result = entry[:sweep].call(ctx)
        if result.is_a?(Hash) then result.map { |name, path| [ "#{key} [#{name}]#{suffix}", { path: path, entry: entry } ] }
        else [ [ "#{key}#{suffix}", { path: result, entry: entry } ] ]
        end
      end
    end.to_h
  end
end

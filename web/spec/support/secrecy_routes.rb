# Which routes can show what about orders (spec 022 FR-9). Every route the app answers is classified here; the secrecy spec
# fails on a route that is not, so a later Issue that adds a page (#25 and its results) must say what
# the new page can show. `shows: :own` means a seat's own orders to that seat and no one else; `:stepped_in` means one seat's orders to the host, only inside a recorded
# step-in into that seat (spec 026); `:count` means one number only, the total of the open phase's saved orders, to the host on the reopening's and the draw's
# confirmation pages and never a word of any order (spec 047 D4); `:none` means no order data at all.
# `sweep` gives the path the invariance sweep requests for a readable GET; `fresh` means each request is made in a session of its
# own, because the route sets a cookie. A route with `shows: :count` is not swept for equality (its page differs with the number of orders by design):
# it carries `sweep: :count_page`, a symbol, and has an example of its own in the secrecy spec.
module SecrecyRoutes
  # open: the open phase's number; revealed: the revealed phase's, when a sweep also asks for it (spec 025).
  Context = Struct.new(:id, :code, :host_account, :france_token, :open, :revealed, keyword_init: true) do
    def initialize(open: 1, revealed: nil, **rest) = super(open: open, revealed: revealed, **rest)
  end

  APP = {
    "GET /up" => { shows: :none, revealed: :none, sweep: ->(_c) { "/up" }, why: "health check" },
    "GET /" => { shows: :none, revealed: :none, sweep: ->(_c) { "/" }, why: "home page; lists the games the request's own verified seat cookies belong to, and a legacy host cookie's claimable game as a claim card (spec 043 D5, D6), each as the game's name (or its start date), its open phase's title and the viewer's power, never an order, a count or a submitted state (spec 028, spec 121: the name is shown only on a card of a game the browser proves); the signed-in account's own hosted games and the games it holds a claimed seat in (spec 044 D12, spec 181 D1) are listed too, whether or not the browser holds any cookie of them (spec 043 D6, spec 181 D1): only the account's own, each as the game, its phase and the viewer's own power, never an order, another seat or another account" },
    "GET /styleguide" => { shows: :none, revealed: :none, sweep: ->(_c) { "/styleguide" }, why: "static samples" },
    "GET /about" => { shows: :none, revealed: :none, sweep: ->(_c) { "/about" }, why: "instance information: the build, the operator's own text, the license map and the notices; no game data and no game cookie (spec 051)" },
    "GET /manifest.json" => { shows: :none, revealed: :none, sweep: ->(_c) { "/manifest.json" }, why: "the web app manifest: static, the same for every viewer, no cookie (spec 052)" },
    "GET /sign-in" => { shows: :none, revealed: :none, sweep: ->(_c) { "/sign-in" }, why: "the sign-in page: a form and, later, a passkey button; no game data (spec 042)" },
    "GET /account" => { shows: :none, revealed: :none, sweep: ->(_c) { "/account" }, why: "the signed-in account's own page; a signed-out browser is redirected, and no game cookie is read (spec 042); its Your seats section (spec 044) lists the account's own claimed seats by the game's name or start date and the power, never an order" },
    "GET /account/seats/:public_id/release" => { shows: :none, revealed: :none, sweep: ->(c) { "/account/seats/#{c.id}/release" }, why: "the release confirmation of a seat the signed-in account holds, by its game's public id: the game's name or start date and the power, never an order; any other game is a 404 and a signed-out browser is redirected (spec 044 D9)" },
    "DELETE /account/seats/:public_id" => { shows: :none, revealed: :none, why: "clears the signed-in account's own claim on a seat of that game and nothing else; redirects to the account page (spec 044 D9)" },
    "PATCH /account" => { shows: :none, revealed: :none, why: "sets or clears the signed-in account's own display name; the account is always the session's (spec 042 D1)" },
    "GET /account/passkeys/new" => { shows: :none, revealed: :none, sweep: ->(_c) { "/account/passkeys/new" }, why: "the add-a-passkey page of a signed-in account; a signed-out browser is redirected (spec 042)" },
    "DELETE /session" => { shows: :none, revealed: :none, why: "signs the browser out of its account; touches no game cookie (spec 042)" },
    "DELETE /session/others" => { shows: :none, revealed: :none, why: "ends the account's other sessions (spec 042)" },
    "POST /sign-in/email" => { shows: :none, revealed: :none, why: "asks for a sign-in link; never looks an account up, so the answer is the same for every address (spec 042 D10)" },
    "GET /sign-in/check" => { shows: :none, revealed: :none, sweep: ->(_c) { "/sign-in/check" }, why: "the check-your-email page, which needs the browser's own encrypted pending cookie; otherwise a redirect (spec 042 D5)" },
    "POST /sign-in/code" => { shows: :none, revealed: :none, why: "spends a typed sign-in code, only from the browser whose encrypted cookie names the rows; a wrong code and a stranger's get the same answer (spec 042 D4, D5)" },
    "POST /sign-in/again" => { shows: :none, revealed: :none, why: "sends a new link for the address of this browser's own pending row, never one typed into a field (spec 042 D5)" },
    "POST /sign-in/passkey/options" => { shows: :none, revealed: :none, why: "JSON: the passkey sign-in options and a challenge kept on the server; no account is named (spec 042 D3)" },
    "POST /sign-in/passkey" => { shows: :none, revealed: :none, why: "JSON: verifies a passkey assertion and starts a session; one generic refusal (spec 042 D3)" },
    "POST /account/passkeys/options" => { shows: :none, revealed: :none, why: "JSON: registration options for the signed-in account (spec 042 D3)" },
    "POST /account/passkeys" => { shows: :none, revealed: :none, why: "JSON: verifies a passkey attestation and stores the passkey for the signed-in account (spec 042 D3)" },
    "GET /account/passkeys/:id/remove" => { shows: :none, revealed: :none, sweep: ->(_c) { "/account/passkeys/1/remove" }, why: "a confirmation page for the signed-in account's own passkey; anything else is a 404 or a redirect to sign in (spec 042 D9)" },
    "DELETE /account/passkeys/:id" => { shows: :none, revealed: :none, why: "removes the signed-in account's own passkey and ends its other sessions (spec 042 D9)" },
    "GET /sign-in/link" => { shows: :none, revealed: :none, sweep: ->(_c) { "/sign-in/link?token=sweep" }, why: "a page that names the address of a sign-in link and changes nothing; an unknown token is the same page for everyone (spec 042 D5)" },
    "POST /sign-in/link" => { shows: :none, revealed: :none, why: "spends a sign-in link: makes the account if there is none and starts the session (spec 042 D5)" },
    "GET /games/new" => { shows: :none, revealed: :none, sweep: ->(_c) { "/games/new" }, why: "a form" },
    "POST /games" => { shows: :none, revealed: :none, why: "creates a game with an optional name (spec 121), redirects to the host page" },
    "GET /join" => { shows: :none, revealed: :none, sweep: ->(_c) { "/join" }, why: "a form" },
    "POST /join" => { shows: :none, revealed: :none, why: "looks a code up" },
    "GET /join/:code" => { shows: :none, revealed: :none, sweep: ->(c) { "/join/#{c.code}" }, why: "open powers only" },
    "POST /join/:code/seat" => { shows: :none, revealed: :none, why: "takes a power" },
    "GET /games/:public_id" => { shows: :own, revealed: :all, sweep: ->(c) { "/games/#{c.id}" }, why: "the board check (spec 049): the seat's own power's units and supply centers read from the position, and its own flag's state; the seat's own count, never an order of the open phase (a move, a retreat, a build or a disband is an order); the status list of the seven powers, each Submitted, Not submitted, Absent (nobody holds the power, from the seat alone) or, from the position alone, Nothing to do (spec 024, spec 046, spec 048); \"Game over\" and the winner when the game has no open phase, in place of any order link (spec 046 D11); every power's orders of the latest revealed phase, with the absent and host-entered notes of its results (spec 025, spec 048 D6, D8); the notice that the host changed the board, a time only (spec 027 D3); the claim callout (spec 044): one of five states chosen from the seat's own claim, naming only the signed-in viewer's own email, never another account's name, email or id. A seat opened by its claiming account answers exactly as the cookie does" },
    "GET /games/:public_id/host" => { shows: :none, revealed: :all, sweep: ->(c) { "/games/#{c.id}/host" }, why: "one banner for each open flag (spec 049): the power, the time and the player's note, never an order; the game's name or start date (spec 121; the page needs the signed-in host account, spec 043 D1), phase header, a link to the history page (the reveals, step-ins, reissues and board edits moved there, spec 050), the reading view of the latest revealed phase with its dislodged units (spec 025), the status list of the seven powers, each Submitted, Not submitted, Absent or Nothing to do (spec 024, spec 048), the Seats list, which says whether each power is held, and the list of seats to step into, which names the powers nobody holds (spec 048 D7); none shows an order" },
    "GET /games/:public_id/history" => { shows: :none, revealed: :all, sweep: ->(c) { "/games/#{c.id}/history" }, why: "the game's history, to the host and every seat: each revealed phase as a title, \"revealed\" and a time with a link to its results page, and the events made in a phase once it is revealed (a step-in, a reissue, a board change, a board flag, a reopening, a draw) as a power or the words and a time, a board flag as a power, a time and how it ended and never a note (spec 049); the host alone also reads the open phase's events and what a removed phase held, which includes its drift flags as a power and a time. It holds no order, count or token, and the orders themselves stay behind the results pages (spec 050)" },
    "GET /games/:public_id/host-link" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host-link" }, why: "the claim page of a playtest game (spec 043 D4): a page for a claimable game, with the right proof (a token in the query or a valid legacy host cookie), naming the signed-in account's own address or telling a signed-out browser to sign in; the game's own host account is redirected and everyone else gets the stranger response; it never grants a right, never reads a seat cookie and never shows an order" },
    "POST /games/:public_id/host-link" => { shows: :none, revealed: :none, why: "claims a playtest game for the signed-in account, once, with the same proof as the page (spec 043 D3, D4); redirects to the host page, to sign-in when signed out, or answers the stranger response; shows no order" },
    "GET /games/:public_id/seat-link" => { shows: :none, revealed: :none, fresh: true, sweep: ->(c) { "/games/#{c.id}/seat-link?token=#{c.france_token}" }, why: "sets a cookie and redirects; a host browser is redirected to the step-in confirmation instead and stores nothing (spec 026 D5)" },
    "GET /games/:public_id/host/close" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/close" }, why: "a confirmation page" },
    "POST /games/:public_id/host/close" => { shows: :none, revealed: :none, why: "closes joining" },
    "GET /games/:public_id/host/seats/:power/reissue" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/seats/england/reissue" }, why: "a confirmation page; it says whether the seat is held or nobody holds it, and that the reissue deletes the seat's saved orders (D9, spec 048 D7); no order; and, for a claimed seat, one sentence that an account has claimed it, never whose (spec 044 D7)" },
    "POST /games/:public_id/host/seats/:power/reissue" => { shows: :none, revealed: :none, why: "replaces the token (an unheld seat gets its first, and is held from then on), deletes the seat's saved orders for the open phase, and writes a reissues row (spec 026 D10, spec 048 D7); redirects, shows no order" },
    "GET /games/:public_id/host/seats/:power/qr" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/seats/england/qr" }, why: "a one-time code; without the flash it redirects" },
    "GET /games/:public_id/host/seats/:power/phases/:number/step-in" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/seats/england/phases/#{c.open}/step-in" }, why: "a confirmation page; for a power nobody holds it says so, in the words of spec 048 D7, and carries a hidden marker for the words read; it shows no order and writes nothing (spec 026)" },
    "POST /games/:public_id/host/seats/:power/phases/:number/step-in" => { shows: :none, revealed: :none, why: "records the step-in (into a power nobody holds it first makes the unheld seat, spec 048 D7), sets a cookie that names the row, redirects; shows no order" },
    "DELETE /games/:public_id/host/seats/:power/step-in" => { shows: :none, revealed: :none, why: "deletes the cookie and redirects" },
    "POST /games/:public_id/seat/claim" => { shows: :none, revealed: :none, why: "ties the seat the request's own cookie holds to the signed-in account, by one conditional write of the account id; redirects to the seat page and shows no order (spec 044)" },
    "POST /games/:public_id/phases/:number/board-flag" => { shows: :none, revealed: :none, why: "raises the seat's own flag that the board does not match the table, with an optional one-line note; the reply is a redirect to its own page and shows no order (spec 049)" },
    "POST /games/:public_id/host/phases/:number/board-flags/:id/dismiss" => { shows: :none, revealed: :none, why: "ends one open flag, by its id, for the host; shows no order (spec 049); the optional return_to=reveal of the reveal screen's Dismiss sends the host back to the reveal page, and is honored as that one value only (spec 171)" },
    "GET /games/:public_id/phases/:number/orders" => { shows: :own, revealed: :none, numbered: true, sweep: ->(c) { "/games/#{c.id}/phases/#{c.open}/orders" }, why: "the seat's own orders, whether moves, retreats, builds or disbands, and the count of builds or disbands due (a number from the position, not an order); an over game is sent to the results (spec 046); the notice that the host changed the board, a time only (spec 027 D3)" },
    "GET /games/:public_id/phases/:number/orders/:province" => {
      shows: :own, revealed: :none, numbered: true,
      sweep: ->(c) { { "lon" => "/games/#{c.id}/phases/#{c.open}/orders/lon?draft%5Bkind%5D=support&draft%5Btarget%5D=edi",
                       "par" => "/games/#{c.id}/phases/#{c.open}/orders/par?draft%5Bkind%5D=support&draft%5Btarget%5D=bre" } },
      why: "the seat's own picker steps for a move, a retreat, a disband or a build; a province that is not the viewer's unit, dislodged unit or free home center is the stranger page"
    },
    "PUT /games/:public_id/phases/:number/orders" => { shows: :own, revealed: :none, why: "saves the seat's own orders (a retreat, a build or a disband is an order like a move); the reply and the redirect show only its own, and a seat with nothing to order is refused in words" },
    "GET /games/:public_id/host/seats/:power/phases/:number/orders" => {
      shows: :stepped_in, revealed: :none, numbered: true,
      sweep: ->(c) { { "england" => "/games/#{c.id}/host/seats/england/phases/#{c.open}/orders", "france" => "/games/#{c.id}/host/seats/france/phases/#{c.open}/orders" } },
      why: "one seat's own orders (moves, retreats, builds, disbands), to the host, only inside a recorded step-in into that seat (spec 026)"
    },
    "PUT /games/:public_id/host/seats/:power/phases/:number/orders" => { shows: :stepped_in, revealed: :none, why: "saves one seat's orders (moves, retreats, builds, disbands) for the host inside a step-in; the reply shows only that seat" },
    "GET /games/:public_id/host/seats/:power/phases/:number/orders/:province" => {
      shows: :stepped_in, revealed: :none, numbered: true,
      sweep: ->(c) { { "england lon" => "/games/#{c.id}/host/seats/england/phases/#{c.open}/orders/lon?draft%5Bkind%5D=support&draft%5Btarget%5D=edi",
                       "france par" => "/games/#{c.id}/host/seats/france/phases/#{c.open}/orders/par?draft%5Bkind%5D=support&draft%5Btarget%5D=bre" } },
      why: "one seat's picker steps (move, retreat, disband, build) for the host inside a step-in into that seat"
    },
    "GET /games/:public_id/phases/:number/results" => { shows: :none, revealed: :all, numbered: true, sweep: ->(c) { "/games/#{c.id}/phases/#{c.open}/results" }, why: "every power's orders of a revealed phase, to a seat, with a note on each power that was absent in the result (who, and what the rules' defaults did) or \"Entered by the host.\" on a power nobody held that the host ordered (spec 048 D6, D8); the open phase is the stranger page (spec 025)" },
    "GET /games/:public_id/host/phases/:number/results" => { shows: :none, revealed: :all, numbered: true, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/results" }, why: "the reading view of a revealed phase, to the host, with the same absent notes and \"Entered by the host.\" groups (spec 048 D6, D8); the open phase is the stranger page (spec 025)" },
    "GET /games/:public_id/phases/:number/replaced/:reopening" => { shows: :none, revealed: :all, numbered: true, sweep: ->(c) { "/games/#{c.id}/phases/#{c.open}/replaced/1" }, why: "the results a reopening replaced, to the host (the reading view) and to a seat: every power's orders of a phase that was revealed once and is revealed again, as they were revealed; a phase that is open, a number that is not plain and anyone else get the stranger page (spec 050 D9)" },
    "GET /games/:public_id/host/phases/:number/reveal" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/reveal" }, why: "names the powers that have something to order and have not submitted, each \"Not submitted\" or, when nobody holds it, \"Absent: nobody holds it\" (with \"(the host stepped in)\" after a step-in), then a sentence on civil disorder, or says no power has anything to order (read from the position, spec 046, spec 048 D5); an over game is sent to the host page; when a board flag is open it also names each open flag, its power, its time and the player's note (spec 171), never an order" },
    "POST /games/:public_id/host/phases/:number/reveal" => { shows: :none, revealed: :none, why: "reveals a movement, retreat or adjustment phase and opens what the rules engine names next, or none when a power has won; redirects to the host page; an over game is refused (spec 046)" },
    # The host's position editor (spec 027). None is `numbered`: for a revealed number each answers a redirect with a flash that a sweep can't compare.
    "GET /games/:public_id/host/phases/:number/position" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/position" }, why: "the board: the units and supply-center owners of the open phase, never an order (spec 027)" },
    "GET /games/:public_id/host/phases/:number/position/units/new" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/position/units/new" }, why: "a form (spec 027)" },
    "POST /games/:public_id/host/phases/:number/position/units" => { shows: :none, revealed: :none, why: "adds a unit; clears every seat's saved orders without showing any, and tells the status list in a retreat or adjustment phase (spec 027 D3, spec 046 D16)" },
    "GET /games/:public_id/host/phases/:number/position/units/:province" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/position/units/ber" }, why: "a unit's page (the sweep's host plays Germany, which holds Berlin); never an order (spec 027)" },
    "PATCH /games/:public_id/host/phases/:number/position/units/:province" => { shows: :none, revealed: :none, why: "moves a unit; clears every seat's saved orders without showing any (spec 027 D3)" },
    "DELETE /games/:public_id/host/phases/:number/position/units/:province" => { shows: :none, revealed: :none, why: "removes a unit; clears every seat's saved orders without showing any (spec 027 D3)" },
    "GET /games/:public_id/host/phases/:number/position/owners" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/position/owners" }, why: "a form (spec 027)" },
    "PUT /games/:public_id/host/phases/:number/position/owners" => { shows: :none, revealed: :none, why: "sets a supply center's owner; keeps every saved order in a movement phase and clears every seat's in an adjustment phase, without showing any (spec 027 D3, spec 046 D16)" },
    "GET /games/:public_id/host/phases/:number/position/date" => { shows: :none, revealed: :none, sweep: ->(c) { "/games/#{c.id}/host/phases/#{c.open}/position/date" }, why: "a form (spec 027)" },
    "PUT /games/:public_id/host/phases/:number/position/date" => { shows: :none, revealed: :none, why: "sets the season and year; keeps every saved order (spec 027 D3)" },
    "GET /games/:public_id/host/phases/:number/reopen" => { shows: :count, revealed: :none, sweep: :count_page, why: "the host's confirmation page for taking back the latest reveal: the total number of saved orders in the open phase, and how many step-ins, reissues and board changes it holds, and no order, province, seat or submitted state; the one sanctioned count (spec 047 D4), to the host only, drawn when the page is, stored nowhere; every other viewer gets the stranger response" },
    "POST /games/:public_id/host/phases/:number/reopen" => { shows: :none, revealed: :none, why: "takes back the latest reveal, removes the next phase with what it holds, writes the reopenings row and redirects to the host page with a banner that names phases and no count (spec 047)" },
    "GET /games/:public_id/host/phases/:number/draw" => { shows: :count, revealed: :none, sweep: :count_page, why: "the host's confirmation page for ending the game by a draw: the same total of saved orders in the open phase the reopening's confirmation gives, and how many step-ins, reissues and board changes it holds, and no order, province, seat or submitted state; the second sanctioned count (spec 050 D5, spec 047 D4), to the host only, drawn when the page is, stored nowhere; every other viewer gets the stranger response" },
    "POST /games/:public_id/host/phases/:number/draw" => { shows: :none, revealed: :none, why: "ends the game by a draw: removes the open phase with what it holds into the draws row, which holds no order, count or token, and redirects to the host page with a banner that names no phase and no count (spec 050 D5, D6)" },
    "MOUNT /cable" => { shows: :none, revealed: :none, why: "two streams, each behind a signed name that only pages behind a seat or the host account carry: the seven states, each Submitted, Not submitted, Absent or Nothing to do, read from seats, held_since, submissions and the position and never from an order (spec 024, spec 046, spec 048), also sent once when a join or a reissue gives a power a holder, and a contentless refresh when a phase is revealed or reopened or the game is ended by a draw (spec 025, spec 047, spec 050); an over game sends the first stream nothing and its pages carry neither" }
  }.freeze

  # Routes the framework engines add. They hold no game data and no model attaches to a game.
  FRAMEWORK = [
    [ %r{\A(?:GET|POST|PUT|PATCH|DELETE) /rails/(?:action_mailbox|active_storage|conductor|info|mailers)(?:/|\z)}, "Action Mailbox, Active Storage, mailer previews and info pages: no game data" ],
    [ %r{\AGET /(?:recede|resume|refresh)_historical_location\z}, "Turbo's historical-location routes: empty pages" ]
  ].freeze

  def self.key_for(route) = "#{route.verb.presence || 'MOUNT'} #{route.path.spec.to_s.sub('(.:format)', '')}"

  def self.classified?(key) = APP.key?(key) || FRAMEWORK.any? { |pattern, _why| key.match?(pattern) }

  # The GET routes the sweep requests, as { key => entry }. An entry's `sweep` is a path, or a Hash of { label => path } when one
  # route needs several pages swept (the picker's own units, each with a deep draft; spec 023 AC-5.2).
  def self.readable = APP.select { |_key, entry| entry[:sweep].respond_to?(:call) }

  # Every page the sweep requests, as { label => { path:, entry: } }.
  def self.sweeps(context)
    passes = [ [ context, "" ] ]
    # The revealed number, for the numbered routes (spec 025). The two confirmations are left out: for a revealed phase each answers with a redirect
    # and a flash banner that the next request would show, which a sweep cannot compare (spec 022 AC-4.11 and spec 026 AC-1.7 test those redirects).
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

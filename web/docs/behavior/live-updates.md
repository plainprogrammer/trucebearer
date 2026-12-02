# Live updates

What changes on a phone without a reload, and how a phone that missed an update catches up.

## The reveal refresh

When a phase is revealed, reopened or ended by a draw, every phone showing a live page switches by a page refresh that carries nothing.

- **One content-free message.** The broadcast is one Turbo refresh (`<turbo-stream action="refresh">`, no content, no children) sent to a stream of its own, `results:<public id>`. Each subscribed phone then reloads its own page through its normal, authorized request, so what it shows is decided by the same access checks as any page load, and the broadcast carries no order, no result, no phase number and no count. Rendered results are never streamed. The refresh is morphed, so a phone keeps its scroll position and focus. It is sent with no request id (Turbo would otherwise copy the client's own `X-Turbo-Request-Id` header into the message, a string a client chose), so the message is exactly one attribute, `action="refresh"`.
- **Why not stream the rendered results.** Every payload would have to be proved free of anything a stranger holding a stolen stream name must not read, for markup that changes with every gem release. A refresh makes the secrecy of the results the secrecy of an ordinary page, which this app already proves with the route table, the invariance sweep and the source scans.
- **Why a second stream.** The status stream's payload is exactly one update of the seven rows, byte for byte, and only one method broadcasts to it; a refresh on it would change that proof. A leaked results name receives only "a phase was revealed" (the time of a reveal, no content).
- **Which pages subscribe.** The seat page, the host page, the order screen and the picker step, the last two on the seat's own URLs only, never on a stepped-in URL (a step-in ends at the reveal, and its refresh would be a stranger page). The subscription and the refresh meta are in one partial. Every other page is correct on load and does not subscribe: the reveal confirmation (the browser that made the request is there, and its redirect target subscribes only after the message was sent, so the "was revealed" banner on the host page is not lost to a second load), the results pages (they are about a finished phase), and the join, close, reissue and step-in pages. The signed stream name appears in no other response and never to a stranger. It names one game's results stream, which carries nothing but the refresh, and never expires (Turbo's verifier has no expiry); a copy gives its holder the fact that a reveal happened and nothing else.
- **When it is sent.** From one place for each of the three writers that end an open phase's life, after the transaction has committed: the reveal (only when this call revealed), the reopening and the draw. A reveal that finds the phase already revealed, a reveal that fails, a stale request, and every save, submit and reissue send nothing on this stream. The call to the channel is rescued: it logs one warning with the exception's class only and carries on, because the change has been committed and an error page for it would invite a second tap.
- **Limits.** In production Solid Cable writes broadcasts through a short batch delay (1 millisecond by default), so "sent before the redirect" is a margin of a whole HTTP round trip and not an ordering guarantee; and the test environment uses the in-process test adapter, so the system specs exercise Turbo and the page, not Solid Cable's own delivery. A phone that misses the message (asleep, offline, or in the middle of a navigation, when Turbo drops a refresh) shows the old page until it is reloaded or touched; a reload is always right.

## Live status

Not yet written: lands with the #182 about and design pull request.

## Catching up

Not yet written: lands with the #182 about and design pull request.

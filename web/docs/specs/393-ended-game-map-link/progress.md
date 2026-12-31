# SDD progress — spec: docs/specs/393-ended-game-map-link/
Phase: specify — started — 2026-12-31
Phase: specify — complete — 2026-12-31
Phase: plan — started — 2026-12-31
Ruling: Execution mode Native — the tasks are small and mostly sequential — a slower run if wrong
Phase: plan — complete — 2026-12-31
Phase: execute — started — 2026-12-31
Ruling: baseline is the non-browser specs, 3427 examples with one known failure from Issue 404 — browser specs wait for the full-suite slot in Wave 3 — a browser break that predates this work shows late
Task T0: complete — commits 0cf55d01..4003dc6e — tests: 35 examples, 7 expected failures before the link
Task T1: complete — commits 4003dc6e..e4074fc9 — tests: 171 request examples, 0 failures
Task T2: complete — commits e4074fc9..fca64694 — tests: 10 browser examples, 0 failures
Task T3: complete — commits fca64694..30cf5cde — tests: 224 doc, secrecy and release examples, 0 failures
Ruling: the media is a new spec file, not an addition to board_map_media_spec.rb — the repository keeps one media spec per change and pr-media publishes a whole file — one extra small file
Task T4: complete — commits 30cf5cde..c90e654b — tests: 2 media examples, 0 failures, stills looked at
Phase: review — started — 2026-12-31
Fix: M1-M3 — reopened-draw example, live-arrival check, link placement in board.md, false styleguide sentence — 146 examples, 0 failures
Finding: the media spec reads img.complete once, as the earlier board map media spec does — deferred

# SDD progress — spec: docs/specs/396-shorter-pages/
Phase: specify — started — 2027-01-01
Phase: specify — complete — 2027-01-01
Phase: plan — started — 2027-01-01
Ruling: Execution mode Native — the six tasks build on each other and share view files — slower wall time if wrong
Phase: plan — complete — 2027-01-01
Ruling: No local full-suite baseline; targeted specs only, and CI runs the whole suite — the coordinator said so at Gate B — a failure elsewhere shows in CI, later
Phase: execute — started — 2027-01-01
Task T0: complete — commits 90733ca6..9e593edb — tests: 11 examples, 0 failures
Task T1: complete — commits 9e593edb..8f838a6a — tests: 1857 examples, 0 failures (requests, views, board browser specs); shorter_pages_spec 8 examples, 0 failures
Task T2: complete — commits 8f838a6a..d4c6faf5 — tests: shorter_pages and replaced_results specs 22 examples, 0 failures; 2188 non-browser examples with 1 expected failure, fixed
Task T3: complete — commits d4c6faf5..4912b99d — tests: 2209 examples with 6 old-selector failures, then those four files 75 examples, 0 failures
Task T4: complete — commits 4912b99d..35dd2d69 — tests: the ten rerun browser files 36 examples, 0 failures; the other 18 affected files passed on the first run
Task T5: complete — commits 35dd2d69..4994814d — tests: docs, helper and style specs 378 examples, 0 failures
Ruling: Spec 1.1.0 — the coordinator asked for "support given" and one summary size; a convoy's "Given" reads "convoy given", since "support given" would be wrong there — the words change again if the maintainer prefers others
Ruling: The larger order rows inside an opened power on the host page stay — they are main's host reading view, and the coordinator said to leave them if so — a later Issue can shrink them
Task T6: complete — commits ebdeee33..58a1cd65 — tests: after merging main, 3196 non-browser examples, 0 failures; the affected browser files and all 34 media files pass; rubocop and brakeman clean
Phase: review — started — 2027-01-01
Fix: I1 — the first-screen test holds the host's seat and uses the longest name — red: no Your own seat link; green: 14 examples, 0 failures
Fix: I2 — the redraw test closes joining so Seats is drawn closed — red with the listener skipping Seats; green restored
Finding: a section closed by a person then opened by script has no test — deferred
Finding: two page-driven open and close cases have no browser test — deferred
Finding: over-game folding is tested with a draw only — deferred
Finding: one example matches a catalogue row by Issue number — deferred

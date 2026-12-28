# SDD progress — spec: docs/specs/379-clearer-play/
Phase: specify — started — 2026-12-28
Phase: specify — complete — 2026-12-28
Phase: plan — started — 2026-12-28
Ruling: Spec 1.0.1, AC-3.9 also needs another row reading Submitted — a lone player must not read that everyone else has submitted — one condition and one test to undo
Ruling: Execution mode Native — the tasks share the seat page, its helper and the stylesheet and run one after another — slower if two could have run at once
Phase: plan — complete — 2026-12-28
Phase: execute — started — 2026-12-28
Ruling: Baseline is the non-system suite — a full run needs a shared slot, and main is released and green — a system failure that predates this work would be found at the end
Task T0: complete — commits 02e350ec..ae7ee611 — tests: 9 contract examples fail with NotImplementedError
Task T1: complete — commits ae7ee611..3dd42782 — tests: 3301 non-system examples, 0 failures
Task T2: complete — commits 3dd42782..f8064733 — tests: turn_block and phase specs, 32 examples, 0 failures
Ruling: Spec 1.0.2 (coordinator, answer A) — a host with nothing to order reads the reason before the waiting sentence — the table had dropped it against AC-1.4
Task T3: complete — commits f8064733..bdb88aa9 — tests: 3334 non-system examples, 0 failures
Task T4: complete — commits bdb88aa9..388af474 — tests: 3339 non-system examples and the affected system specs, 0 failures
Task T5: complete — commits 388af474..dfe7387a — tests: 3344 non-system examples, 0 failures
Task T6: complete — commits dfe7387a..7e6c9779 — tests: turn_block_live_spec 15 clean runs of 10 examples; 3344 non-system examples, 0 failures
Task T7: complete — commits 7e6c9779..dbd4ca1c — tests: 3343 non-system examples and the submit system specs, 0 failures
Task T8: complete — commits dbd4ca1c..251d9ede — tests: 3347 non-system examples, 0 failures
Ruling: The live spec opens a new socket after the flag redirect — the redirect's morph can leave a page with no subscription, which happens on main too — the spec would not catch a lost subscription on that path
Ruling: Spec 1.0.3, a failed fetch is also made again when a stream reconnects — the final review showed a woken phone could keep the old block against AC-3.3 — one extra request after a failure, a few lines to undo
Phase: execute — complete — 2026-12-28
Phase: review — started — 2026-12-28
Phase: review — complete — 2026-12-28

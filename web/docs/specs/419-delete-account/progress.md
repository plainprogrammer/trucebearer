# SDD progress — spec: docs/specs/419-delete-account/
Phase: specify — started — 2027-01-01
Phase: specify — complete — 2027-01-01
Phase: plan — started — 2027-01-01
Ruling: Execution mode Native — the waves are sequential and share game.rb — a slower build if wrong
Phase: execute — started — 2027-01-01
Ruling: Baseline and per-task runs are targeted spec files, and commit messages follow the repository's plain style — the brief bars a full local run and AGENTS.md wins over the skill — CI catches a missed failure
Task T0: complete — commits 2fabb7e8..e7b17639 — tests: 2 contract tests fail with NotImplementedError, as intended
Task T1: complete — commits e7b17639..df04df56 — tests: 46 examples, 0 failures; rubocop clean
Task T2: complete — commits df04df56..325b3580 — tests: request, model and doc specs 2865 examples, only the 2 T0 contract tests and the pending access.md pointers fail; rubocop clean
Task T3: complete — commits 325b3580..133570bf — tests: request, model, lib and doc specs 2927 examples; only the T0 contract tests and the access.md pointers fail after the scan fix; rubocop clean
Task T4: complete — commits 6ab540d9..45ae30f — tests: non-system specs 3179 examples, the 3 tripwire and pointer failures fixed and rerun (144 examples, 0 failures); rubocop clean
Task T5: complete — commits 4c13c46f..98c27a10 — tests: non-system specs 3234 examples, 0 failures; rubocop clean
Task T6: complete — commits 98c27a10..fb73f3d6 — tests: non-system specs 3331 examples, 0 failures; handover_live_spec 1 example, 0 failures; rubocop clean
Ruling: the deletion waits 0.5s between the reload messages and closing the account's cable connections — a close overtook the reload and left the former host's page stale (handover_live_spec failed without the wait) — the request and the task are half a second slower
Ruling: spec MINOR v1.1.0: AC-1.9 and AC-1.10, deleted rows leave the database files — the coordinator added it to the first pull request (secure_delete, a checkpoint after the commit, one VACUUM migration) — a long reader delays the truncation
Task T6b: complete — commits 0c5e11ff..b83d2381 — tests: non-system specs 3434 examples, 0 failures; byte, migration and deletion specs 14 examples, 0 failures; rubocop clean
Task T7: complete — commits b83d2381..52330e2d — tests: task specs 13 examples, 0 failures; rubocop clean
Task T8: complete — commits 52330e2d..67c965c5 — tests: doc and word specs 114 examples, 0 failures
Ruling: spec PATCH v1.1.1: notice at the top of the seat page, the date on the history row, no wait in the task — the coordinator asked for all three — a phone of the deleted person's own may keep an old page after the task runs
Ruling: the review's reconnect-refresh for a former host's page is not taken — it would send a message to a rejected cable subscriber, and the coordinator accepted the wait and a stale page after the task — the person's own page may stay stale until it loads another
Task T9: complete — commits abca4194..c4827a66 — tests: CI 3731 non-system and 237 system examples, 0 failures; PR 428
Ruling: the pages plan takes all of its review's findings and is kept in plan-pages.md — the first plan stays as the record of the first pull request until the folder is retired — a reader must open two files
Ruling: the pages plan is approved (coordinator, Gate B) and runs Native on web/419-delete-account-pages, which holds main with #428 — the tasks are sequential — none
Task T10: complete — commits 67b26113..ad193375 — tests: code and migration specs 10 examples, 0 failures; rubocop clean
Task T11: complete — commits ad193375..3500bdc7 — tests: delivery, mailer, filter and doc specs 127 examples, 0 failures
Task T12: complete — commits 3500bdc7..7823f906 — tests: non-system specs 3778 examples, the sheet count fixed and rerun; rubocop clean
Task T13: complete — commits 7823f906..e4756039 — tests: race specs 28 examples, 0 failures
Task T14: complete — commits e4756039..ef1116bb — tests: system spec 2 examples and media spec 5 examples, 0 failures
Ruling: the confirmation no longer asks sign-in to return to it — no spec or plan asks for it, and the path was not an allowed target, so the line did nothing — a signed-out person lands home after sign-in and opens the account page again
Ruling: the spec folder is deleted after the implementation review, not with the documents — the reviewer checks against it — one more commit
Task T15: complete — commits ef1116bb..45383dc1 — tests: docs, page, race, secrecy, style, view and system specs 366 examples and media spec 6 examples, 0 failures; rubocop clean
Ruling: spec PATCH v1.1.4: with no mail the code page is headed Enter your code and offers Get a new code, and a refusal is the error banner — the coordinator ruled from the pictures — a wrong code stays a plain alert, as signing in shows it
Ruling: the implementation review's fixes are taken in one pass, but for the daily cap's check-then-insert, which stays — the limit of 5 in 15 minutes bounds it, as for sign-in links — parallel asks could pass 20 codes a day by a few
Ruling: no coverage gate and no evidence file for this review — the coordinator's process names neither and the folder is about to be retired — a branch without a test is not counted
Phase: execute — complete — 2027-01-01

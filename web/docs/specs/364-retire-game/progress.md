# SDD progress — spec: docs/specs/364-retire-game/
Phase: specify — started — 2026-12-27
Phase: specify — complete — 2026-12-27
Phase: plan — started — 2026-12-27
Ruling: Execution mode Native — the tasks are sequential and nearly all touch game.rb or the same pages — parallel implementers would only have saved little time
Phase: plan — complete — 2026-12-27
Phase: execute — started — 2026-12-27
Task T1: complete — commits 1c7d4f8a..1c7d4f8a — tests: suite without system specs 3081 examples, 0 failures, 1 pending
Task T2: complete — commits caf7ccc2..caf7ccc2 — tests: spec/models and spec/docs 968 examples, 0 failures
Task T3: complete — commits 19f42e48..19f42e48 — tests: suite without system specs 3129 examples, 0 failures, 1 pending
Task T4: complete — commits a53e4758..a53e4758 — tests: suite without system specs 3151 examples, 0 failures, 1 pending
Task T5: complete — commits e1d88024..e1d88024 — tests: suite without system specs 3166 examples, 0 failures, 1 pending
Task T6: complete — commits a911b231..a911b231 — tests: suite without system specs 3175 examples, 0 failures, 1 pending
Task T7: complete — commits e25c9e9a..e25c9e9a — tests: suite without system specs 3178 examples, 1 pointer failure fixed and rerun green, 1 pending
Task T8: complete — commits b175c685..b175c685 — tests: spec/system/retire_game_spec.rb and retired_pages_spec.rb 22 examples, 0 failures; media spec 1 example, 0 failures
Task T9: complete — commits 7e4ef561..7e4ef561 — tests: spec/docs and spec/release_tools 163 examples, 0 failures
Task T10: complete — commits a055bc8e..a055bc8e — tests: full web run at 7e4ef561 3348 examples, 1 failure in session_forms_spec.rb:322 (8 of 8 alone; coordinator: leave it); every AC matched to a test
Phase: execute — complete — 2026-12-27
Phase: review — started — 2026-12-27
Fix: I1 — a removed phase number in a retired game now gets the retired answer — 5 tests red then green
Fix: I2 — seven behavior-document sentences corrected — spec/docs 105 examples, 0 failures
Fix: M1-M3 — reveal banner race, draw banner race, reload of the one-time QR page — red then green
Fix: M5-M9 — forgery test, tightened assertions, sweep of a game retired mid-play, cookie cap test, comment — suite without system specs 3188 examples, 0 failures
Ruling: fix Minors 1-3 and 5-9 although the review skill defers Minors — 1-3 and 5 broke the spec or plan, the rest are tests and a comment this branch adds to a secrecy feature — cost if wrong: a few more lines to review
Ruling: Minor 4 left as it is, a stepped-in save that loses the race keeps the 409 retired page — AC-2.7 forbids an error page there and the stranger response is a 404; no order is shown; a test now pins it — cost if wrong: one view arm to change
Ruling: I3, docs/architecture.md now says less than the app does, is not changed here — root files go in their own pull request — cost if wrong: the decision record stays wrong until a repo pull request
Ruling: no second local full run with system specs after the fix pass — the changes are early returns, tests and documents, and CI runs the whole suite before ready — cost if wrong: one more CI round
Phase: review — complete — 2026-12-27 — evidence PASS

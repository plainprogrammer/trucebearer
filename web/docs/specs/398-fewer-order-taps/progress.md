# SDD progress — spec: docs/specs/398-fewer-order-taps/
Phase: specify — started — 2027-01-01
Phase: specify — complete — 2027-01-01
Phase: plan — started — 2027-01-01
Ruling: Execution mode Native — the tasks form one chain through order_choices and the picker views — little, if wrong: slower
Ruling: spec MINOR v1.1.0: FR-7, a double tap cannot choose — probe showed the second tap lands on the next page, asked for at Gate A — approval sought at Gate B, else FR-7 and T4 are dropped
Ruling: Double-tap task is T3 in the final plan (an earlier line says T4) — if FR-7 is refused, drop T3 and point T5 and T6 at T2 — the wrong task would be dropped otherwise
Ruling: Gate B approved with spec 1.1.0; no local full suite and no slot, targeted specs then CI (coordinator) — the other tasks run full suites — a break outside the targeted files shows only in CI
Phase: execute — started — 2027-01-01
Task T0: complete — commits c9ba538b..1884e529 — tests: contract cases pass, committed with T1
Task T1: complete — commits c9ba538b..1884e529 — tests: 1256 request, style, doc and model and 23 browser examples, 0 failures
Task T2: complete — commits 1884e529..22bc05e5 — tests: 104 targeted examples and the secrecy case rerun, 0 failures
Task T3: complete — commits 22bc05e5..e879a6b0 — tests: 72 double-tap and style and 123 browser examples, 0 failures
Task T4: complete — commits 7259c99c..31acb34f — tests: 3 seeded examples, 0 failures, 4.6 s; 192 hidden moves (92 same, 100 no route)
Task T5: complete — commits c7af78f0..0e4d33b2 — tests: 183 proof, document and style examples, 0 failures
Task T6: complete — commits 0e4d33b2..f2df3ec0 — tests: 2 media examples, 0 failures
Ruling: the double-tap wait ends in the iOS native shell (iPhone 17e simulator, iOS 27.3, XCUITest touches, three orders saved on freshly drawn steps); Safari, a real phone and older iOS were not tried — Gate B asked for the simulator — a wait that sticks elsewhere would stop ordering there
Phase: review — started — 2027-01-01
Fix: I1 — the simulator check was already done and is now logged — three orders saved by real touches
Fix: I2 — the wait's 400 ms is pinned — fails at 150 ms, 260 examples 0 failures
Fix: M1-M4 — matching convoy saved, seeded cases adjudicated once, constant renamed, coast words moved — 260 examples 0 failures, rubocop clean

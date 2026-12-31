# SDD progress — spec: docs/specs/403-larger-map-units/
Phase: specify — started — 2026-12-31
Phase: specify — complete — 2026-12-31
Ruling: spec MAJOR v2.0.0: an empty province's supply-center marker stands on the unit anchor — removes all 17 empty-marker entries, as the coordinator asked — markers sit elsewhere than in the chosen pictures until AC-2.2 is put back and the entries return
Phase: plan — started — 2026-12-31
Ruling: spec PATCH v2.0.1: the trial table lists Holland's marker too — exact outlines need that entry — none, the table is informative
Ruling: Execution mode Native — the four tasks run one after another on shared files — a slower build if wrong
Phase: plan — complete — 2026-12-31
Ruling: spec MAJOR v3.0.0: no dislodged unit is drawn smaller — the coordinator chose a full-size Liverpool spot with the marker moved — put the size field and its tests back
Phase: execute — started — 2026-12-31
Task T1: complete — commits 1f4d1171..1f4d1171 — tests: layout spec 24 examples, 0 failures
Task T2: complete — commits 7ece6721..7ece6721 — tests: targeted run 1190 examples, 0 failures
Task T3: complete — commits 4673054b..4673054b — tests: targeted run 1190 examples, 0 failures; rubocop clean
Ruling: spec MINOR v3.1.0: at least four fifths of a dislodged unit's square is inside its province — the coordinator asked after Belgium's and Venice's read as the neighbor's — drop the floor from the checks and the moves it forced
Phase: execute — complete — 2026-12-31
Phase: review — started — 2026-12-31
Ruling: review finding 1 (some units move where another dislodged spot would do) — the spots stay as the coordinator accepted them and design-system.md now says when a unit moves — up to four units stand a few pixels off their anchors for no need

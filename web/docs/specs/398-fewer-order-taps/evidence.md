---
name: evidence
description: Review evidence for feature 398, fewer screens and taps for each order
---

# Evidence: Fewer screens and taps for each order

**Status:** FAIL
**SHA:** 120225408bb61ffdf84a3bc7da48a323b834ff96

FAIL for one reason: the app declares no coverage command and has no coverage tool, so the branch coverage gate cannot be
measured. Every acceptance criterion has a test, and the review found no critical defect.

## Acceptance Criteria

Paths are under `web/spec/`. The mapping is the reviewer's (Opus, read-only), of f2df3ec0.

| AC | Tests |
|----|-------|
| AC-1.1 to AC-1.9 | `requests/order_pickers_spec.rb`, `models/order_choices_spec.rb`, `system/order_pickers_spec.rb`, `system/picker_layout_spec.rb` |
| AC-2.1 to AC-2.4 | `models/order_choices_spec.rb`, `system/picker_layout_spec.rb`, `requests/order_screen_spec.rb` |
| AC-3.1 to AC-3.7 | `models/order_choices_spec.rb`, `requests/order_pickers_spec.rb`, `requests/convoy_choice_secrecy_spec.rb`, `models/convoy_choice_proof_spec.rb` |
| AC-4.1 to AC-4.10 | `models/order_choices_spec.rb`, `requests/order_pickers_spec.rb`, `requests/native_rules_routes_spec.rb`, `system/picker_layout_spec.rb`, `system/picker_double_tap_spec.rb` |

Output:

- At f2df3ec0, every spec outside `spec/system`: 3521 examples, 0 failures.
- At f2df3ec0, 24 system spec files that reach the picker or order screens: 125 examples, 0 failures.
- At 12022540, the specs the review fixes touch: 260 examples, 0 failures; `rubocop`: 589 files, no offenses.
- The pinned wait length fails when the wait is set to 150 ms ("expected: 400, got: 150").

## Diff Branch Coverage

- Coverage command: `unsupported`
- Threshold: 90
- Result: not measured

## Uncovered Branches

| Branch | Test or Ruling |
|--------|----------------|
| `carried_by_others` with an own fleet on a split coast, or fleets of two other powers | Ruling below |
| A double tap that starts on "Support" or "Convoy" | Ruling below |
| A split-coast province as an army's destination in the seeded check | Ruling below |

## Rulings

- `Ruling:` Execution mode Native — the tasks form one chain — little, if wrong: slower
- `Ruling:` spec 1.1.0 adds FR-7, a double tap cannot choose — approved at Gate B — a second tap saves an order nobody chose
- `Ruling:` the double-tap task is T3 in the final plan — an earlier log line says T4 — the wrong task read from the log
- `Ruling:` no local full suite and no slot; targeted specs, then CI (coordinator) — a break outside them shows only in CI
- `Ruling:` the wait ends in the iOS native shell (iPhone 17e simulator, iOS 27.3); Safari, a real phone and older iOS were not
  tried — Gate B asked for the simulator — a wait that sticks elsewhere would stop ordering there
- `Ruling:` the three branches above get no test — the first reads position only and the same for any power or coast, one
  style rule holds both buttons and rows, and coasts do not apply to armies — a fault in one of them would go unseen
- `Ruling:` coverage is not measured — adding a coverage tool is a new dependency outside this Issue — an untested branch

## Deferred Minors

None. All four of the review's minor findings are fixed.

## User Approval

- Not asked as a separate step. The coordinator said to go on to the draft pull request after this review; the rulings go to
  the coordinator with `worker_done`.

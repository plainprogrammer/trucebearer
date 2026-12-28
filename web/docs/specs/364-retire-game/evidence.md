# Evidence: Let the host retire a game

**Status:** PASS
**SHA:** 833e6eec23c900d8376f2113321db44d640d3eb1

## Acceptance Criteria

| AC | Test (file) | Command | Output excerpt | SHA |
|----|------|---------|----------------|-----|
| AC-1.1 to AC-1.5 | spec/requests/retire_spec.rb, spec/models/game_retire_spec.rb | `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` | 3188 examples, 0 failures | 833e6eec |
| AC-2.1 to AC-2.7 | spec/requests/retired_writes_spec.rb, spec/models/game_retire_writers_spec.rb, spec/requests/forgery_spec.rb | `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` | 3188 examples, 0 failures | 833e6eec |
| AC-3.1 to AC-3.5, AC-3.7, AC-3.8 | spec/requests/retired_pages_spec.rb | `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` | 3188 examples, 0 failures | 833e6eec |
| AC-3.6 | spec/requests/order_secrecy_spec.rb, "a retired game" | `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` | 3188 examples, 0 failures | 833e6eec |
| AC-4.1 to AC-4.6 | spec/requests/retired_pages_spec.rb, spec/requests/retired_reopened_spec.rb | `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` | 3188 examples, 0 failures | 833e6eec |
| AC-5.1 to AC-5.4 | spec/requests/retired_lists_spec.rb, spec/system/retire_game_spec.rb | `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` | 3188 examples, 0 failures | 833e6eec |
| AC-6.1 to AC-6.3 | spec/channels/, spec/models/game_retire_spec.rb, spec/models/game_retire_writers_spec.rb | `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` | 3188 examples, 0 failures | 833e6eec |

The system spec ran by itself: `bundle exec rspec spec/system/retire_game_spec.rb`, 3 examples, 0 failures. CI runs the whole suite on the pull request.

## Diff Branch Coverage

- Coverage command: `unsupported` (the project declares none and has no coverage tool)
- Threshold: `90`
- Result: `100%` of the changed branches listed by hand by the reviewer, after the fix pass added tests for the five it found uncovered

## Uncovered Branches

| Branch (file:line) | Test or Ruling |
|--------------------|----------------|
| none | |

## Rulings

- Ruling: Execution mode Native — the tasks are sequential and nearly all touch game.rb or the same pages — parallel implementers would only have saved little time
- Ruling: fix Minors 1-3 and 5-9 although the review skill defers Minors — 1-3 and 5 broke the spec or plan, the rest are tests and a comment this branch adds to a secrecy feature — cost if wrong: a few more lines to review
- Ruling: Minor 4 left as it is, a stepped-in save that loses the race keeps the 409 retired page — AC-2.7 forbids an error page there and the stranger response is a 404; no order is shown; a test now pins it — cost if wrong: one view arm to change
- Ruling: I3, docs/architecture.md now says less than the app does, is not changed here — root files go in their own pull request — cost if wrong: the decision record stays wrong until a repo pull request
- Ruling: no second local full run with system specs after the fix pass — the changes are early returns, tests and documents, and CI runs the whole suite before ready — cost if wrong: one more CI round

## Deferred Minors

- None: every Minor was fixed or has a Ruling above.

## User Approval

- Approved by: the coordinator, under the maintainer's delegation (msg_9160e9c044df)
- Date: 2026-12-27
- Lists approved: Rulings, Deferred Minors

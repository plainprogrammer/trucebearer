---
name: evidence
description: Review evidence for shorter seat and host pages
---

# Evidence: Shorter seat and host pages after a reveal

**Status:** FAIL
**SHA:** 85543245c168953d7ca7ab34cddcfdb4a7425b8e

## Acceptance Criteria

Commands at this SHA: **A** is `rspec spec/requests spec/views spec/helpers spec/docs spec/styles spec/models` (3197 examples, 0 failures). **B** is the affected files of `spec/system`, one run each (73 examples in 15 files, 0 failures). R is `spec/requests/shorter_pages_spec.rb`, S is `spec/system/shorter_pages_spec.rb`, H is `spec/helpers/fold_helper_spec.rb`.

| AC | Test | Command |
|----|------|---------|
| AC-1.1 to AC-1.5, AC-1.7, AC-1.9 | R "the seat page", "the results pages"; H | A |
| AC-1.6 | R, a drawn game only (deferred below) | A |
| AC-1.8, AC-2.9 | S "the height of the pages" | B |
| AC-2.1, AC-2.3 to AC-2.8 | R "the host page"; H | A |
| AC-2.2 | S "the height of the pages", with the host's seat held and a 40-character game name | B |
| AC-3.1 to AC-3.5 | R "the host section"; H | A |
| AC-3.6, AC-4.1 to AC-4.5 | S, the redraw, keyboard and no-script examples | B |

## Diff Branch Coverage

- Coverage command: unsupported (none declared); branches enumerated by hand by the reviewer
- Threshold: 90
- Result: above the threshold: of about 43 enumerated branches, one had no test (the click that forgets a section) and one was unreachable, since removed

## Uncovered Branches

| Branch (file:line) | Test or Ruling |
|--------------------|----------------|
| `app/javascript/application.js:16`, a person closes a section they opened | Ruling: deferred as a Minor; the line is one call on a set |

## Rulings

See `progress.md`: native execution; no local full-suite run, CI runs it (the coordinator's instruction); spec 1.1.0 for "support given" and "convoy given"; the host reading view's larger rows stay.

## Deferred Minors

- `Finding:` no test opens a section again by script after a person closed it — deferred
- `Finding:` a board check newly drawn open, and a power's group closing once its dislodged unit is gone, have no browser test — deferred
- `Finding:` a finished game that folds is tested with a draw only, not a win or a retirement — deferred
- `Finding:` one example matches a design-system row by its Issue number, as other examples in `spec/docs` do — deferred

## User Approval

- Approved by:
- Date:
- Lists approved:

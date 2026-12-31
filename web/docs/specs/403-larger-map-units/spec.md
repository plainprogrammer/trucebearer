# Feature 403: Larger units and abbreviations on the board map

**Type:** architectural
**Status:** Approved
**Version:** 3.1.0
**Created:** 2026-12-31
**Last Updated:** 2026-12-31
**Branch:** `web/403-larger-map-units`

---

## Problem Statement

On a phone the board map is too small to read. A unit is about 4 pixels wide at the width of the column and a province abbreviation about 2 pixels high, so a player has to pinch far in to check where the pieces stand. The maintainer saw this on the map of a real game.

## Goals

- Units are drawn at 1.75 times today's size, province and coast abbreviations and supply-center markers at 1.25 times.
- In every position the board can hold, no unit, abbreviation or marker touches another.
- A reader can still tell which province each mark belongs to: who owns a supply center, which abbreviation goes with which unit, and where a dislodged unit was.

## Non-Goals

- Reading a unit's initial without zooming. At the column's width the initial stays too small; the words under the map name every unit.
- New anchors in `assets/map/`, or any change to the base map, its copy, or the icon drawings.
- Panning, zooming controls, or tapping on the map (#389, #187). Nothing is built towards them.
- Links to the board page from elsewhere (#393).
- A change to the page around the image, or to the words under it.

## Users and Context

**Primary users:** a player on a phone who is away from the table, or unsure of it, and opens the board map to check the pieces.
**Secondary users:** whoever later builds #389 (the map on the order screen) and #187 (tap to order), who need to know where each mark stands.
**Usage context:** the picture is as wide as a phone's column (358 CSS pixels at a width of 390) and the player pinches to zoom.
**User mental model:** a unit sits in its province; the abbreviation by a unit names where it is; a colored marker inside a province says who owns that supply center.

## Terms and measures

All lengths are in map units: the base map is 1000 wide and 937.5 high, so on a 390-pixel phone one unit is 0.358 CSS pixels at the column's width.

| Term | Meaning |
|---|---|
| Place | A name in the anchors file: a province, or a province and a coast (81 places: 75 provinces and 6 coasts) |
| Province place | The place named for the province alone, without a coast. A supply center belongs to it |
| Held place | A place where a unit stands. In a province with no standing unit but a dislodged one, the dislodged unit's place counts as held too |
| Held spot, empty spot | Where an abbreviation or marker is drawn when its place is held, and when it is not |
| Marks | Units, dislodged units, abbreviations and supply-center markers. The dashed ring round a dislodged unit is not a mark |

| Mark | Size | The area it takes, for the checks |
|---|---|---|
| Unit | a square of side 18.025 (today 10.3) | the whole square |
| Province abbreviation | font size 7.6875 (today 6.15) | a box (0.66 × characters + 0.2) × font size wide and one font size high, on its middle. The box includes the white outline |
| Coast abbreviation | font size 5.775 (today 4.62) | the same formula |
| Supply-center marker | a square of side 7.725 (today 6.18) | the square of side 6.76 (7/8 of the marker's side) on its middle, which just holds the disc of radius 3.38 that the artwork draws |
| Dislodged unit | as a unit | the whole square |

**The width assumption.** The image cannot load the web font, so abbreviations are set in the phone's own monospace font. A character is taken as 0.66 of the font size wide. SF Mono (iOS) is 0.618, Menlo 0.602 and the usual Android monospace 0.600, so the margin is at least 6%.

**Touching.** Two marks touch when their areas overlap; a shared edge is not touching. No further clearance is asked for, because the areas already carry margins (letters fill about 0.7 of their box's height).

**The states a province can be in**, from what the rules engine lets a position hold: empty; a unit on one of its places; a unit on one of its places and a dislodged unit from one of its places; a dislodged unit alone (the position editor can remove or move the attacker). Dislodged units are read from the position's list, whatever the phase is called. Two marks **can be on the board together** when some choice of states shows both, so the checks cover every state of a province against every state of every other.

## User Stories

### Story 1: A map that is easier to read

**As a** player on a phone
**I want** larger units, abbreviations and markers
**So that** I can check the board with less zooming

**Acceptance criteria:**

- [ ] **AC-1.1** Given any position When the map is drawn Then every standing unit is a square of side 18.025 made from the artwork's small drawing, with its power's color, initial and white outline
- [ ] **AC-1.2** Given any position When the map is drawn Then all 81 abbreviations are drawn once each, 7.6875 (province) or 5.775 (coast) high, in the `text` color, with an outline in `on-power` whose stroke is 0.2 of the font size and is painted behind the letters
- [ ] **AC-1.3** Given any position When the map is drawn Then all 34 supply-center markers have side 7.725 and keep today's owned and unowned looks
- [ ] **AC-1.4** Given the colors in the tokens and in the base map's own style When contrast is computed Then `text` is at least 4.5:1 against the white outline, every fill an abbreviation can lie on (land, sea, impassable, outside play) and every owner's tint
- [ ] **AC-1.5** Given a phone that holds the picture of a board from before the release When the board page is opened Then it names a new address, so the new picture is fetched
- [ ] **AC-1.6** Given the map with all 81 abbreviations in the test browser When each is measured Then none is wider than the width assumption allows, and its outline is painted

### Story 2: Nothing hides anything

**As a** player
**I want** every mark to stand clear and clearly belong to its province
**So that** I never misread who is where or who owns what

**Acceptance criteria:**

- [ ] **AC-2.1** Given a held place with no exception When the map is drawn Then the unit stands on the place's unit anchor and, from the unit's middle: the place's abbreviation is at (0, +12.96) for a province and (0, +12.0) for a coast (just below the unit), and, for a province place with a supply center, the marker is at (−12.49, −5.63) (just left, tops level)
- [ ] **AC-2.2** Given a place that is not held, or a supply center whose province place is not held, with no exception When the map is drawn Then its abbreviation stands on its label anchor, as today, and the marker stands on the province place's unit anchor, where a unit would stand. The anchors file's marker points are then used by nothing
- [ ] **AC-2.3** Given a unit on a coast of St Petersburg, Bulgaria or Spain When the map is drawn Then the coast's abbreviation is at its held spot, and the province's abbreviation and marker and the other coast's abbreviation are at their empty spots; and given a unit on the province place Then both coast abbreviations are at their empty spots
- [ ] **AC-2.4** Given every pair of marks that can be on the board together When their areas are compared Then no pair touches
- [ ] **AC-2.5** Given every marker, held and empty When it is placed Then its whole disc is inside its own province's outline
- [ ] **AC-2.6** Given every held place When the unit is placed Then its middle is inside its province's outline (a coast place counts as its province)
- [ ] **AC-2.7** Given the abbreviation below a standing unit When its distance to that unit's middle is compared with its distance to every other province's standing or dislodged unit Then the first is at most nine tenths of each of the others
- [ ] **AC-2.8** Given an abbreviation at its empty spot When it is placed Then its middle is inside its own province's outline. This includes a province's abbreviation while its unit is on a coast: it names the whole province it lies in, the coast's abbreviation names the unit, and the province's middle can be nearer a neighbor's unit
- [ ] **AC-2.9** Given every mark and every ring that can be drawn When it is placed Then it lies wholly inside the picture (1000 by 937.5)

### Story 3: A retreat that can be read

**As a** player in a retreat phase
**I want** a dislodged unit set apart, inside the province it was driven from
**So that** I know what has to retreat, and from where

**Acceptance criteria:**

- [ ] **AC-3.1** Given a dislodged unit and no exception for the place its attacker stands on When the map is drawn Then it is a full-size unit whose middle is 21 left of and 12.25 below the standing unit's middle, inside a dashed `danger` ring of radius 0.62 of its side; the ring and then the unit are drawn above everything else, so the ring passes under its own unit, whose corners reach past it
- [ ] **AC-3.2** Given each of the 81 places held, with a dislodged unit in that province When the dislodged unit is placed Then its middle and at least four fifths of its square are inside the province's outline, and it touches no mark that can be on the board with it, other dislodged units included
- [ ] **AC-3.3** Given any dislodged unit, at any place When it is drawn Then it is the size of any other unit; a place where no spot meets the checks goes back to the maintainer
- [ ] **AC-3.4** Given a dislodged unit in a province where no unit stands When the map is drawn Then the province is drawn as if a unit stood on the dislodged unit's place, with that unit left out: the same spot for the dislodged mark, and the held spots for the abbreviation and marker

### Story 4: One table of spots

**As a** developer of the drawing, and later of a screen that shows the same map
**I want** the spot of every mark without reading it out of a drawing
**So that** the checks and a later screen agree with what is drawn

**Acceptance criteria:**

- [ ] **AC-4.1** Given a place and the state of its province When the spots are asked for Then the unit, abbreviation, marker and dislodged spots and sizes returned are the ones the drawing uses
- [ ] **AC-4.2** Given the exception data When any one entry is put back to the default Then the check that entry names fails, so no entry is unneeded
- [ ] **AC-4.3** Given a bad exception entry (an unknown place, mark, case or check; two entries for one place, mark and case; a marker entry for a place with no supply center; a case on a dislodged entry or none on another; an entry that changes nothing; no reason) When the suite runs Then it fails and names the entry

## Functional Requirements

### FR-1: Sizes and artwork

**Must:**
- Draw the sizes in "Terms and measures".
- Draw each unit from the small army or fleet drawing: the icon helper is asked for 20 as today and the result is scaled by 0.515 × 1.75; a marker is asked for at 12 and scaled by 0.515 × 1.25. The full drawings are for icons from 24 pixels up, and a unit on this map is about 6 CSS pixels at the column's width and 19 when pinched three times.
- Draw the ring as in the pictures the maintainer chose from, in parts of the side of the unit it surrounds: radius 0.62, line 0.077, dash 0.19, gap 0.13.

**Must not:**
- Change the icon drawings or the icon helpers.

### FR-2: A fixed rule with a table of exceptions

A mark's spot depends only on its place and on the state of its own province. The default rule is AC-2.1, AC-2.2 and AC-3.1. Where the default would fail a check, one exception entry moves that one mark. A dislodged unit's entry is found by the place of the unit standing in its province, or by its own place when none stands.

**Must:**
- Keep the exceptions as plain data, one entry for each moved mark, each naming the check the default fails there and saying in one line why.

**When writing an entry** (a rule for its author, reviewed and not tested):
- Move the abbreviation or marker before the unit; move a unit off its anchor only when that is not enough.
- For a dislodged unit prefer the default spot, then another spot inside the province. It is never drawn smaller.
- If no entry can meet the checks at some place, stop and ask the maintainer. A check is never weakened to fit.

**Must not:**
- Search for a spot while drawing, or move a mark because of what stands in a neighboring province. A mark that jumped with the neighbors could not be found again, and no later screen could put a target on it.

### FR-3: The checks run over every anchor

**Must:**
- Check AC-2.4 to AC-2.9 and AC-3.2 over all 81 places and every state, from the copied base map's outlines and anchors, so a changed master that breaks one fails the suite and names the place.

### FR-4: Composed while drawing

**Must:**
- Move and resize abbreviations in the drawing as it is composed. The base map's labels carry no name, so each is matched to its place by the anchors' label point; unless all 81 match one to one, drawing raises.
- Keep any new data file outside `app/assets/` (which is served to browsers), read it through the drawing's list of data files (`BoardMap::DATA`), and list any new code file in `BoardMap::FILES`, so no phone keeps an old picture.

**Must not:**
- Edit the copies of the base map or anchors, add a file to their folder, or read `assets/map/` at run time.

### FR-5: The documents say what is drawn

**Must:**
- Rewrite, in the pull request that ships the change: `docs/design-system.md`, "The board map" (sizes, outline, dislodged, the placement rule and its exceptions), "Units and supply centers" (the size the map draws at) and the palette's "Used for" line of `on-power`; `docs/behavior/board.md`, "The board map" (the drawing and the files in its address); and `CHANGELOG.md`.

## Design and Contracts

### Data Model

An exception entry has:

| Field | Values |
|---|---|
| place | a place name from the anchors file |
| mark | unit, abbreviation, marker, or dislodged |
| case | held or empty (dislodged entries have none) |
| offset | map units from the default spot, so the entry follows its anchor if the master moves it |
| check | which check the default fails: touches, leaves the province, nearer another unit, or leaves the picture |
| reason | one line in plain words, citing no spec |

A trial drawing that meets the checks needs about 30 entries, and about 50 with the floor of AC-3.2. The exact entries are fixed while building, by the checks.

| Case | Trial entries |
|---|---|
| Held: units moved | den, ven (at most 6 map units) |
| Held: markers moved | hol, lon, lvp, nap, rom |
| Empty: abbreviations moved | bul-sc, edi, lvp, nap, ven |
| Empty: markers moved | none (17 were needed with the marker on today's marker point) |
| Dislodged: turned another way (5 today) | 22: adr alb apu bel bul-ec bul-sc den edi hol lon lvp nap pie pru rom ruh spa-sc stp-sc tus ven wal yor |

### Interface Contracts

- The drawing stays an SVG made from one position, at the same address scheme, with the same cache and access rules (`docs/behavior/board.md`, "The board map").
- One object holds the rule and the table. Asked about a place in a given state of its province, it answers the middle and size of the unit, the abbreviation, the marker if any and the dislodged mark with its ring. It reads the anchors and the exception data only. The drawing and the checks ask it.
- The groups and data attributes the drawing carries today (`map-unit`, `map-center`, `map-dislodged`, `data-province`, `data-power`, `data-type`, `data-center`) stay.

## Non-Functional Requirements

### Performance

- Drawing does no search; its time stays of the same order as today's, and each board is still drawn once and cached.

### Security

- No change. The exception data is part of the repository; no user input reaches the drawing.

### Reliability

- A missing anchor, an unmatched label or an unreadable exception file is a fault that raises and is seen, as any drawing error is today.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| The master anchors or outlines change and a check no longer holds | The suite fails, naming the place and the check |
| An exception entry is wrong or unneeded | The suite fails, naming the entry |
| A phone's monospace font is wider than 0.66 | Abbreviations may come close to a neighbor. CI cannot see a phone's font; the manual iPhone check covers it (#71) |
| The dashed ring of a dislodged unit crosses another mark | Accepted: the ring is a thin dashed line, drawn on top. At the default spot it clears its own standing unit and abbreviation |

## Open Questions

None.

## Out of Scope (Future Considerations)

- A larger step (units three times today's size) was drawn and set aside: it moves many more marks and pushes dislodged units over borders.
- Arrows or other order drawings on the map.

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2026-12-31 | Initial approved spec |
| 2.0.0 | 2026-12-31 | AC-2.2: an empty province's supply-center marker stands on the unit anchor, not on today's marker point, which removes all 17 entries for empty markers. The coordinator asked for a simpler default wherever one removes many entries |
| 2.0.1 | 2026-12-31 | Trial table: Holland's marker also needs an entry when the outlines are measured exactly. No requirement changes |
| 3.0.0 | 2026-12-31 | No dislodged unit is drawn smaller: at Liverpool a full-size spot exists when its supply-center marker moves a little and the dislodged unit goes below. The coordinator chose it |
| 3.1.0 | 2026-12-31 | AC-3.2 also asks that at least four fifths of a dislodged unit's square is inside its province: with the middle alone, Belgium's and Venice's read as the neighbor's. The coordinator asked for it |

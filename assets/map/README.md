# Classic base maps

Two original SVG base maps of the classic board for Trucebearer, labeled only with province abbreviations. Units, supply-center markers, territory tints and order arrows are layered on top later, using the anchors files.

| File | What it is |
|---|---|
| `classic-realistic.svg` | Simplified real coastlines, with two local enlargements (western Britain, southern Italy). Working zoom 5× |
| `classic-geometric.svg` | Every province and sea about the same area, filling a square board; every border at 0°, 45° or 90°; no land outside play inside the seas. Working zoom 2.5× |
| `classic-<style>.anchors.json` | Where labels, units and supply-center markers sit in each area |
| `validation-report.md` | Adjacency checks and every area's tap circle, per style |
| `compare.html` | Both maps side by side at phone size, with a tap-circle overlay |
| `PROVENANCE.md` | Dated record of independent creation |
| `screens/` | Screenshots of both maps at phone size, for review |
| `source/` | Everything needed to regenerate the maps |

**Working zoom** is the zoom at which players tap, measured against the board shown 390 pt wide. At that zoom, every area holds a circle of at least 44 pt in the realistic style. In the geometric style, every province holds at least 36 pt, and all but three hold 44 pt. Labels are sized for the working zoom (12 pt, coasts 9 pt), so at "whole board" zoom they're small. An app may want to keep labels at a constant on-screen size as the map zooms.

## Structure

```xml
<svg viewBox="0 0 1000 H" class="map-root map-root--realistic" role="img" aria-labelledby="map-title">
  <title id="map-title">…</title>
  <style>/* every rule is :where(.map-root …): zero specificity, so any app rule wins */</style>
  <g id="backdrop"><rect class="map-frame"/><path class="map-neutral"/></g>
  <g id="areas">
    <path id="vie" data-area="vie" data-abbr="VIE" class="map-area map-area--land" d="…"/>
    <path id="nth" data-area="nth" data-abbr="NTH" class="map-area map-area--sea" d="…"/>
    <path id="swi" data-area="swi" data-abbr="SWI" class="map-area map-area--impassable" d="…"/>
    <path id="stp-nc" data-area="stp-nc" data-abbr="nc" data-province="stp" class="map-area map-area--coast" d="…"/>
  </g>
  <g id="labels" aria-hidden="true" font-size="…"><text class="map-label" x="…" y="…">VIE</text>…</g>
</svg>
```

- **IDs** are the gem's province IDs (`data/maps/classic.yml` in `adjudicator/`). A coast the gem writes as `bul/ec` is `bul-ec` here, because a slash is awkward in an SVG id or a CSS selector; its path also carries `data-province="bul"` and `data-abbr="ec"`. Every area also carries `data-area` with the same value as its id, so a page that shows two maps, or prefixes IDs, can still find areas. Switzerland (`swi`) is drawn but isn't in the gem: it isn't a space.
- **Coast areas** are invisible tap targets (`fill: none; pointer-events: all`) drawn over their province, so a tap near the coast picks the coast. The province shape stays whole, for armies and for tints.
- **Styling hooks:** `.map-area--land`, `--sea`, `--impassable`, `--coast`, `.map-neutral`, `.map-frame`, `.map-label`, `.map-label--coast`. To tint a territory, add a class or style to the area's path; nothing in the SVG will override it.
- Label sizes are `font-size` attributes (on the labels group, and on each coast label), not CSS, so two maps on one page never share them.
- No `url(`, `opacity`, filters or blend modes, per the app's inline-SVG rules. Default colours come from the design tokens: land `#dde8ee`, sea Ice `#a7c4d4`, borders and labels Iron `#22262b`, land outside play `#eef3f6`.

## Anchors

```json
{"style": "realistic", "working_zoom": 5, "viewBox": [0, 0, 1000, 937.5],
 "areas": {"vie": {"label": [x, y], "unit": [x, y], "sc": [x, y]}, "stp-nc": {"label": [x, y], "unit": [x, y]}}}
```

Coordinates are in the SVG's viewBox units. At the working zoom, a 20 pt unit icon centred on `unit`, a 12 pt supply-center marker centred on `sc`, and the label all fit inside the area without overlapping. Coasts have `label` and `unit` (fleets sit on coasts) but no `sc`. Switzerland has no anchors.

## Regenerating

```bash
cd assets/map/source
pip install -r requirements.txt
python -m tapmap fetch              # Natural Earth, verified against SOURCES.lock
python -m tapmap generate --style all
python -m tapmap compare
python -m pytest                    # adjacency, tap sizes, SVG rules, no folds, matches the gem
```

Never edit the SVGs by hand. Every change goes through `source/borders.yaml` (border lines, each with a `basis` note), `source/areas.yaml` (seed points, straits, coasts, lenses) or the generator, and is logged in `PROVENANCE.md`.

`source/reference/classic.yaml` holds the game topology the maps are checked against. `test_reference_matches_gem` checks that it matches the adjudicator gem's `adjudicator/data/maps/classic.yml` exactly: areas, supply centers, and army and fleet adjacency. If the gem's map changes, that test fails until the reference and the maps are brought back in line.

## License

The map artwork, the anchors files, the comparison page, and everything in `source/` (border and area data, the reference topology and the `tapmap` generator) are licensed under CC BY-SA 4.0. See `assets/LICENSE` and the map in the root `NOTICE`. The license grants no rights in the Trucebearer name or logo; see `TRADEMARKS.md`.

Coastlines: made with Natural Earth, free vector and raster map data at naturalearthdata.com. Natural Earth is in the public domain, so no credit is required; it is given as a courtesy.

The maps are drawn independently. They don't reproduce, trace or adapt any published game board; `PROVENANCE.md` records how they were made.

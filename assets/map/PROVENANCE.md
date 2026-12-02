# Provenance: classic base maps

A dated record of how these maps were made, kept as evidence of independent creation (see the project's legal guardrails, Content rules). No published game board, in any edition, was opened, viewed, traced or consulted at any point.

## Sources

- **Coastlines:** Natural Earth 1:50m land, release v5.1.2, from `github.com/nvkelso/natural-earth-vector`. Public domain. File names, release tag and SHA-256 checksums are in `source/SOURCES.lock`.
- **Topology:** the game's province set, supply centers and army and fleet adjacency, written from public knowledge of the game as a functional dataset in `source/reference/classic.yaml`. Checked against the Trucebearer adjudicator gem's map file (`adjudicator/data/maps/classic.yml`) on 1 December 2026; they match exactly.
- **Everything else** (border lines, sea boundaries, seed points, straits closed as land) was authored for this project. Each line in `source/borders.yaml` carries a `basis` note naming the geographic feature it follows.

## Method

- Projection: Lambert conformal conic, `+lat_0=50 +lon_0=15 +lat_1=40 +lat_2=60`, framed from Portugal's Atlantic coast to Armenia and from the Sahara's edge to the Barents Sea.
- Land is simplified to a 3 km tolerance. Islands under 1,000 km² that belong to no province become sea; enclosed waters under 1,000 km² become land.
- Land and sea are cut into areas from one network of coastlines, frame and authored lines, so every shared edge is exact. Each area is named by a seed point inside it.
- Every build is checked by script against the topology: every adjacent pair shares a border at least 15 km long, no other pair touches, and two coastal provinces share a sea at their border exactly when a fleet can move between them.

## Log

### 1 December 2026: base geometry

- Authored all land borders region by region: Britain, Scandinavia and the Baltic, Germany and the Low Countries, France and Iberia, Switzerland, Italy, Austria-Hungary, the Balkans, Anatolia and the Levant, Africa, and an "edge of play" line through Russia and the Middle East. Bases: rivers, ranges and approximate frontiers of about 1900.
- Authored sea boundaries as headland-to-headland lines (Strait of Dover, Otranto, Gibraltar, Sicily, Bonifacio, Messina) and open-water lines (Western Approaches, Celtic Sea shelf, Faroes line).
- Straits that lie inside one province were closed as land: the Sea of Marmara with the Bosporus and Dardanelles (inside Constantinople), and the Little Belt, Great Belt and Oresund (so the Skagerrak and Baltic don't meet; Denmark and Sweden share a border across the Oresund).
- The Pechora Sea, cut off from the Barents Sea by the frame, is drawn as part of the Barents Sea.
- Seed corrections found by the checks: Sevastopol's seed was in the Sea of Azov and Rumania's in Transylvania; both moved.
- Topology correction found by the checks: Serbia–Greece was missing from the reference adjacency and was added.

### 1 December 2026: realistic style

- Working zoom for tapping set to 5× (the board 390 pt wide × 5). At that zoom only Clyde, Liverpool, Naples and Apulia fell short of a 44-point circle.
- Two magnifying lenses, applied to the inputs before areas are cut so adjacency is untouched:
  - **West Britain**, centred 3.7°W 55.2°N, radius 470 km, centre ×2.05: Clyde and Liverpool.
  - **Southern Italy**, centred 15.8°E 40.4°N, radius 320 km, centre ×1.75: Naples and Apulia.
- Split coasts are strips up to 125 km deep along each named coast, divided between the two coasts by nearest coastline. Spain's Atlantic coast is split at 41°N: Galicia belongs to the north coast, the Gulf of Cadiz to the south coast.
- Clyde's border with Edinburgh moved slightly east in the Highlands (now on the Great Glen at about 4.2°W) to widen Clyde.

### 1 December 2026: geometric style

- **Area-equalizing cartogram.** A diffusion cartogram (Gastner and Newman's method, written for this project) resizes every province and sea toward the same area. Land outside play together weighs as much as four provinces, so it shrinks. Norway (×1.6), the Barents Sea (×1.4) and the Mid-Atlantic (×1.3) are weighted up, because their long, thin shapes need room to keep their borders. The warp is applied to the inputs before areas are cut, and a test checks that it never folds.
- **Transit-map snapping.** The shared border network is simplified and redrawn on a 5-point grid (at the working zoom) using only 0°, 45° and 90° segments. Each area is rebuilt from the snapped faces it overlaps most. The split coasts are cut before snapping and snapped with the network.
- **Working zoom 2.5×.** No-zoom tapping proved impossible for a map that keeps real contours. An equal-area board is roughly square (about 390 × 363 points at phone width), which leaves about 1,900 square points per province and a median tap circle of 27 points. At 2.5× every province clears 36 points, with a median of 68.
- **Strait of Gibraltar** is widened in the geometric style only, so it survives the coarse grid.
- **Sea boundaries through islands.** Sea lines that ended on Iceland, Ireland, Corsica, Sardinia or Crete now run through each island's interior and meet there, so they still divide the seas when the cartogram shrinks an island. The realistic map is unchanged, because those inland parts are clipped away.
- Small adjustments for the coarse grid: two Scottish sea-line ends moved inland; the Norwegian–Finnish frontier drawn slightly south of the real line (about 68.5°N) so Norway keeps its border with St Petersburg; the Irish Sea's northern boundary lands at Morecambe Bay.

### 1 December 2026: geometric revision and review fixes

- **No land outside play at sea (geometric only).** Every landmass with no province on it becomes sea: Ireland, Iceland, Corsica, Sardinia, the Balearics, Crete, Cyprus, Gotland and the smaller islands. Land outside play survives only where it reaches the edge of the board (Africa, Russia, the Middle East).
- **Plainer coasts (geometric only).** Before the cartogram, the coastline is closed by 8 km on real geography, which fills fjords and inlets narrower than 16 km. Border lines are extended 48 km past their free ends so they still cross the smoothed coast. The Gibraltar patch is carved after smoothing.
- **No stray fragments.** After snapping, any piece beyond an area's original count joins the neighbour it shares the longest border with, unless it alone carries a border the game needs. The board gets 400 km more sea above Norway. The cartogram weights are Norway ×1.6, Barents ×1.8, Mid-Atlantic and North Atlantic ×2.0, Norwegian Sea ×1.6 and Gulf of Bothnia ×1.6, so the edge-of-board seas keep enough width. With these settings no area gains a fragment.
- **Coast strips** in the geometric style are 40 points deep at the working zoom, so a fleet and its label fit.
- **Both styles.** Islands are measured after simplification, and small pieces of land cut off by border lines join a neighbour, so the realistic map has no holes (Shetland was one). Coast labels are placed first, and each province's label keeps clear of them.

### 1 December 2026: geometric board as a rectangle

- The cartogram now runs inside the board's own rectangle with walls that reflect the flow (mirrored ghost cells make the speed across each wall exactly zero), so the frame keeps its rectangle and the map fills it edge to edge. Before, it ran in padded space and the outline came out ragged.
- Each of the three passes takes only part of the remaining step (a third, a half, then the rest), so the low-weight land outside play isn't squeezed flat against a wall. A test checks that no grid cell folds.
- Land is warped with a margin beyond the frame and clipped afterwards, and the original land is restored in a strip along the edge after simplifying, so coasts that meet the edge stay on it.
- The Baltic is weighted ×1.5. Bornholm and Samsø are no longer assigned to Denmark, so they become sea in both styles.

### 1 December 2026: checked against the adjudicator gem

- `source/reference/classic.yaml` was compared with `adjudicator/data/maps/classic.yml` from the repository. Areas, supply centers, and army and fleet adjacency match exactly. The one difference was a name: the Gulf of Lyon is `gol` in the gem, and was `lyo` here. It is now `gol` throughout.
- A test, `test_reference_matches_gem`, keeps the two in step from now on.

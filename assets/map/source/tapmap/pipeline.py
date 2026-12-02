"""Builds each map style from the authored sources."""
from __future__ import annotations

from pathlib import Path

from dataclasses import replace

import shapely
import yaml
from shapely.geometry import Point, Polygon
from shapely.ops import unary_union

from . import geodata
from .build import (Board, build_board, extend_free_ends, load_area_specs, load_borders, load_land_patches,
                    smooth_land)
from .coasts import coast_areas
from .mapdata import load_reference
from .warp import AxisWarp, Lens, apply, cartogram

SOURCE = Path(__file__).resolve().parents[1]
BORDERS = SOURCE / "borders.yaml"
AREAS = SOURCE / "areas.yaml"
REFERENCE = SOURCE / "reference" / "classic.yaml"
MIN_FACE = 1.0e9  # m²: land faces smaller than 1,000 km² with no owner are dropped


def _sea_patches(key: str):
    raw = yaml.safe_load(AREAS.read_text()).get(key) or []
    return [geodata.to_board(Polygon(p["polygon"])) for p in raw]


def build_base(*, simplify_m: float = 3000, warps=(), stray_sea: str = "error", sea_patches=(),
               drop_unowned_islands: bool = False, smooth_m: float = 0, extend_lines: float = 0,
               frame=None) -> Board:
    """Cut the areas; any warps are applied to the inputs first, so topology is untouched."""
    land = unary_union([geodata.load_land("50m"), *load_land_patches(AREAS)])

    frame = frame if frame is not None else geodata.frame()
    borders = load_borders(BORDERS)
    if extend_lines:  # in real distances, matching the smoothing, before any warp
        borders = extend_free_ends(borders, extend_lines)
    specs = load_area_specs(AREAS)
    if smooth_m:  # on real geography, before any warp squeezes the seas
        land = smooth_land(land.intersection(frame.buffer(smooth_m * 4)), smooth_m)
    for patch in sea_patches:  # after smoothing, so a carved strait stays open
        land = land.difference(patch)
    if warps:
        # Warp land reaching past the frame; build_board clips it, so coasts meet the edge exactly.
        land = apply(land.intersection(frame.buffer(500_000)), warps).buffer(0)
        frame = shapely.set_precision(apply(frame, warps), 1.0)
        borders = [replace(b, line=apply(b.line, warps)) for b in borders]
        specs = {i: replace(s, seed=apply(s.seed, warps), islands=[apply(p, warps) for p in s.islands])
                 for i, s in specs.items()}
    return build_board(land, frame, borders, specs, simplify=simplify_m, min_face=MIN_FACE, stray_sea=stray_sea,
                       drop_unowned_islands=drop_unowned_islands)


def lenses(key: str = "lenses") -> list[Lens]:
    """Lenses from areas.yaml: centre in lon/lat, radius in km."""
    out = []
    for item in yaml.safe_load(AREAS.read_text()).get(key) or []:
        c = geodata.to_board(Point(item["center"]))
        out.append(Lens((c.x, c.y), item["radius_km"] * 1000, item["strength"]))
    return out


REALISTIC_ZOOM = 5  # working zoom: the board is 390 pt wide x 5 when players tap
REALISTIC_COAST_DEPTH = 125_000  # m: holds the 44 pt circle at 5x (about 108 km)


def _coast_clips(warps=()) -> dict:
    raw = yaml.safe_load(AREAS.read_text()).get("coasts") or {}
    return {cid: apply(geodata.to_board(Polygon(v["clip"])), warps) for cid, v in raw.items() if "clip" in v}


def add_coasts(board: Board, *, depth: float, mitre: bool, warps=()) -> Board:
    """Add the split-coast areas, with seas taken from the reference fleet adjacency."""
    ref = load_reference(REFERENCE)
    seas = {i: g for i, g in board.areas.items() if ref.areas[i].kind == "sea"}
    clips = _coast_clips(warps)
    areas = dict(board.areas)
    for prov in {a.province for a in ref.areas.values() if a.kind == "coast"}:
        spec = {c.id: sorted(s for s in ref.fleet_neighbours(c.id) if s in seas) for c in ref.coasts_of(prov)}
        areas.update(coast_areas(board.areas[prov], seas, spec, depth, mitre=mitre,
                                 clips={c: clips[c] for c in spec if c in clips}))
    return Board(areas=areas, neutral=board.neutral, frame=board.frame)


def build_realistic() -> Board:
    warps = lenses()
    return add_coasts(build_base(warps=warps), depth=REALISTIC_COAST_DEPTH, mitre=False, warps=warps)


OUT_DIR = SOURCE.parent
TITLE = "Map of Europe in 1901 with province abbreviations"
LABEL_PT, COAST_LABEL_PT = 12, 9


def _ppu(board, zoom: float) -> float:
    return zoom * 390 / (board.frame.bounds[2] - board.frame.bounds[0])


def write_outputs(style: str, board, anchors, zoom: float, out_dir=None) -> None:
    import json

    from .svg import VIEW_W, anchors_json, render_svg
    out_dir = out_dir or OUT_DIR
    ref = load_reference(REFERENCE)
    view_per_pt = VIEW_W / (zoom * 390)  # viewBox units per point at the working zoom
    svg = render_svg(board, ref, anchors, title=TITLE, style=style,
                     label_size=LABEL_PT * view_per_pt, coast_label_size=COAST_LABEL_PT * view_per_pt)
    (out_dir / f"classic-{style}.svg").write_text(svg)
    data = {"style": style, "working_zoom": zoom, **anchors_json(board, anchors)}
    (out_dir / f"classic-{style}.anchors.json").write_text(json.dumps(data, indent=1) + "\n")


def _report(style, board, zoom, target, floor, ids):
    from .measure import tap_report
    from .validate import check_adjacency, check_fleet_legibility, report_markdown
    ref = load_reference(REFERENCE)
    issues = check_adjacency(board, ref, 15_000) + check_fleet_legibility(board, ref)
    return report_markdown(f"{style} (working zoom {zoom}x, target {target} pt, floor {floor} pt)", issues,
                           tap_report(board.areas, _ppu(board, zoom), target, floor, ids))


def generate(style: str = "all") -> None:
    from .anchors import compute_anchors
    ref = load_reference(REFERENCE)
    sections = ["# Validation report", "", "Generated by `python -m tapmap generate`. Tap circles are the "
                "largest circle inside each area, in points, at the style's working zoom.", ""]
    builds = []
    if style in ("realistic", "all"):
        ids = [a.id for a in ref.areas.values() if a.kind != "impassable"]
        builds.append(("realistic", build_realistic(), REALISTIC_ZOOM, 44, 44, ids))
    if style in ("geometric", "all"):
        ids = [a.id for a in ref.provinces()]
        builds.append(("geometric", build_geometric(), GEOMETRIC_ZOOM, 44, 36, ids))
    for name, board, zoom, target, floor, ids in builds:
        anchors = compute_anchors(board, ref, pt_per_unit=_ppu(board, zoom), label_pt=LABEL_PT,
                                  coast_label_pt=COAST_LABEL_PT, overrides={})
        write_outputs(name, board, anchors, zoom)
        from .anchors import anchor_failures
        fails = anchor_failures(board, ref, anchors, _ppu(board, zoom), label_pt=LABEL_PT, coast_label_pt=COAST_LABEL_PT)
        sections.append(_report(name, board, zoom, target, floor, ids)
                        + f"\nAnchor placements that don't fit: {len(fails)}\n\n" + "".join(f"- {f}\n" for f in fails))
    if style == "all":
        (OUT_DIR / "validation-report.md").write_text("\n".join(sections))


GEOMETRIC_ZOOM = 2.5  # the lowest zoom where every province clears the 36 pt floor
GEOMETRIC_GRID_PT = 5  # snapping grid, in points at the working zoom
GEOMETRIC_COAST_PT = 40  # coast strip depth, in points at the working zoom
GEOMETRIC_SMOOTH_M = 8_000  # m, on real geography: inlets and fjords narrower than 16 km are filled
GEOMETRIC_SIMPLIFY_PT = 3  # coastline simplification before snapping
GEOMETRIC_FRAME_TOP_M = 400_000  # extra sea above Norway, so the Barents Sea isn't pinched
GEOMETRIC_OUTSIDE_DENSITY = 1.0  # space beyond the frame gives way to the board
NEUTRAL_WEIGHT = 4.0  # all land outside play together weighs as much as four provinces
# Areas drawn larger than the rest because a long, thin shape needs room to keep its borders.
GEOMETRIC_WEIGHTS = {"nwy": 1.6, "bar": 1.8, "mao": 2.0, "nao": 2.0, "nwg": 1.6, "bot": 1.6, "bal": 1.5}


def geometric_frame():
    from shapely.geometry import box
    x0, y0, x1, y1 = geodata.FRAME_BOUNDS
    return box(x0, y0, x1, y1 + GEOMETRIC_FRAME_TOP_M)


def geometric_warps():
    """Area-equalizing cartogram: every province and sea gets the same size."""
    base = build_base(drop_unowned_islands=True, frame=geometric_frame())
    ref = load_reference(REFERENCE)
    areas = {k: g for k, g in base.areas.items()}
    weights = {k: GEOMETRIC_WEIGHTS.get(k, 0.5 if ref.areas[k].kind == "impassable" else 1.0) for k in areas}
    if not base.neutral.is_empty:
        areas["_neutral"] = base.neutral
        weights["_neutral"] = NEUTRAL_WEIGHT
    return cartogram(areas, weights, base.frame, n=256, passes=3, pad=0)  # the board stays a rectangle


def build_geometric() -> Board:
    from .octilinear import snap_network
    warps = geometric_warps()
    fx0, _, fx1, _ = apply(geometric_frame(), warps).bounds
    pt = (fx1 - fx0) / (390 * GEOMETRIC_ZOOM)  # board units per point at the working zoom
    board = build_base(simplify_m=GEOMETRIC_SIMPLIFY_PT * pt, warps=warps, stray_sea="merge",
                       sea_patches=_sea_patches("geometric_sea_patches"), drop_unowned_islands=True,
                       smooth_m=GEOMETRIC_SMOOTH_M, extend_lines=6 * GEOMETRIC_SMOOTH_M,
                       frame=geometric_frame())
    board = add_coasts(board, depth=GEOMETRIC_COAST_PT * pt, mitre=False, warps=warps)
    ref = load_reference(REFERENCE)
    coasts = {a.id: a.province for a in ref.areas.values() if a.kind == "coast"}
    from .validate import _expected_pairs
    return snap_network(board, GEOMETRIC_GRID_PT * pt, subareas=coasts, required=_expected_pairs(ref))

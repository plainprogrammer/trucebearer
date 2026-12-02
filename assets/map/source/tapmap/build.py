"""Cut land and sea into named areas using authored border lines and seed points."""
from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Literal

import shapely
import yaml
from shapely.geometry import LineString, MultiPolygon, Point, Polygon
from shapely.ops import polygonize, unary_union

from .geodata import to_board

GRID = 1.0  # metres; everything is snapped to this grid so topology is exact


class BuildError(Exception):
    pass


@dataclass(frozen=True)
class Border:
    kind: Literal["land", "sea"]
    line: LineString
    basis: str
    id: str


@dataclass(frozen=True)
class AreaSpec:
    id: str
    seed: Point
    islands: list[Point] = field(default_factory=list)


@dataclass
class Board:
    areas: dict[str, Polygon | MultiPolygon]
    neutral: Polygon | MultiPolygon
    frame: Polygon


def load_borders(path: Path, *, project: bool = True) -> list[Border]:
    """Border lines in lon/lat: a YAML list of {id, kind, basis, line}, or GeoJSON."""
    path = Path(path)
    if path.suffix in (".yaml", ".yml"):
        items = [(d["id"], d["kind"], d.get("basis", ""), d["line"]) for d in yaml.safe_load(path.read_text())]
    else:
        items = [(f["properties"]["id"], f["properties"]["kind"], f["properties"].get("basis", ""),
                  f["geometry"]["coordinates"]) for f in json.loads(path.read_text())["features"]]
    out = []
    for bid, kind, basis, coords in items:
        line = LineString(coords)
        out.append(Border(kind, to_board(line) if project else line, basis, bid))
    return out


def load_land_patches(path: Path):
    """Polygons (lon/lat) added to land, e.g. to close straits that lie inside one province."""
    raw = yaml.safe_load(Path(path).read_text()).get("land_patches") or []
    return [to_board(Polygon(p["polygon"])) for p in raw]


def load_area_specs(path: Path, *, project: bool = True) -> dict[str, AreaSpec]:
    raw = yaml.safe_load(Path(path).read_text())["areas"]
    pt = (lambda xy: to_board(Point(xy))) if project else (lambda xy: Point(xy))
    return {
        i: AreaSpec(i, pt(v["seed"]), [pt(xy) for xy in v.get("islands", [])])
        for i, v in raw.items()
    }


def _snap(g, grid=GRID):
    return shapely.set_precision(g, grid) if grid else g


def _faces(land, frame, borders, margin):
    """Cut land and sea from ONE noded network so their shared coast edges match exactly.

    Each line is clipped to its own region grown by `margin`, so it still crosses
    the coast (and is noded there) but cannot cut across water (or land) beyond it.
    The few-metre overshoots are dangles, which polygonize ignores.
    Returns (land faces, sea faces).
    """
    sea = frame.difference(land)
    clip = {"land": land.buffer(margin), "sea": sea.buffer(margin)}
    lines = [b.line.intersection(clip[b.kind]) for b in borders]
    net = unary_union([land.boundary, frame.boundary, *lines])
    land_faces, sea_faces = [], []
    for f in polygonize(net):
        p = f.representative_point()
        if not frame.contains(p):
            continue
        (land_faces if land.contains(p) else sea_faces).append(f)
    return land_faces, sea_faces


def build_board(land, frame, borders, specs, *, simplify: float, min_face: float,
                grid: float = GRID, stray_sea: str = "error", drop_unowned_islands: bool = False,
                extend_lines: float = 0) -> Board:
    """stray_sea: "error" raises on a sea face with no seed; "merge" joins it to the
    seeded sea it shares the longest border with (used after a cartogram warp).
    drop_unowned_islands: every landmass holding no seed or island point becomes sea.
    extend_lines: lengthen every border line past both ends by this much (for smoothed coasts)."""
    if extend_lines:
        borders = extend_free_ends(borders, extend_lines)
    land = land.intersection(frame)
    if simplify:  # first, so island sizes below are measured as drawn
        # Simplifying can cut the corner where a coast meets the edge and open a channel
        # of sea along it, so the original land is put back in a strip along the edge.
        band = frame.difference(frame.buffer(-simplify, join_style="mitre"))
        land = unary_union([land.simplify(simplify, preserve_topology=True).buffer(0),
                            land.intersection(band)]).intersection(frame).buffer(0)
    keep = [s.seed for s in specs.values()] + [p for s in specs.values() for p in s.islands]
    parts = [g for g in getattr(land, "geoms", [land])
             if any(g.contains(p) for p in keep) or (g.area >= min_face and not drop_unowned_islands)]
    # Small unowned islands become sea; small enclosed waters become land.
    parts = [Polygon(g.exterior, [r for r in g.interiors if Polygon(r).area >= min_face]) for g in parts]
    land = unary_union(parts) if parts else Polygon()
    land = _snap(land.buffer(0), grid)
    land_faces, sea_faces = _faces(land, frame, borders, margin=2 * (grid or 1e-6))

    parts: dict[str, list] = {}
    placed: set[str] = set()
    neutral, strays, slivers = [], [], []
    for is_sea, faces in ((False, land_faces), (True, sea_faces)):
        for face in faces:
            seeds = [s.id for s in specs.values() if face.contains(s.seed)]
            if len(seeds) > 1:
                raise BuildError(f"seeds {sorted(seeds)} fall in one face")
            if seeds:
                parts.setdefault(seeds[0], []).append(face)
                placed.add(seeds[0])
                continue
            # An island point claims only faces of its own area's kind (land or sea).
            owners = [s.id for s in specs.values()
                      if land.contains(s.seed) != is_sea and any(face.contains(p) for p in s.islands)]
            if owners:
                parts.setdefault(owners[0], []).append(face)
            elif is_sea and stray_sea == "merge":
                strays.append(face)
            elif is_sea:
                raise BuildError(f"unseeded sea face at {face.representative_point().wkt}")
            elif face.area >= min_face:
                neutral.append(face)
            else:
                slivers.append(face)  # cut off by border lines: joins a neighbour below
    missing = sorted(set(specs) - placed)
    if missing:
        raise BuildError(f"seeds in no face: {missing}")
    for face in strays:
        seas = [i for i in parts if any(f in sea_faces for f in parts[i])]
        shared = {i: unary_union(parts[i]).boundary.intersection(face.boundary).length for i in seas}
        best = max(shared, key=shared.get) if shared and max(shared.values()) > 0 else None
        (parts[best] if best else neutral).append(face)
    if drop_unowned_islands:
        # Unplayable land that doesn't reach the edge of the board (an island, or a piece
        # cut off one) becomes sea; continental land outside play (Africa, Russia) reaches it.
        for face in list(neutral):
            if face.boundary.intersection(frame.boundary).length == 0:
                neutral.remove(face)
                strays.append(face)
        seas = [i for i in parts if any(f in sea_faces for f in parts[i])]
        for face in strays:
            shared = {i: unary_union(parts[i]).boundary.intersection(face.boundary).length for i in parts}
            at_sea = {i: v for i, v in shared.items() if i in seas and v > 0}
            pool = at_sea or {i: v for i, v in shared.items() if v > 0}
            if pool:
                parts[max(pool, key=pool.get)].append(face)
        strays = []
    for face in slivers:
        shared = {i: unary_union(fs).boundary.intersection(face.boundary).length for i, fs in parts.items()}
        best = max(shared, key=shared.get) if shared and max(shared.values()) > 0 else None
        (parts[best] if best else neutral).append(face)
    areas = {i: unary_union(fs) for i, fs in parts.items()}
    return Board(areas=areas, neutral=unary_union(neutral) if neutral else Polygon(), frame=frame)


def extend_free_ends(borders, d: float):
    """Lengthen every border line past its free ends (ends no other line shares)."""
    ends = [c for b in borders for c in (b.line.coords[0], b.line.coords[-1])]
    free = {c for c in ends if ends.count(c) == 1}
    return [Border(b.kind, _extend(b.line, d, b.line.coords[0] in free, b.line.coords[-1] in free), b.basis, b.id)
            for b in borders]


def _extend(line: LineString, d: float, start: bool = True, end: bool = True) -> LineString:
    """Lengthen a line past its free ends; junction ends (shared with other lines) stay put."""
    cs = list(line.coords)

    def out(a, b):
        dx, dy = a[0] - b[0], a[1] - b[1]
        n = (dx * dx + dy * dy) ** 0.5 or 1.0
        return (a[0] + dx / n * d, a[1] + dy / n * d)

    head = [out(cs[0], cs[1])] if start else []
    tail = [out(cs[-1], cs[-2])] if end else []
    return LineString([*head, *cs, *tail])


def smooth_land(land, radius: float):
    """Morphological close by `radius`: fills inlets, fjords and channels narrower than 2r.

    Only a close: an open would also cut necks of land (Corinth, Perekop) and drop
    whole peninsulas.
    """
    if not radius:
        return land
    return land.buffer(radius, quad_segs=4).buffer(-radius, quad_segs=4).buffer(0)

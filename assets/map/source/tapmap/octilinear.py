"""Transit-map treatment: every border redrawn on a grid at 0, 45 or 90 degrees.

The shared boundary network is snapped arc by arc, so neighbours keep identical
borders, then the faces are rebuilt and given back their names by overlap.
"""
from __future__ import annotations

from shapely.geometry import LineString, MultiLineString, Point, Polygon
from shapely.ops import linemerge, polygonize, unary_union

from .build import Board


class SnapError(Exception):
    pass


def _snap_pt(p, grid, origin):
    ox, oy = origin
    return (round((p[0] - ox) / grid) * grid + ox, round((p[1] - oy) / grid) * grid + oy)


def _legs(a, b, original: LineString):
    """Replace a grid segment by at most two octilinear legs, bending toward the original arc."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    if dx == 0 or dy == 0 or abs(dx) == abs(dy):
        return [b]
    d = min(abs(dx), abs(dy))
    sx, sy = (1 if dx > 0 else -1), (1 if dy > 0 else -1)
    diag_first = (a[0] + sx * d, a[1] + sy * d)
    straight_first = (b[0] - sx * d, b[1] - sy * d)
    c = min((diag_first, straight_first), key=lambda q: original.distance(Point(q)))
    return [c, b]


def _collinear(a, b, c):
    return abs((b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])) < 1e-9


def snap_arc(line: LineString, grid: float, origin=(0.0, 0.0)) -> list[tuple[float, float]]:
    simple = line.simplify(grid * 0.6, preserve_topology=False)
    pts = []
    for p in simple.coords:
        q = _snap_pt(p, grid, origin)
        if not pts or q != pts[-1]:
            pts.append(q)
    if len(pts) < 2:
        return pts
    out = [pts[0]]
    for a, b in zip(pts, pts[1:]):
        out += _legs(a, b, line)
    merged = [out[0]]
    for p in out[1:]:
        if p == merged[-1]:
            continue
        if len(merged) >= 2 and _collinear(merged[-2], merged[-1], p):
            merged[-1] = p
        else:
            merged.append(p)
    return merged


def snap_network(board: Board, grid: float, subareas: dict[str, str] | None = None,
                 required: set | None = None) -> Board:
    """subareas maps a sub-area id (a split coast) to its parent; it is snapped with the
    network and rebuilt from the parent's faces that lie mostly inside it."""
    subareas = subareas or {}
    origin = (board.frame.bounds[0], board.frame.bounds[1])
    parts = [g.boundary for g in board.areas.values()]
    if not board.neutral.is_empty:
        parts.append(board.neutral.boundary)
    parts.append(board.frame.boundary)
    net = unary_union(parts)
    merged = linemerge(net)
    arcs = list(getattr(merged, "geoms", [merged]))
    snapped = []
    for arc in arcs:
        coords = snap_arc(arc, grid, origin)
        if len(coords) >= 2:
            snapped.append(LineString(coords))
    faces = list(polygonize(unary_union(MultiLineString(snapped))))
    labelled: dict[str, list] = {}
    neutral = []
    sources = [(k, g) for k, g in board.areas.items() if k not in subareas]
    subs = {k: board.areas[k] for k in subareas}
    for f in faces:
        if f.area < 1e-9 * board.frame.area:
            continue
        best, best_a = None, 0.0
        for k, g in sources:
            a = f.intersection(g).area
            if a > best_a:
                best, best_a = k, a
        na = f.intersection(board.neutral).area if not board.neutral.is_empty else 0.0
        if na > best_a:
            neutral.append(f)
        elif best is not None:
            labelled.setdefault(best, []).append(f)
            for k, g in subs.items():
                if subareas[k] == best and f.intersection(g).area > 0.5 * f.area:
                    labelled.setdefault(k, []).append(f)
    missing = sorted(set(board.areas) - set(labelled))
    if missing:
        raise SnapError(f"areas lost by snapping: {missing}")
    labelled, neutral = _absorb_fragments(board, labelled, neutral, subareas, required=required or set())
    frame = unary_union(faces)
    return Board(areas={k: unary_union(v) for k, v in labelled.items()},
                 neutral=unary_union(neutral) if neutral else Polygon(),
                 frame=frame.envelope if frame.geom_type != "Polygon" else Polygon(frame.exterior))


def _pieces(g):
    return [p for p in getattr(g, "geoms", [g]) if not p.is_empty]


def _absorb_fragments(board, labelled, neutral, subareas, required=frozenset()):
    """Snapping can pinch an area into extra pieces (a lake inside a province, an islet
    at sea). Keep as many pieces as the area had before snapping, largest first, and hand
    each extra piece to the neighbour it shares the longest border with."""
    merged = {k: unary_union(v) for k, v in labelled.items()}
    merged["_neutral"] = unary_union(neutral) if neutral else Polygon()
    before = {k: len(_pieces(g)) for k, g in board.areas.items()}
    before["_neutral"] = len(_pieces(board.neutral)) if not board.neutral.is_empty else 0
    for k in sorted(merged):
        pieces = sorted(_pieces(merged[k]), key=lambda p: -p.area)
        n_keep = max(before.get(k, 1), 1 if k != "_neutral" else 0)
        keep, extra = pieces[:n_keep], pieces[n_keep:]
        if not extra:
            continue
        # A piece that alone carries a border the game needs is not a stray: keep it.
        kept = unary_union(keep) if keep else Polygon()
        needed = {o for pair in required if k in pair for o in pair if o != k}
        for frag in list(extra):
            if any(o in merged and frag.touches(merged[o]) and not kept.touches(merged[o]) for o in needed):
                keep.append(frag)
                extra.remove(frag)
        if not extra:
            continue
        merged[k] = unary_union(keep) if keep else Polygon()
        if k in subareas:
            continue  # a coast's stray piece simply stays part of its province
        for frag in extra:
            shared = {o: g.boundary.intersection(frag.boundary).length for o, g in merged.items()
                      if o != k and o not in subareas and not g.is_empty}
            best = max(shared, key=shared.get) if shared else None
            if best and shared[best] > 0:
                merged[best] = unary_union([merged[best], frag])
    neutral_g = merged.pop("_neutral")
    return {k: [g] for k, g in merged.items()}, ([neutral_g] if not neutral_g.is_empty else [])

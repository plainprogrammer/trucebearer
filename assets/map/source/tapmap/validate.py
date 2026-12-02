"""Checks that the drawn areas express exactly the game's adjacency."""
from __future__ import annotations

from dataclasses import dataclass
from itertools import combinations

from shapely.strtree import STRtree

from .measure import TapRow


@dataclass(frozen=True)
class Issue:
    kind: str
    ids: tuple[str, ...]
    detail: str


def _linear_length(g) -> float:
    return sum(p.length for p in getattr(g, "geoms", [g]) if p.geom_type in ("LineString", "LinearRing", "MultiLineString"))


def geometric_pairs(areas, min_shared: float):
    """(shared-border pairs, point-contact pairs, too-short pairs)."""
    ids = list(areas)
    geoms = [areas[i] for i in ids]
    tree = STRtree(geoms)
    shared, points, short = set(), set(), set()
    for a_idx, b_idx in zip(*tree.query(geoms, predicate="intersects")):
        if a_idx >= b_idx:
            continue
        a, b = ids[a_idx], ids[b_idx]
        inter = areas[a].boundary.intersection(areas[b].boundary)
        length = _linear_length(inter)
        pair = frozenset((a, b))
        if length >= min_shared:
            shared.add(pair)
        elif length > 0:
            short.add(pair)
        elif not inter.is_empty:
            points.add(pair)
    return shared, points, short


def _expected_pairs(ref) -> set[frozenset]:
    out = set()
    for p in ref.army_adj | ref.fleet_adj:
        a, b = (ref.province_of(x) for x in p)
        if a != b:
            out.add(frozenset((a, b)))
    return out


def check_adjacency(board, ref, min_shared: float) -> list[Issue]:
    drawn = {i: g for i, g in board.areas.items()
             if i in ref.areas and ref.areas[i].kind in ("land", "sea")}
    shared, points, short = geometric_pairs(drawn, min_shared)
    expected = _expected_pairs(ref)
    issues = []
    for p in sorted(expected - shared - short, key=sorted):
        issues.append(Issue("missing", tuple(sorted(p)), "adjacent in the game but no shared border"))
    for p in sorted(shared - expected, key=sorted):
        issues.append(Issue("extra", tuple(sorted(p)), "shared border but not adjacent in the game"))
    for p in sorted(short, key=sorted):
        kind = "short" if p in expected else "extra"
        issues.append(Issue(kind, tuple(sorted(p)), f"border shorter than {min_shared}"))
    for p in sorted(points - expected, key=sorted):
        issues.append(Issue("point_contact", tuple(sorted(p)), "touch at a point"))
    for p in sorted(points & expected, key=sorted):
        issues.append(Issue("missing", tuple(sorted(p)), "touch only at a point"))
    return issues


def check_fleet_legibility(board, ref, tol: float = 10.0) -> list[Issue]:
    seas = {i: g for i, g in board.areas.items() if i in ref.areas and ref.areas[i].kind == "sea"}
    land = {i: g for i, g in board.areas.items() if i in ref.areas and ref.areas[i].kind == "land"}
    coastal = {i for i, g in land.items() if any(g.distance(s) <= tol for s in seas.values())}
    fleet_prov = {frozenset(ref.province_of(x) for x in p) for p in ref.fleet_adj}
    issues = []
    for a, b in combinations(sorted(coastal), 2):
        border = land[a].boundary.intersection(land[b].boundary)
        if _linear_length(border) == 0:
            continue
        reaches = [s for s, g in seas.items()
                   if g.distance(border) <= tol and g.distance(land[a]) <= tol and g.distance(land[b]) <= tol]
        expected = frozenset((a, b)) in fleet_prov
        if expected and not reaches:
            issues.append(Issue("fleet_legibility", (a, b), "fleet-adjacent but their border reaches no shared sea"))
        elif reaches and not expected:
            issues.append(Issue("fleet_legibility", (a, b), f"army-only but their border reaches {reaches}"))
    return issues


def report_markdown(style: str, issues: list[Issue], taps: list[TapRow]) -> str:
    lines = [f"## {style}", "", f"Adjacency and legibility issues: {len(issues)}", ""]
    lines += [f"- {i.kind}: {', '.join(i.ids)} ({i.detail})" for i in issues]
    lines += ["", "| Area | Tap circle (pt) | Status |", "|---|---|---|"]
    lines += [f"| {t.id} | {t.diameter_pt} | {t.status} |" for t in sorted(taps, key=lambda t: t.diameter_pt)]
    return "\n".join(lines) + "\n"

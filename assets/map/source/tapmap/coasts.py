"""Split-coast areas: the part of a province a fleet occupies on each named coast."""
from __future__ import annotations

from shapely.ops import linemerge, unary_union


def _lines_only(g):
    parts = [p for p in getattr(g, "geoms", [g]) if p.geom_type in ("LineString", "MultiLineString")]
    if not parts:
        return g.__class__()
    merged = unary_union(parts)
    return linemerge(merged) if merged.geom_type == "MultiLineString" else merged


def _coastline(province, seas, sea_ids, clip):
    # Areas come from one noded network, so shared coast edges are exact.
    line = _lines_only(unary_union([province.boundary.intersection(seas[s].boundary) for s in sea_ids]))
    if clip is not None:
        line = _lines_only(line.intersection(clip))
    return line


def _nearest_partition(lines: dict, depth: float, steps: int = 24):
    """Region nearer to each coastline than to the others, out to `depth`.

    A point with d_i <= r < d_j for some ring radius r lies in buffer(L_i, r) minus
    buffer(L_j, r); unioning those rings gives disjoint regions, exact to depth/steps.
    """
    out = {}
    for cid, line in lines.items():
        rings = []
        for k in range(1, steps + 1):
            r = depth * k / steps
            others = unary_union([l.buffer(r) for c, l in lines.items() if c != cid])
            rings.append(line.buffer(r).difference(others))
        out[cid] = unary_union(rings)
    return out


def coast_areas(province, seas, spec: dict[str, list[str]], depth: float, *, mitre: bool,
                clips: dict | None = None) -> dict:
    """Each coast = province ∩ buffer(its coastline, depth), coasts kept disjoint.

    Round buffers split overlaps by nearest coastline; mitre buffers (octilinear
    maps) keep edges at 45° multiples and resolve overlaps in id order.
    """
    clips = clips or {}
    lines = {cid: _coastline(province, seas, sea_ids, clips.get(cid)) for cid, sea_ids in spec.items()}
    style = dict(join_style="mitre", cap_style="flat", mitre_limit=10) if mitre else dict(join_style="round")
    out = {}
    if mitre:
        taken = None
        for cid in sorted(lines):
            g = province.intersection(lines[cid].buffer(depth, **style))
            if taken is not None:
                g = g.difference(taken)
            out[cid] = g
            taken = g if taken is None else taken.union(g)
    else:
        part = _nearest_partition(lines, depth) if len(lines) > 1 else {c: province for c in lines}
        for cid, line in lines.items():
            out[cid] = province.intersection(line.buffer(depth, **style)).intersection(part[cid])
    return out

"""Where labels, units and supply-center markers sit in each area."""
from __future__ import annotations

import math
from dataclasses import dataclass

import numpy as np
from shapely.geometry import MultiPolygon, Point, box
from shapely.prepared import prep

from .measure import inscribed

UNIT_PT = 20
SC_PT = 12
GAP_PT = 2
CHAR_EM = 0.6  # Plex Mono advance width
CAP_EM = 0.75


@dataclass(frozen=True)
class Anchor:
    label: tuple[float, float]
    unit: tuple[float, float] | None = None
    sc: tuple[float, float] | None = None


def label_box(pt, label_pt: float, ppu: float, chars: int = 3):
    w = chars * CHAR_EM * label_pt / ppu
    h = CAP_EM * label_pt / ppu
    x, y = pt
    return box(x - w / 2, y - h / 2, x + w / 2, y + h / 2)


def circle(pt, diameter_pt: float, ppu: float):
    return Point(pt).buffer(diameter_pt / 2 / ppu, 24)


def _main_part(poly):
    return max(poly.geoms, key=lambda g: g.area) if isinstance(poly, MultiPolygon) else poly


def _candidates(poly, spacing):
    minx, miny, maxx, maxy = poly.bounds
    spacing = max(spacing, math.sqrt(poly.area / 4000))
    xs = np.arange(minx + spacing / 2, maxx, spacing)
    ys = np.arange(miny + spacing / 2, maxy, spacing)
    pp = prep(poly)
    pts = [(x, y) for x in xs for y in ys if pp.contains(Point(x, y))]
    edge = poly.boundary
    return sorted(pts, key=lambda p: -edge.distance(Point(p)))


def _place(poly, shape_at, avoid, near, candidates, cap):
    """Best candidate whose shape fits inside poly and clears `avoid`."""
    pp = prep(poly)
    best, best_score = None, -math.inf
    for p in candidates:
        g = shape_at(p)
        if not pp.contains(g) or any(g.intersects(a) for a in avoid):
            continue
        clearance = min(poly.boundary.distance(g), cap)
        score = clearance - 0.05 * (math.dist(p, near) if near else 0)
        if score > best_score:
            best, best_score = p, score
    return best


def compute_anchors(board, ref, *, pt_per_unit: float, label_pt: float, overrides: dict,
                    coast_label_pt: float = 9) -> dict[str, Anchor]:
    ppu = pt_per_unit
    gap = GAP_PT / ppu
    out = {}
    coast_boxes: dict[str, list] = {}
    # Coasts first, so each province can keep its own label clear of its coast labels.
    for a in sorted(ref.areas.values(), key=lambda a: (a.kind != "coast", a.id)):
        if a.kind == "impassable" or a.id not in board.areas:
            continue
        poly = _main_part(board.areas[a.id])
        ov = overrides.get(a.id, {})
        lpt, chars = (coast_label_pt, 2) if a.kind == "coast" else (label_pt, 3)
        cands = _candidates(poly, CAP_EM * lpt / ppu / 2)
        centre, _ = inscribed(poly)
        cap = 8 / ppu

        unit = ov.get("unit")
        if unit is None:
            c = (centre.x, centre.y)
            unit = c if poly.contains(circle(c, UNIT_PT, ppu)) else \
                _place(poly, lambda p: circle(p, UNIT_PT, ppu), [], None, cands, cap) or c
        unit_g = circle(unit, UNIT_PT, ppu).buffer(gap)

        avoid = [unit_g, *coast_boxes.get(a.id, [])]
        label = ov.get("label") or _place(
            poly, lambda p: label_box(p, lpt, ppu, chars), avoid, unit, cands, cap) or (centre.x, centre.y)
        if a.kind == "coast":
            coast_boxes.setdefault(a.province, []).append(label_box(label, lpt, ppu, chars).buffer(gap))

        sc = None
        if a.supply_center:
            sc = ov.get("sc") or _place(
                poly, lambda p: circle(p, SC_PT, ppu),
                [unit_g, label_box(label, lpt, ppu, chars).buffer(gap)], unit, cands, cap) or unit
        out[a.id] = Anchor(label=tuple(label), unit=tuple(unit), sc=tuple(sc) if sc else None)
    return out


def anchor_failures(board, ref, anchors, ppu: float, *, label_pt: float = 12, coast_label_pt: float = 9) -> list[str]:
    """Every placement that doesn't fit, in words, for the validation report."""
    out = []
    for a in ref.areas.values():
        if a.id not in anchors:
            continue
        poly = board.areas[a.id]
        an = anchors[a.id]
        coast = a.kind == "coast"
        lb = label_box(an.label, coast_label_pt if coast else label_pt, ppu, 2 if coast else 3)
        uc = circle(an.unit, UNIT_PT, ppu)
        if not poly.contains(lb):
            out.append(f"{a.id}: label does not fit inside the area")
        if not poly.contains(uc):
            out.append(f"{a.id}: unit does not fit inside the area")
        if lb.intersects(uc):
            out.append(f"{a.id}: label overlaps the unit")
        if an.sc:
            sc = circle(an.sc, SC_PT, ppu)
            if not poly.contains(sc) or sc.intersects(uc) or sc.intersects(lb):
                out.append(f"{a.id}: supply-center marker does not fit clear of the unit and label")
        if coast and lb.intersects(label_box(anchors[a.province].label, label_pt, ppu)):
            out.append(f"{a.id}: label overlaps the {a.province.upper()} label")
    return out

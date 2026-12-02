"""Tap-target measurement: the largest circle that fits inside each area."""
from __future__ import annotations

from dataclasses import dataclass
from typing import Iterable, Literal

from shapely.geometry import MultiPolygon, Point
from shapely.ops import polylabel


def _largest(poly):
    if isinstance(poly, MultiPolygon):
        return max(poly.geoms, key=lambda g: g.area)
    return poly


def inscribed(poly) -> tuple[Point, float]:
    part = _largest(poly)
    minx, miny, maxx, maxy = part.bounds
    centre = polylabel(part, tolerance=max(maxx - minx, maxy - miny) * 0.001)
    return centre, 2 * part.exterior.distance(centre) if not part.interiors else 2 * part.boundary.distance(centre)


@dataclass(frozen=True)
class TapRow:
    id: str
    diameter_pt: float
    status: Literal["ok", "below_target", "below_floor"]


def tap_report(areas, pt_per_unit: float, target: float, floor: float, ids: Iterable[str]) -> list[TapRow]:
    rows = []
    for i in ids:
        d = inscribed(areas[i])[1] * pt_per_unit
        status = "ok" if d >= target else ("below_target" if d >= floor else "below_floor")
        rows.append(TapRow(i, round(d, 1), status))
    return rows

"""Game data: areas, supply centers and adjacency for one map.

Stands in for the adjudicator gem's classic map file until that file is
reconciled (plan Task 12). Only topology lives here; nothing about drawing.
"""
from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import Literal

import yaml

AreaKind = Literal["land", "sea", "coast", "impassable"]
KINDS = ("land", "sea", "coast", "impassable")


@dataclass(frozen=True)
class Area:
    id: str
    abbr: str
    kind: AreaKind
    province: str | None = None
    supply_center: bool = False


@dataclass(frozen=True)
class MapData:
    areas: dict[str, Area]
    army_adj: frozenset[frozenset[str]]
    fleet_adj: frozenset[frozenset[str]]

    def provinces(self) -> list[Area]:
        return [a for a in self.areas.values() if a.kind in ("land", "sea")]

    def coasts_of(self, province_id: str) -> list[Area]:
        return [a for a in self.areas.values() if a.kind == "coast" and a.province == province_id]

    def adjacent(self, a: str, b: str, by: Literal["army", "fleet"]) -> bool:
        pairs = self.army_adj if by == "army" else self.fleet_adj
        return frozenset((a, b)) in pairs

    def fleet_neighbours(self, area_id: str) -> set[str]:
        return {x for p in self.fleet_adj if area_id in p for x in p if x != area_id}

    def province_of(self, area_id: str) -> str:
        area = self.areas[area_id]
        return area.province if area.kind == "coast" else area.id


def load_reference(path: Path) -> MapData:
    raw = yaml.safe_load(Path(path).read_text())
    areas: dict[str, Area] = {}
    for item in raw["areas"]:
        if item["kind"] not in KINDS:
            raise ValueError(f"unknown kind {item['kind']!r} for {item['id']}")
        areas[item["id"]] = Area(
            id=item["id"], abbr=item["abbr"], kind=item["kind"],
            province=item.get("province"), supply_center=bool(item.get("sc", False)),
        )

    def pairs(key: str) -> frozenset[frozenset[str]]:
        out = set()
        for a, b in raw.get(key) or []:
            for x in (a, b):
                if x not in areas:
                    raise ValueError(f"{key} pair refers to unknown area {x!r}")
            out.add(frozenset((a, b)))
        return frozenset(out)

    return MapData(areas=areas, army_adj=pairs("army"), fleet_adj=pairs("fleet"))


def load_gem(path: Path) -> MapData:
    """The adjudicator gem's classic map file, in the same model.

    The gem writes a coast as "bul/ec"; the maps use "bul-ec", because a slash is
    awkward in an SVG id and a CSS selector.
    """
    raw = yaml.safe_load(Path(path).read_text())
    cid = lambda s: s.replace("/", "-")
    areas: dict[str, Area] = {}
    for p in raw["provinces"]:
        kind = "sea" if p["type"] == "sea" else "land"
        areas[p["id"]] = Area(p["id"], p["id"].upper(), kind, None, bool(p.get("supply_center", False)))
        for c in p.get("coasts") or []:
            areas[f"{p['id']}-{c}"] = Area(f"{p['id']}-{c}", c, "coast", p["id"], False)

    def pairs(key):
        return frozenset(frozenset((cid(a), cid(b))) for a, bs in raw[key].items() for b in bs)

    return MapData(areas=areas, army_adj=pairs("armies"), fleet_adj=pairs("fleets"))

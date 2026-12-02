import os
from pathlib import Path

import pytest
from tapmap.mapdata import load_reference
from conftest import SOURCE


def test_counts(ref):
    assert len(ref.provinces()) == 75
    assert sum(a.kind == "land" for a in ref.provinces()) == 56
    assert sum(a.kind == "sea" for a in ref.provinces()) == 19
    assert sum(a.supply_center for a in ref.areas.values()) == 34
    assert len([a for a in ref.areas.values() if a.kind != "impassable"]) == 81


def test_adjacency_is_symmetric_and_known(ref):
    assert ref.adjacent("mun", "kie", "army") and ref.adjacent("kie", "mun", "army")
    assert ref.adjacent("rom", "apu", "army") and not ref.adjacent("rom", "apu", "fleet")
    assert ref.adjacent("ven", "tus", "army") and not ref.adjacent("ven", "tus", "fleet")
    assert {"mao", "gas", "por"} <= {b for b in ref.areas if ref.adjacent("spa-nc", b, "fleet")}
    assert {"bla", "con", "rum"} <= {b for b in ref.areas if ref.adjacent("bul-ec", b, "fleet")}
    assert ref.adjacent("kie", "hel", "fleet") and ref.adjacent("kie", "bal", "fleet")
    assert not any("swi" in p for p in ref.army_adj | ref.fleet_adj)


def test_every_area_has_a_neighbour(ref):
    for a in ref.areas.values():
        if a.kind != "impassable":
            assert any(a.id in p for p in ref.army_adj | ref.fleet_adj), a.id


def test_unknown_id_raises(tmp_path):
    p = tmp_path / "bad.yaml"
    p.write_text("areas:\n- {id: aaa, abbr: AAA, kind: land}\narmy:\n- [aaa, zzz]\nfleet: []\n")
    with pytest.raises(ValueError, match="zzz"):
        load_reference(p)


def test_serbia_borders_greece(ref):
    assert ref.adjacent("ser", "gre", "army") and not ref.adjacent("ser", "gre", "fleet")


GEM_MAP = Path(os.environ.get("TAPMAP_GEM_MAP", SOURCE.parents[2] / "adjudicator" / "data" / "maps" / "classic.yml"))


@pytest.mark.skipif(not GEM_MAP.exists(), reason="the adjudicator gem's map file isn't beside this folder")
def test_reference_matches_gem(ref):
    from tapmap.mapdata import load_gem
    gem = load_gem(GEM_MAP)
    assert {k: (a.kind, a.province, a.supply_center) for k, a in ref.areas.items() if a.kind != "impassable"} == \
        {k: (a.kind, a.province, a.supply_center) for k, a in gem.areas.items()}
    assert ref.army_adj == gem.army_adj
    assert ref.fleet_adj == gem.fleet_adj

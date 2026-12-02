import pytest
from tapmap.measure import tap_report
from tapmap.validate import check_adjacency, check_fleet_legibility

MIN_SHARED = 15_000


@pytest.fixture(scope="module")
def realistic():
    from tapmap.pipeline import build_realistic
    return build_realistic()


def test_realistic_all_81_areas_meet_44pt(realistic, ref):
    from tapmap.pipeline import REALISTIC_ZOOM
    width = realistic.frame.bounds[2] - realistic.frame.bounds[0]
    ids = [a.id for a in ref.areas.values() if a.kind != "impassable"]
    rows = tap_report(realistic.areas, REALISTIC_ZOOM * 390 / width, 44, 44, ids)
    assert len(rows) == 81
    assert [r for r in rows if r.status != "ok"] == []


def test_realistic_adjacency_still_matches(realistic, ref):
    assert check_adjacency(realistic, ref, MIN_SHARED) == []
    assert check_fleet_legibility(realistic, ref) == []


def test_realistic_has_no_holes(realistic):
    from shapely.ops import unary_union
    covered = unary_union([*[g for k, g in realistic.areas.items() if "-" not in k], realistic.neutral])
    gap = realistic.frame.difference(covered).area
    assert gap / realistic.frame.area < 1e-9, gap / 1e6

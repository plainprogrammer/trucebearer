import pytest
from tapmap.validate import check_adjacency, check_fleet_legibility

MIN_SHARED = 15_000  # metres


@pytest.fixture(scope="module")
def base():
    from tapmap.pipeline import build_base
    return build_base()


def test_every_reference_area_built(base, ref):
    for a in ref.provinces():
        assert a.id in base.areas and base.areas[a.id].area > 0, a.id
    assert base.areas["swi"].area > 0


def test_adjacency_matches_reference(base, ref):
    assert check_adjacency(base, ref, MIN_SHARED) == []


def test_fleet_legibility_matches(base, ref):
    assert check_fleet_legibility(base, ref) == []


def test_strait_provinces_touch_both_seas(base):
    def touch(a, b):
        return base.areas[a].boundary.intersection(base.areas[b].boundary).length >= MIN_SHARED
    assert touch("con", "bla") and touch("con", "aeg")
    assert touch("kie", "hel") and touch("kie", "bal")
    assert all(touch("den", s) for s in ("nth", "ska", "hel", "bal"))


def test_every_border_has_basis():
    from tapmap.build import load_borders
    from tapmap.pipeline import BORDERS
    for b in load_borders(BORDERS):
        assert b.basis.strip(), b.id


def test_classic_coasts_present(ref):
    from tapmap.pipeline import build_realistic
    board = build_realistic()
    for cid in ("spa-nc", "spa-sc", "stp-nc", "stp-sc", "bul-ec", "bul-sc"):
        assert board.areas[cid].area > 0
        assert board.areas[cid].difference(board.areas[ref.areas[cid].province].buffer(1)).area < 1e6

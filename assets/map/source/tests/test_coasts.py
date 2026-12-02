import math
import pytest
from shapely.geometry import Polygon, box
from tapmap.coasts import coast_areas

# Province 0..10 x 0..10; sea "n" along the top, sea "e" along the right.
PROV = box(0, 0, 10, 10)
SEAS = {"n": box(0, 10, 12, 12), "e": box(10, 0, 12, 10)}
SPEC = {"p-nc": ["n"], "p-ec": ["e"]}


@pytest.mark.parametrize("mitre", [False, True])
def test_coasts_inside_province_and_disjoint(mitre):
    c = coast_areas(PROV, SEAS, SPEC, 4, mitre=mitre)
    assert set(c) == {"p-nc", "p-ec"}
    for g in c.values():
        assert g.area > 0 and g.difference(PROV.buffer(1e-9)).area < 1e-9
    assert c["p-nc"].intersection(c["p-ec"]).area < 1e-9


def test_coast_touches_only_its_seas():
    c = coast_areas(PROV, SEAS, SPEC, 4, mitre=False)
    assert c["p-nc"].distance(SEAS["n"]) < 1e-9 and c["p-nc"].distance(SEAS["e"]) > 0 or \
        c["p-nc"].boundary.intersection(SEAS["e"].boundary).length < 1e-9
    assert c["p-ec"].boundary.intersection(SEAS["n"].boundary).length < 1e-9


def test_clip_selects_part_of_a_shared_sea():
    seas = {"w": box(-2, 0, 0, 10)}
    clips = {"p-a": box(-5, 5, 5, 15), "p-b": box(-5, -5, 5, 5)}
    c = coast_areas(PROV, seas, {"p-a": ["w"], "p-b": ["w"]}, 3, mitre=False, clips=clips)
    assert c["p-a"].centroid.y > 5 > c["p-b"].centroid.y


def test_mitre_coast_edges_octilinear():
    prov = Polygon([(0, 0), (10, 0), (10, 6), (6, 10), (0, 10)])
    seas = {"n": Polygon([(0, 10), (6, 10), (10, 6), (10, 12), (0, 12)])}
    c = coast_areas(prov, seas, {"p-nc": ["n"]}, 3, mitre=True)
    for x0, y0, x1, y1 in _edges(c["p-nc"]):
        ang = math.degrees(math.atan2(y1 - y0, x1 - x0)) % 45
        assert min(ang, 45 - ang) < 0.5


def _edges(poly):
    cs = list(poly.exterior.coords)
    return [(a[0], a[1], b[0], b[1]) for a, b in zip(cs, cs[1:]) if a != b]

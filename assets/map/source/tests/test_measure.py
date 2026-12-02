import pytest
from shapely.geometry import box
from tapmap.measure import inscribed, tap_report


def test_inscribed_square():
    c, d = inscribed(box(0, 0, 10, 10))
    assert d == pytest.approx(10, abs=0.05)
    assert c.x == pytest.approx(5, abs=0.05)


def test_inscribed_multipolygon_uses_largest_part():
    _, d = inscribed(box(0, 0, 10, 10).union(box(20, 0, 22, 2)))
    assert d == pytest.approx(10, abs=0.05)


def test_tap_status_bands():
    areas = {"a": box(0, 0, 50, 50), "b": box(0, 0, 40, 40), "c": box(0, 0, 30, 30)}
    rows = {r.id: r for r in tap_report(areas, 1.0, 44, 36, ["a", "b", "c"])}
    assert [rows[i].status for i in "abc"] == ["ok", "below_target", "below_floor"]
    assert rows["b"].diameter_pt == pytest.approx(40, abs=0.1)

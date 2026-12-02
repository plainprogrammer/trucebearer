import pytest
from shapely.geometry import Point
from tapmap import geodata


def test_projection_round_trip():
    p = geodata.to_board(Point(16.37, 48.21))
    back = geodata.to_board(p, inverse=True)
    assert abs(back.x - 16.37) < 1e-6 and abs(back.y - 48.21) < 1e-6


def test_frame_contains_extremes():
    f = geodata.frame()
    for lon, lat in [(-8.99, 37.02), (40.5, 64.5), (25.8, 71.1), (36.3, 33.5)]:
        assert f.contains(geodata.to_board(Point(lon, lat))), (lon, lat)


def test_lock_mismatch_raises(tmp_path):
    data = tmp_path / "data"; data.mkdir()
    (data / "x.geojson").write_text("{}")
    lock = tmp_path / "SOURCES.lock"
    lock.write_text("x.geojson v5.1.2 " + "0" * 64 + " 2026-12-01\n")
    with pytest.raises(ValueError, match="x.geojson"):
        geodata.fetch(["x"], data, lock)

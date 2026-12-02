import math
import pytest
from tapmap.measure import tap_report
from tapmap.validate import check_adjacency, check_fleet_legibility

MIN_SHARED_PT = 3  # a shared border at least 3 pt long at working zoom


@pytest.fixture(scope="module")
def geo():
    from tapmap.pipeline import build_geometric
    return build_geometric()


def ppu(board):
    from tapmap.pipeline import GEOMETRIC_ZOOM
    return GEOMETRIC_ZOOM * 390 / (board.frame.bounds[2] - board.frame.bounds[0])


def test_all_edges_octilinear(geo):
    for k, g in geo.areas.items():
        for part in getattr(g, "geoms", [g]):
            for ring in [part.exterior, *part.interiors]:
                cs = list(ring.coords)
                for (x0, y0), (x1, y1) in zip(cs, cs[1:]):
                    if math.hypot(x1 - x0, y1 - y0) * ppu(geo) < 0.01:
                        continue  # a degenerate edge left by a union has no direction
                    ang = math.degrees(math.atan2(y1 - y0, x1 - x0)) % 45
                    assert min(ang, 45 - ang) < 0.5, k


def test_geometric_adjacency_matches_reference(geo, ref):
    assert check_adjacency(geo, ref, MIN_SHARED_PT / ppu(geo)) == []


def test_geometric_fleet_legibility(geo, ref):
    assert check_fleet_legibility(geo, ref, tol=0.01 / ppu(geo)) == []


def test_geometric_portrait(geo):
    x0, y0, x1, y1 = geo.frame.bounds
    assert (y1 - y0) / (x1 - x0) <= 680 / 390


def test_geometric_provinces_meet_floor(geo, ref):
    rows = tap_report(geo.areas, ppu(geo), 44, 36, [a.id for a in ref.provinces()])
    assert [r for r in rows if r.status == "below_floor"] == []


def test_geometric_cartogram_does_not_fold():
    from tapmap.pipeline import geometric_warps
    from tapmap.warp import folded_cells
    assert all(folded_cells(w) == 0 for w in geometric_warps())


def parts(g):
    return len(getattr(g, "geoms", [g]))


def test_geometric_adds_no_fragments(geo):
    from tapmap.pipeline import build_base
    from tapmap.pipeline import geometric_frame
    base = build_base(drop_unowned_islands=True, frame=geometric_frame())
    for k, g in geo.areas.items():
        if k in base.areas:
            assert parts(g) <= parts(base.areas[k]), (k, parts(g), parts(base.areas[k]))


def test_geometric_board_is_a_rectangle(geo):
    from shapely.ops import unary_union
    outline = unary_union([*[g for k, g in geo.areas.items() if "-" not in k], geo.neutral])
    assert outline.envelope.area - outline.area < 1e-6 * outline.envelope.area

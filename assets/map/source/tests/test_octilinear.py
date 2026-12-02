import math
from shapely.geometry import Polygon, box
from shapely.ops import unary_union
from tapmap.build import Board
from tapmap.octilinear import snap_network
from tapmap.validate import geometric_pairs


def wobbly_board():
    frame = box(0, 0, 100, 100)
    a = Polygon([(0, 0), (52, 0), (47, 30), (55, 61), (0, 58)])
    b = Polygon([(52, 0), (100, 0), (100, 63), (55, 61), (47, 30)])
    c = frame.difference(a).difference(b)
    return Board({"a": a, "b": b, "c": c}, Polygon(), frame)


def edges(poly):
    for part in getattr(poly, "geoms", [poly]):
        for ring in [part.exterior, *part.interiors]:
            cs = list(ring.coords)
            yield from zip(cs, cs[1:])


def test_all_edges_octilinear():
    snapped = snap_network(wobbly_board(), grid=5)
    for g in snapped.areas.values():
        for (x0, y0), (x1, y1) in edges(g):
            ang = math.degrees(math.atan2(y1 - y0, x1 - x0)) % 45
            assert min(ang, 45 - ang) < 0.5


def test_neighbours_share_identical_borders():
    board = wobbly_board()
    snapped = snap_network(board, grid=5)
    total = unary_union(list(snapped.areas.values()))
    assert abs(total.area - board.frame.area) / board.frame.area < 1e-4
    assert sum(g.area for g in snapped.areas.values()) == total.area or \
        abs(sum(g.area for g in snapped.areas.values()) - total.area) < 1e-6


def test_snapping_keeps_adjacency():
    board = wobbly_board()
    assert geometric_pairs(snap_network(board, grid=5).areas, 1) == geometric_pairs(board.areas, 1)


def test_subareas_snap_inside_their_parent():
    board = wobbly_board()
    sub = board.areas["a"].intersection(box(0, 40, 60, 70))
    board.areas["a-nc"] = sub
    snapped = snap_network(board, grid=5, subareas={"a-nc": "a"})
    assert snapped.areas["a-nc"].area > 0
    assert snapped.areas["a-nc"].difference(snapped.areas["a"]).area < 1e-6
    assert snapped.areas["a"].area > snapped.areas["a-nc"].area
    for (x0, y0), (x1, y1) in edges(snapped.areas["a-nc"]):
        ang = math.degrees(math.atan2(y1 - y0, x1 - x0)) % 45
        assert min(ang, 45 - ang) < 0.5



def test_fragment_carrying_a_required_border_is_kept():
    from tapmap.octilinear import _absorb_fragments
    frame = box(0, 0, 30, 10)
    # "s" has a main piece on the left and a fragment that alone touches "z".
    board_before = Board({"s": box(0, 0, 20, 10), "l": box(20, 0, 30, 5), "z": box(20, 5, 30, 10)}, Polygon(), frame)
    labelled = {"s": [box(0, 0, 18, 10), box(19, 5, 20, 10)], "l": [box(18, 0, 30, 5), box(18, 5, 19, 10)],
                "z": [box(20, 5, 30, 10)]}
    out, _ = _absorb_fragments(board_before, labelled, [], {}, required={frozenset(("s", "z"))})
    g = out["s"][0]
    assert len(getattr(g, "geoms", [g])) == 2

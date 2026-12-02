from shapely.geometry import Polygon, box
from tapmap.build import Board
from tapmap.mapdata import Area, MapData
from tapmap.validate import check_adjacency, check_fleet_legibility, geometric_pairs


def md(kinds, army=(), fleet=()):
    areas = {i: Area(i, i.upper(), k) for i, k in kinds.items()}
    return MapData(areas, frozenset(frozenset(p) for p in army), frozenset(frozenset(p) for p in fleet))


def test_point_contact_detected():
    areas = {"a": box(0, 0, 1, 1), "b": box(1, 0, 2, 1), "c": box(0, 1, 1, 2), "d": box(1, 1, 2, 2)}
    shared, points, short = geometric_pairs(areas, 0.5)
    assert frozenset("ad") in points and frozenset("bc") in points
    assert frozenset("ab") in shared and not short


def test_short_border_detected():
    areas = {"a": box(0, 0, 1, 1), "b": box(1, 0.9, 2, 2)}
    _, _, short = geometric_pairs(areas, 0.5)
    assert frozenset("ab") in short


def test_missing_and_extra_adjacency_reported():
    areas = {"a": box(0, 0, 1, 1), "b": box(1, 0, 2, 1), "c": box(2, 0, 3, 1)}
    ref = md({"a": "land", "b": "land", "c": "land"}, army=[("a", "b"), ("a", "c")])
    issues = check_adjacency(Board(areas, Polygon(), box(0, 0, 3, 1)), ref, 0.5)
    kinds = {(i.kind, i.ids) for i in issues}
    assert ("missing", ("a", "c")) in kinds
    assert ("extra", ("b", "c")) in kinds


def coast_board():
    # Two land squares side by side on a sea strip along y in [-1, 0].
    areas = {"l": box(0, 0, 1, 1), "r": box(1, 0, 2, 1), "s": box(0, -1, 2, 0)}
    return Board(areas, Polygon(), box(0, -1, 2, 1))


def test_fleet_legibility_ok_when_border_reaches_shared_sea():
    ref = md({"l": "land", "r": "land", "s": "sea"}, army=[("l", "r")],
             fleet=[("l", "r"), ("l", "s"), ("r", "s")])
    assert check_fleet_legibility(coast_board(), ref, tol=0.001) == []


def test_fleet_legibility_flags_army_only_border_that_reaches_sea():
    ref = md({"l": "land", "r": "land", "s": "sea"}, army=[("l", "r")], fleet=[("l", "s"), ("r", "s")])
    assert [i.kind for i in check_fleet_legibility(coast_board(), ref, tol=0.001)] == ["fleet_legibility"]


def test_fleet_legibility_flags_fleet_pair_whose_border_misses_the_sea():
    areas = {"l": box(0, 0, 1, 1), "r": box(1, 0.2, 2, 1), "m": box(1, 0, 2, 0.2),
             "s": box(0, -1, 3, 0), "t": box(2, 0, 3, 1)}
    ref = md({"l": "land", "r": "land", "m": "land", "s": "sea", "t": "sea"},
             army=[("l", "r"), ("l", "m"), ("m", "r")],
             fleet=[("l", "r"), ("l", "s"), ("r", "t"), ("m", "s"), ("m", "t"), ("s", "t"), ("l", "m")])
    issues = check_fleet_legibility(Board(areas, Polygon(), box(0, -1, 3, 1)), ref, tol=0.001)
    assert ("fleet_legibility", ("l", "r")) in {(i.kind, i.ids) for i in issues}


def test_fleet_legibility_tolerates_sub_grid_gaps():
    areas = {"l": box(0, 0, 1, 1), "r": box(1, 0, 2, 1), "s": box(0, -1, 2, -0.0001)}
    ref = md({"l": "land", "r": "land", "s": "sea"}, army=[("l", "r")],
             fleet=[("l", "r"), ("l", "s"), ("r", "s")])
    assert check_fleet_legibility(Board(areas, Polygon(), box(0, -1, 2, 1)), ref, tol=0.001) == []

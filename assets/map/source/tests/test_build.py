import pytest
from shapely.geometry import LineString, Point, Polygon, box
from tapmap.build import AreaSpec, Border, BuildError, build_board

FRAME = box(0, 0, 20, 20)
LAND = box(5, 5, 15, 15)


def spec(i, x, y, islands=()):
    return AreaSpec(i, Point(x, y), [Point(*p) for p in islands])


SEAS = {"sea": spec("sea", 1, 1)}


def build(borders=(), specs=None, land=LAND, **kw):
    kw.setdefault("simplify", 0)
    kw.setdefault("min_face", 0.5)
    kw.setdefault("grid", 0.001)
    return build_board(land, FRAME, list(borders), specs or {}, **kw)


def test_land_border_splits_into_two_areas():
    b = Border("land", LineString([(10, 4), (10, 16)]), "test", "b1")
    board = build([b], {**SEAS, "w": spec("w", 7, 10), "e": spec("e", 13, 10)})
    assert board.areas["w"].area == pytest.approx(50)
    assert board.areas["e"].area == pytest.approx(50)


def test_border_overshoot_is_clipped():
    b = Border("land", LineString([(10, 2), (10, 18)]), "test", "b1")
    board = build([b], {**SEAS, "w": spec("w", 7, 10), "e": spec("e", 13, 10)})
    assert board.areas["sea"].area == pytest.approx(400 - 100)


def test_island_joins_named_area_else_neutral():
    land = LAND.union(box(1, 16, 3, 18)).union(box(17, 1, 19, 3))
    board = build([], {**SEAS, "main": spec("main", 10, 10, islands=[(2, 17)])}, land=land)
    assert board.areas["main"].area == pytest.approx(104)
    assert board.neutral.area == pytest.approx(4)


def test_tiny_face_dropped():
    land = LAND.union(box(1, 16, 1.5, 16.5))
    board = build([], {**SEAS, "main": spec("main", 10, 10)}, land=land)
    assert board.neutral.is_empty


def test_two_seeds_one_face_raises():
    with pytest.raises(BuildError, match="a.*b|b.*a"):
        build([], {**SEAS, "a": spec("a", 7, 10), "b": spec("b", 13, 10)})


def test_unseeded_sea_face_raises():
    s = Border("sea", LineString([(-1, 2.5), (21, 2.5)]), "test", "s1")
    with pytest.raises(BuildError, match="sea face"):
        build([s], {"sea": spec("sea", 1, 1), "main": spec("main", 10, 10)})


def test_seed_in_no_face_raises():
    with pytest.raises(BuildError, match="ghost"):
        build([], {**SEAS, "main": spec("main", 10, 10), "ghost": spec("ghost", 30, 30)})


def test_tiny_unowned_island_becomes_sea():
    land = LAND.union(box(1, 16, 1.5, 16.5))
    board = build([], {**SEAS, "main": spec("main", 10, 10)}, land=land)
    assert board.areas["sea"].area == pytest.approx(300)


def test_tiny_enclosed_water_becomes_land():
    land = LAND.difference(box(9, 9, 9.5, 9.5))
    board = build([], {**SEAS, "main": spec("main", 10, 10.5)}, land=land)
    assert board.areas["main"].area == pytest.approx(100)


def test_land_and_sea_borders_share_exact_edges():
    from shapely import affinity
    from tapmap.validate import geometric_pairs
    rot = lambda g: affinity.rotate(g, 33, origin=(10, 10))
    borders = [Border("land", rot(LineString([(10, 4), (10, 16)])), "t", "b1"),
               Border("sea", rot(LineString([(12, -1), (12, 6)])), "t", "s1"),
               Border("sea", rot(LineString([(8, 14), (8, 21)])), "t", "s2")]
    specs = {"sw": AreaSpec("sw", rot(Point(1, 1)), []), "se": AreaSpec("se", rot(Point(19, 1)), []),
             "w": AreaSpec("w", rot(Point(7, 10)), []), "e": AreaSpec("e", rot(Point(13, 10)), [])}
    board = build_board(rot(LAND), rot(FRAME), borders, specs, simplify=0, min_face=0.5, grid=0.001)
    shared, _, _ = geometric_pairs(board.areas, 0.5)
    assert frozenset(("e", "sw")) in shared and frozenset(("e", "se")) in shared


def test_land_line_crossing_a_channel_does_not_split_the_sea():
    # Two islands; a land line runs from one across open water into the other.
    land = box(5, 5, 9, 15).union(box(11, 5, 15, 15))
    b = Border("land", LineString([(4, 10), (16, 10)]), "t", "b1")
    specs = {**SEAS, "w": spec("w", 7, 12), "w2": spec("w2", 7, 7), "e": spec("e", 13, 12), "e2": spec("e2", 13, 7)}
    board = build([b], specs, land=land)
    assert board.areas["sea"].area == pytest.approx(400 - 80)


def test_stray_sea_merges_into_neighbour_when_asked():
    s = Border("sea", LineString([(-1, 2.5), (21, 2.5)]), "test", "s1")
    board = build([s], {"sea": spec("sea", 1, 18), "main": spec("main", 10, 10)}, stray_sea="merge")
    assert board.areas["sea"].area == pytest.approx(300)


def test_unowned_islands_can_be_dropped_whatever_their_size():
    land = LAND.union(box(1, 16, 4, 19)).union(box(16, 1, 19, 4))
    board = build([], {**SEAS, "main": spec("main", 10, 10, islands=[(2, 17)])}, land=land,
                  drop_unowned_islands=True)
    assert board.neutral.is_empty
    assert board.areas["main"].area == pytest.approx(109)
    assert board.areas["sea"].area == pytest.approx(400 - 109)


def test_smoothing_fills_narrow_inlets():
    from tapmap.build import smooth_land
    land = LAND.difference(box(9.8, 10, 10.2, 15))  # a 0.4-wide fjord
    assert smooth_land(land, 0.5).area == pytest.approx(100, abs=0.5)
    assert smooth_land(land, 0.5).is_valid


def test_island_point_in_open_water_does_not_claim_sea_for_a_land_area():
    s = Border("sea", LineString([(-1, 2.5), (21, 2.5)]), "test", "s1")
    specs = {"sea": spec("sea", 1, 18), "main": spec("main", 10, 10, islands=[(1, 1)])}
    with pytest.raises(BuildError, match="sea face"):
        build([s], specs)


def test_extend_lines_lets_a_short_border_reach_the_coast():
    b = Border("land", LineString([(10, 6), (10, 14)]), "test", "b1")  # stops 1 short of each coast
    specs = {**SEAS, "w": spec("w", 7, 10), "e": spec("e", 13, 10)}
    with pytest.raises(BuildError):
        build([b], specs)
    board = build([b], specs, extend_lines=2)
    assert board.areas["w"].area == pytest.approx(50)


def test_extend_lines_leaves_shared_junctions_alone():
    lines = [Border("land", LineString([(10, 4), (10, 10)]), "t", "a"),
             Border("land", LineString([(10, 10), (4, 10)]), "t", "b"),
             Border("land", LineString([(10, 10), (16, 10)]), "t", "c")]
    specs = {**SEAS, "sw": spec("sw", 7, 7), "se": spec("se", 13, 7), "n": spec("n", 10, 13)}
    board = build(lines, specs, extend_lines=7)
    assert board.areas["n"].area == pytest.approx(50)
    assert board.neutral.is_empty


def test_dropped_islands_include_pieces_cut_off_an_owned_island():
    # An owned island split by a line: the piece without the island point is unplayable land at sea.
    land = LAND.union(box(1, 15, 4.5, 19))
    cut = Border("land", LineString([(0.5, 17), (5, 17)]), "t", "b1")
    specs = {**SEAS, "main": spec("main", 10, 10, islands=[(2, 16)])}
    board = build([cut], specs, land=land, drop_unowned_islands=True, min_face=0.1)
    assert board.neutral.is_empty
    assert board.areas["main"].area == pytest.approx(100 + 3.5 * 2)


def test_simplifying_keeps_land_on_the_frame_edge():
    land = Polygon([(0, 5), (19, 5.4), (20, 5.0), (20, 15.0), (19, 14.6), (0, 15)])
    specs = {"n": spec("n", 10, 18), "s": spec("s", 10, 2), "main": spec("main", 10, 10)}
    board = build([], specs, land=land, simplify=1.0, stray_sea="merge")
    edge = LineString([(20, 0), (20, 20)])
    assert edge.intersection(board.areas["main"]).length == pytest.approx(10, abs=1e-6)

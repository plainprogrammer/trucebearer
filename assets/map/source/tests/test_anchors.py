import pytest
from shapely.geometry import Polygon, box
from tapmap.anchors import Anchor, circle, compute_anchors, label_box
from tapmap.build import Board
from tapmap.mapdata import Area, MapData

PPU = 1.0  # toy boards: 1 board unit = 1 pt


def toy():
    areas = {"aaa": box(0, 0, 60, 60), "bbb": box(60, 0, 200, 40), "ccc": box(0, 60, 200, 120)}
    ref = MapData({"aaa": Area("aaa", "AAA", "land", supply_center=True), "bbb": Area("bbb", "BBB", "land"),
                   "ccc": Area("ccc", "CCC", "sea")}, frozenset(), frozenset())
    return Board(areas, Polygon(), box(0, 0, 200, 120)), ref


def check_board(board, ref, anchors, ppu, label_pt=12):
    for a in ref.areas.values():
        if a.kind not in ("land", "sea"):
            continue
        poly = board.areas[a.id]
        an = anchors[a.id]
        lb = label_box(an.label, label_pt, ppu)
        uc = circle(an.unit, 20, ppu)
        assert poly.contains(lb), (a.id, "label")
        assert poly.contains(uc), (a.id, "unit")
        assert not lb.intersects(uc), (a.id, "overlap")


def test_label_box_inside_area_and_unit_disjoint_toy():
    board, ref = toy()
    anchors = compute_anchors(board, ref, pt_per_unit=PPU, label_pt=12, overrides={})
    check_board(board, ref, anchors, PPU)


def test_sc_anchor_only_for_supply_centers():
    board, ref = toy()
    anchors = compute_anchors(board, ref, pt_per_unit=PPU, label_pt=12, overrides={})
    assert anchors["aaa"].sc is not None and anchors["bbb"].sc is None
    sc = circle(anchors["aaa"].sc, 12, PPU)
    assert board.areas["aaa"].contains(sc)
    assert not sc.intersects(circle(anchors["aaa"].unit, 20, PPU))
    assert not sc.intersects(label_box(anchors["aaa"].label, 12, PPU))


def test_override_wins():
    board, ref = toy()
    anchors = compute_anchors(board, ref, pt_per_unit=PPU, label_pt=12, overrides={"bbb": {"label": (150.0, 20.0)}})
    assert anchors["bbb"].label == (150.0, 20.0)


def test_realistic_anchors_fit(ref):
    from tapmap.pipeline import REALISTIC_ZOOM, build_realistic
    board = build_realistic()
    ppu = REALISTIC_ZOOM * 390 / (board.frame.bounds[2] - board.frame.bounds[0])
    anchors = compute_anchors(board, ref, pt_per_unit=ppu, label_pt=12, overrides={})
    check_board(board, ref, anchors, ppu)
    for c in ("spa-nc", "spa-sc", "stp-nc", "stp-sc", "bul-ec", "bul-sc"):
        assert board.areas[c].contains(label_box(anchors[c].label, 9, ppu, chars=2))


def test_realistic_sc_anchors_fit(ref):
    from tapmap.pipeline import REALISTIC_ZOOM, build_realistic
    board = build_realistic()
    ppu = REALISTIC_ZOOM * 390 / (board.frame.bounds[2] - board.frame.bounds[0])
    anchors = compute_anchors(board, ref, pt_per_unit=ppu, label_pt=12, overrides={})
    for a in ref.areas.values():
        if a.supply_center:
            sc = circle(anchors[a.id].sc, 12, ppu)
            assert board.areas[a.id].contains(sc), a.id
            assert not sc.intersects(circle(anchors[a.id].unit, 20, ppu)), a.id
            assert not sc.intersects(label_box(anchors[a.id].label, 12, ppu)), a.id


def test_geometric_anchors_fit(ref):
    from tapmap.anchors import anchor_failures
    from tapmap.pipeline import GEOMETRIC_ZOOM, build_geometric
    board = build_geometric()
    ppu = GEOMETRIC_ZOOM * 390 / (board.frame.bounds[2] - board.frame.bounds[0])
    anchors = compute_anchors(board, ref, pt_per_unit=ppu, label_pt=12, overrides={})
    assert anchor_failures(board, ref, anchors, ppu, label_pt=12) == []


def test_coast_labels_clear_their_province_label(ref):
    from tapmap.pipeline import GEOMETRIC_ZOOM, build_geometric
    board = build_geometric()
    ppu = GEOMETRIC_ZOOM * 390 / (board.frame.bounds[2] - board.frame.bounds[0])
    anchors = compute_anchors(board, ref, pt_per_unit=ppu, label_pt=12, overrides={})
    for a in ref.areas.values():
        if a.kind == "coast":
            assert not label_box(anchors[a.id].label, 9, ppu, chars=2).intersects(
                label_box(anchors[a.province].label, 12, ppu)), a.id

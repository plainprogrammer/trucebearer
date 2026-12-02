import re
import xml.etree.ElementTree as ET
from pathlib import Path

import pytest
from shapely.geometry import Polygon, box
from tapmap.anchors import Anchor
from tapmap.build import Board
from tapmap.mapdata import Area, MapData
from tapmap.svg import DEFAULT_PALETTE, render_svg

NS = {"s": "http://www.w3.org/2000/svg"}
ROOT = Path(__file__).resolve().parents[2]


def toy_svg():
    areas = {"aaa": box(0, 0, 60, 60).difference(box(20, 20, 30, 30)), "sss": box(60, 0, 120, 60),
             "aaa-nc": box(0, 50, 60, 60), "swi": box(0, 60, 10, 70)}
    ref = MapData({"aaa": Area("aaa", "AAA", "land"), "sss": Area("sss", "SSS", "sea"),
                   "aaa-nc": Area("aaa-nc", "nc", "coast", province="aaa"), "swi": Area("swi", "SWI", "impassable")},
                  frozenset(), frozenset())
    anchors = {"aaa": Anchor((10, 10), (40, 40)), "sss": Anchor((90, 30), (90, 10)), "aaa-nc": Anchor((5, 55), (50, 55))}
    board = Board(areas, box(100, 60, 120, 70), box(0, 0, 120, 70))
    return render_svg(board, ref, anchors, title="Test map", style="toy", label_size=6, coast_label_size=4,
                      palette=DEFAULT_PALETTE)


def test_no_forbidden_tokens():
    s = toy_svg()
    for tok in ("url(", "opacity", "filter", "mix-blend"):
        assert tok not in s


def test_svg_parses_with_title_and_role():
    root = ET.fromstring(toy_svg())
    assert root.get("role") == "img" and root.get("viewBox").startswith("0 0 1000 ")
    assert root.find("s:title", NS).text == "Test map"
    assert "map-root" in root.get("class") and "map-root--toy" in root.get("class")


def test_area_paths_carry_ids_and_data():
    root = ET.fromstring(toy_svg())
    paths = {p.get("id"): p for p in root.iter("{http://www.w3.org/2000/svg}path") if p.get("data-area")}
    assert set(paths) == {"aaa", "sss", "aaa-nc", "swi"}
    assert paths["aaa"].get("class") == "map-area map-area--land" and paths["aaa"].get("data-abbr") == "AAA"
    assert paths["aaa-nc"].get("data-province") == "aaa"
    assert paths["aaa"].get("d").count("M") + paths["aaa"].get("d").count("m") == 2  # hole kept


def test_styles_scoped():
    css = re.search(r"<style>(.*?)</style>", toy_svg(), re.S).group(1)
    selectors = [s.strip() for s in re.findall(r"([^{}]+)\{", css)]
    # The whole selector sits inside :where(), so its specificity is zero and any app rule wins.
    assert selectors and all(re.fullmatch(r":where\(\.map-root [^()]+\)", s) for s in selectors), selectors
    assert "font-size" not in css  # sizes are attributes, so two maps on one page can't share them


def test_label_sizes_are_attributes_per_map():
    root = ET.fromstring(toy_svg())
    assert root.find(".//s:g[@id='labels']", NS).get("font-size") == "6"
    coast = [t for t in root.iter("{http://www.w3.org/2000/svg}text") if t.text == "nc"][0]
    assert coast.get("font-size") == "4"


def test_labels_are_text_uppercase():
    root = ET.fromstring(toy_svg())
    texts = {t.text: t for t in root.iter("{http://www.w3.org/2000/svg}text")}
    assert set(texts) == {"AAA", "SSS", "nc"}
    assert root.find(".//s:g[@id='labels']", NS).get("aria-hidden") == "true"


def test_realistic_output(ref):
    from tapmap.pipeline import generate
    generate("realistic")
    svg = (ROOT / "classic-realistic.svg").read_text()
    assert len(svg.encode()) < 150_000
    root = ET.fromstring(svg)
    ids = {p.get("id") for p in root.iter("{http://www.w3.org/2000/svg}path") if p.get("data-area")}
    assert ids == {a.id for a in ref.areas.values()}
    assert (ROOT / "classic-realistic.anchors.json").exists()

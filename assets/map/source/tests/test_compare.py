import codecs
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_compare_page_self_contained(tmp_path):
    from tapmap.compare import build_compare
    out = tmp_path / "compare.html"
    build_compare(ROOT / "classic-realistic.svg", ROOT / "classic-geometric.svg",
                  {"realistic": ROOT / "classic-realistic.anchors.json",
                   "geometric": ROOT / "classic-geometric.anchors.json"}, out)
    html = out.read_text()
    assert not re.search(r'\s(src|href)\s*=\s*"(?!#)', html)
    assert "url(" not in html and "opacity" not in html
    assert html.count('class="map-root map-root--realistic') == 1
    assert html.count('class="map-root map-root--geometric') == 1
    for style in ("realistic", "geometric"):
        block = html.split(f"map-root--{style}")[1].split("</svg>")[0]
        assert block.count("data-area=") == 82  # 81 tappable areas + Switzerland
    ids = re.findall(r'\sid="([^"]+)"', html)
    assert len(ids) == len(set(ids))
    mark = codecs.decode("Qvcybznpl", "rot13")  # the trademark, kept out of the source too
    assert mark not in html


def test_each_inlined_map_keeps_its_own_label_size():
    html = (ROOT / "compare.html").read_text()
    sizes = re.findall(r'<g id="[rg]-labels" aria-hidden="true" font-size="([\d.]+)"', html)
    assert len(sizes) == 2 and sizes[0] != sizes[1]

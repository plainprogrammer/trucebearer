"""A self-contained page for comparing the two styles at phone size."""
from __future__ import annotations

import json
import re
from pathlib import Path

from shapely.geometry import Polygon
from shapely.ops import unary_union

from .measure import inscribed

ROOT = Path(__file__).resolve().parents[2]
TARGETS = {"realistic": (44, 44), "geometric": (44, 36)}
NAMES = {"realistic": "Realistic", "geometric": "Geometric"}


def _parse_path(d: str):
    """Parse this project's own path format: M x y l dx dy ... z, one ring per subpath."""
    rings = []
    for sub in re.findall(r"M([^z]+)z", d):
        head, _, rest = sub.partition("l")
        x, y = map(float, head.split())
        nums = [float(v) for v in re.findall(r"-?\d*\.?\d+", rest)]
        pts = [(x, y)]
        for dx, dy in zip(nums[0::2], nums[1::2]):
            x, y = x + dx, y + dy
            pts.append((x, y))
        if len(pts) >= 3:
            rings.append(Polygon(pts).buffer(0))
    # Even-odd: XOR the rings together, keep the polygonal part.
    if not rings:
        return Polygon()
    geom = rings[0]
    for r in rings[1:]:
        geom = geom.symmetric_difference(r)
    polys = [g for g in getattr(geom, "geoms", [geom]) if g.geom_type in ("Polygon", "MultiPolygon")]
    return unary_union(polys)


def _circles(svg: str, zoom: float) -> dict:
    pt_per_vb = 390 * zoom / 1000
    out = {}
    for m in re.finditer(r'<path id="([^"]+)" data-area="[^"]+" class="map-area map-area--(\w+)"[^>]*\sd="([^"]+)"', svg):
        aid, kind, d = m.groups()
        if kind == "impassable":
            continue
        c, dia = inscribed(_parse_path(d))
        out[aid] = {"cx": round(c.x, 1), "cy": round(c.y, 1), "r": round(dia / 2, 1),
                    "pt": round(dia * pt_per_vb, 1), "kind": kind}
    return out


def _prefix_ids(svg: str, prefix: str) -> str:
    svg = re.sub(r'<\?xml[^>]*>', "", svg)
    svg = re.sub(r'\sid="([^"]+)"', lambda m: f' id="{prefix}-{m.group(1)}"', svg)
    return svg.replace('aria-labelledby="map-title"', f'aria-labelledby="{prefix}-map-title"')


PAGE = """<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Trucebearer map styles: comparison</title>
<style>
:root{--page:#eef3f6;--surface:#fff;--ice:#a7c4d4;--ice-pale:#dde8ee;--text:#22262b;--muted:#4a5560;
--border:#65727e;--primary:#3d6178;--danger:#9e2a22;--focus:#a8480a;
--mono:"Plex Mono",ui-monospace,"SF Mono",Menlo,Consolas,monospace}
*{box-sizing:border-box}
body{margin:0;background:var(--page);color:var(--text);font:16px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif}
main{max-width:860px;margin:0 auto;padding:24px 16px 48px}
h1{font-size:1.5rem;margin:0 0 4px}
p{margin:0 0 12px;color:var(--muted)}
.layout{display:flex;gap:24px;flex-wrap:wrap;align-items:flex-start}
.phone{width:390px;max-width:100%;background:var(--surface);border:1px solid var(--border);border-radius:28px;padding:12px;flex:none}
.controls{display:flex;flex-wrap:wrap;gap:8px;margin-bottom:10px}
.seg{display:inline-flex;border:1px solid var(--border);border-radius:8px;overflow:hidden}
.seg button{border:0;background:var(--surface);color:var(--text);font:inherit;font-size:.9rem;padding:8px 12px;min-height:44px;cursor:pointer}
.seg button[aria-pressed="true"]{background:var(--primary);color:#fff}
button:focus-visible,input:focus-visible{outline:3px solid var(--focus);outline-offset:2px}
label.toggle{display:flex;align-items:center;gap:8px;font-size:.9rem;min-height:44px}
label.toggle input{width:22px;height:22px}
.viewport{width:100%;height:560px;overflow:auto;border-radius:16px;background:var(--ice);position:relative;touch-action:pan-x pan-y}
.board{display:none}
.board.is-active{display:block}
.board svg{display:block;width:100%;height:auto}
.info{font-family:var(--mono);font-size:.9rem;min-height:3em;margin-top:10px;padding:8px 10px;background:var(--ice-pale);border-radius:8px}
.map-area{cursor:pointer}
.map-area.is-selected{fill:#f2d7b6}
.map-area--coast.is-selected{fill:none;stroke:var(--focus);stroke-width:2;vector-effect:non-scaling-stroke}
.tap-circles{display:none;pointer-events:none}
.show-circles .tap-circles{display:inline}
.tap-circles circle{fill:none;stroke-width:1.5;vector-effect:non-scaling-stroke}
.tap-circles .ok{stroke:var(--primary)}
.tap-circles .low{stroke:var(--danger);stroke-width:2.5}
.notes{flex:1;min-width:260px}
table{border-collapse:collapse;font-size:.9rem;width:100%;background:var(--surface)}
th,td{text-align:left;padding:6px 8px;border-bottom:1px solid var(--ice-pale)}
th{font-weight:600}
.legend{display:flex;gap:16px;font-size:.85rem;color:var(--muted);margin-top:8px}
.swatch{display:inline-block;width:12px;height:12px;border-radius:50%;border:2px solid;vertical-align:-1px;margin-right:4px}
footer{margin-top:32px;font-size:.8rem;color:var(--muted)}
</style></head><body><main>
<h1>Map styles: realistic and geometric</h1>
<p>Two original base maps of the classic board, labeled only with province abbreviations. Switch styles, zoom to the tapping zoom, and tap areas to see each one's tap target: the largest circle that fits inside it, in points at that style's working zoom.</p>
<div class="layout">
<div class="phone">
 <div class="controls">
  <div class="seg" role="group" aria-label="Map style">
   <button type="button" data-style="realistic" aria-pressed="true">Realistic</button>
   <button type="button" data-style="geometric" aria-pressed="false">Geometric</button>
  </div>
  <div class="seg" role="group" aria-label="Zoom">
   <button type="button" data-zoom="1" aria-pressed="false">Whole board</button>
   <button type="button" data-zoom="work" aria-pressed="true" id="zoom-work">Tapping zoom</button>
  </div>
  <label class="toggle"><input type="checkbox" id="circles"> Show tap circles</label>
 </div>
 <div class="viewport" id="viewport">
  <div class="board is-active" data-board="realistic">__REALISTIC__</div>
  <div class="board" data-board="geometric">__GEOMETRIC__</div>
 </div>
 <div class="info" id="info" aria-live="polite">Tap an area.</div>
 <div class="legend"><span><span class="swatch" style="border-color:#3d6178"></span>meets target</span><span><span class="swatch" style="border-color:#9e2a22"></span>below target</span></div>
</div>
<div class="notes">
<table><thead><tr><th></th><th>Realistic</th><th>Geometric</th></tr></thead><tbody id="stats"></tbody></table>
<p style="margin-top:12px">Realistic keeps true coastlines, with two local enlargements (western Britain, southern Italy). Geometric gives every province and sea about the same area and redraws all borders at 0°, 45° and 90°.</p>
<p>Neither style can be tapped without zooming while it keeps real coastlines. A tile layout would make that possible.</p>
</div>
</div>
<footer>Map artwork CC BY-SA 4.0. Coastlines from Natural Earth (public domain). Independently drawn; see PROVENANCE.md.</footer>
</main>
<script>
const DATA = __DATA__;
const viewport = document.getElementById('viewport');
const info = document.getElementById('info');
let style = 'realistic', zoom = DATA.realistic.zoom;
const NS = 'http://www.w3.org/2000/svg';
for (const s of Object.keys(DATA)) {
  const svg = document.querySelector('.board[data-board="' + s + '"] svg');
  const g = document.createElementNS(NS, 'g'); g.setAttribute('class', 'tap-circles');
  for (const [id, c] of Object.entries(DATA[s].areas)) {
    if (c.kind === 'coast' && s === 'geometric') continue;
    const el = document.createElementNS(NS, 'circle');
    el.setAttribute('cx', c.cx); el.setAttribute('cy', c.cy); el.setAttribute('r', c.r);
    el.setAttribute('class', c.pt >= DATA[s].target ? 'ok' : 'low'); g.appendChild(el);
  }
  svg.appendChild(g);
  svg.addEventListener('click', ev => {
    const p = ev.target.closest('[data-area]'); if (!p) return;
    svg.querySelectorAll('.is-selected').forEach(e => e.classList.remove('is-selected'));
    p.classList.add('is-selected');
    const id = p.dataset.area, c = DATA[s].areas[id];
    const name = p.dataset.province ? p.dataset.province.toUpperCase() + ' ' + p.dataset.abbr + ' (coast)' : p.dataset.abbr;
    info.textContent = c ? name + ' · tap circle ' + c.pt + ' pt at ' + DATA[s].zoom + '×' + (c.pt >= DATA[s].target ? '' : ' (below target)') : name + ' · not playable';
  });
}
function apply(keepCentre) {
  const fx = (viewport.scrollLeft + viewport.clientWidth / 2) / viewport.scrollWidth;
  const fy = (viewport.scrollTop + viewport.clientHeight / 2) / viewport.scrollHeight;
  document.querySelectorAll('.board').forEach(b => {
    const on = b.dataset.board === style; b.classList.toggle('is-active', on);
    if (on) b.style.width = (viewport.clientWidth * zoom) + 'px';
  });
  if (keepCentre) {
    viewport.scrollLeft = fx * viewport.scrollWidth - viewport.clientWidth / 2;
    viewport.scrollTop = fy * viewport.scrollHeight - viewport.clientHeight / 2;
  }
  document.getElementById('zoom-work').textContent = 'Tapping zoom (' + DATA[style].zoom + '×)';
  document.querySelectorAll('[data-style]').forEach(b => b.setAttribute('aria-pressed', b.dataset.style === style));
  document.querySelectorAll('[data-zoom]').forEach(b => b.setAttribute('aria-pressed', (b.dataset.zoom === '1') === (zoom === 1)));
}
document.querySelectorAll('[data-style]').forEach(b => b.addEventListener('click', () => {
  const work = zoom !== 1; style = b.dataset.style; zoom = work ? DATA[style].zoom : 1; apply(true);
  info.textContent = 'Tap an area.';
}));
document.querySelectorAll('[data-zoom]').forEach(b => b.addEventListener('click', () => {
  zoom = b.dataset.zoom === '1' ? 1 : DATA[style].zoom; apply(true);
}));
document.getElementById('circles').addEventListener('change', e => viewport.classList.toggle('show-circles', e.target.checked));
const rows = [['Working zoom', s => DATA[s].zoom + '×'],
  ['Target (floor)', s => DATA[s].target + ' pt (' + DATA[s].floor + ' pt)'],
  ['Areas checked', s => DATA[s].stats.n],
  ['Smallest tap circle', s => DATA[s].stats.min + ' pt'],
  ['Median tap circle', s => DATA[s].stats.median + ' pt'],
  ['Below target', s => DATA[s].stats.below],
  ['File size', s => DATA[s].kb + ' KB']];
document.getElementById('stats').innerHTML = rows.map(([k, f]) => '<tr><th>' + k + '</th><td>' + f('realistic') + '</td><td>' + f('geometric') + '</td></tr>').join('');
apply(false);
viewport.scrollLeft = (viewport.scrollWidth - viewport.clientWidth) * 0.4;
viewport.scrollTop = (viewport.scrollHeight - viewport.clientHeight) * 0.35;
</script></body></html>
"""


def build_compare(realistic_svg: Path, geometric_svg: Path, anchors: dict, out: Path) -> None:
    data, svgs = {}, {}
    for style, path in (("realistic", realistic_svg), ("geometric", geometric_svg)):
        svg = Path(path).read_text()
        zoom = json.loads(Path(anchors[style]).read_text())["working_zoom"]
        target, floor = TARGETS[style]
        circles = _circles(svg, zoom)
        counted = [c["pt"] for c in circles.values() if not (style == "geometric" and c["kind"] == "coast")]
        counted.sort()
        data[style] = {"zoom": zoom, "target": target, "floor": floor, "areas": circles,
                       "kb": round(len(svg.encode()) / 1024),
                       "stats": {"n": len(counted), "min": counted[0], "median": counted[len(counted) // 2],
                                 "below": sum(1 for v in counted if v < target)}}
        svgs[style] = _prefix_ids(svg, style[0])
    html = (PAGE.replace("__REALISTIC__", svgs["realistic"]).replace("__GEOMETRIC__", svgs["geometric"])
            .replace("__DATA__", json.dumps(data, separators=(",", ":"))))
    Path(out).write_text(html)


def main() -> None:
    build_compare(ROOT / "classic-realistic.svg", ROOT / "classic-geometric.svg",
                  {s: ROOT / f"classic-{s}.anchors.json" for s in ("realistic", "geometric")},
                  ROOT / "compare.html")
    print("wrote", ROOT / "compare.html")

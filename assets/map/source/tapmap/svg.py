"""SVG writer shared by both styles."""
from __future__ import annotations

from html import escape

from shapely.geometry import MultiPolygon, Polygon

DEFAULT_PALETTE = {
    "land": "#dde8ee",       # ice-pale
    "sea": "#a7c4d4",        # Ice, the logo's light end
    "neutral": "#eef3f6",    # page: land outside play
    "impassable": "#c4cfd6",
    "line": "#22262b",       # Iron: borders and labels
}
VIEW_W = 1000


def _transform(frame):
    x0, y0, x1, y1 = frame.bounds
    k = VIEW_W / (x1 - x0)
    return (lambda x, y: ((x - x0) * k, (y1 - y) * k)), k, (y1 - y0) * k


def _fmt(v: float, precision: int) -> str:
    s = f"{v:.{precision}f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def _path(geom, T, precision) -> str:
    """Absolute first point, then relative lineto steps; one subpath per ring."""
    rings = []
    for poly in getattr(geom, "geoms", [geom]):
        if not isinstance(poly, Polygon) or poly.is_empty:
            continue
        for ring in [poly.exterior, *poly.interiors]:
            pts = []
            for x, y in ring.coords[:-1]:
                q = tuple(round(c, precision) for c in T(x, y))
                if not pts or q != pts[-1]:
                    pts.append(q)
            if len(pts) < 3:
                continue
            d = [f"M{_fmt(pts[0][0], precision)} {_fmt(pts[0][1], precision)}l"]
            steps = []
            for (ax, ay), (bx, by) in zip(pts, pts[1:]):
                steps.append(f"{_fmt(bx - ax, precision)} {_fmt(by - ay, precision)}")
            rings.append(d[0] + " ".join(steps) + "z")
    return "".join(rings).replace(" -", "-")


def _css(p: dict) -> str:
    """Default look. Each whole selector sits inside :where(), so its specificity is zero
    and any rule the app writes wins. Sizes are attributes, never here, so two maps on
    one page can't affect each other."""
    rules = [
        (".map-frame", f"fill:{p['sea']}"),
        (".map-neutral", f"fill:{p['neutral']};stroke:{p['line']};stroke-width:.3"),
        (".map-area", f"stroke:{p['line']};stroke-linejoin:round"),
        (".map-area--land", f"fill:{p['land']};stroke-width:.6"),
        (".map-area--sea", f"fill:{p['sea']};stroke-width:.4"),
        (".map-area--impassable", f"fill:{p['impassable']};stroke-width:.6"),
        (".map-area--coast", "fill:none;stroke:none;pointer-events:all"),
        (".map-label", f"fill:{p['line']};font-family:\"Plex Mono\",ui-monospace,monospace;"
                       "font-weight:500;text-anchor:middle;dominant-baseline:central;pointer-events:none"),
    ]
    return "".join(f":where(.map-root {sel}){{{body}}}" for sel, body in rules)


def render_svg(board, ref, anchors, *, title: str, style: str, label_size: float, coast_label_size: float,
               palette: dict | None = None, precision: int = 1) -> str:
    """label_size and coast_label_size are in viewBox units (the viewBox is 1000 wide)."""
    p = {**DEFAULT_PALETTE, **(palette or {})}
    T, k, view_h = _transform(board.frame)
    order = {"sea": 0, "land": 1, "impassable": 2, "coast": 3}
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {VIEW_W} {_fmt(view_h, precision)}" '
           f'class="map-root map-root--{style}" role="img" aria-labelledby="map-title">',
           f'<title id="map-title">{escape(title)}</title>',
           f"<style>{_css(p)}</style>",
           '<g id="backdrop">',
           f'<rect class="map-frame" x="0" y="0" width="{VIEW_W}" height="{_fmt(view_h, precision)}"/>']
    if not board.neutral.is_empty:
        out.append(f'<path class="map-neutral" fill-rule="evenodd" d="{_path(board.neutral, T, precision)}"/>')
    out.append('</g><g id="areas">')
    for a in sorted((a for a in ref.areas.values() if a.id in board.areas), key=lambda a: (order[a.kind], a.id)):
        extra = f' data-province="{a.province}"' if a.kind == "coast" else ""
        out.append(f'<path id="{a.id}" data-area="{a.id}" class="map-area map-area--{a.kind}" '
                   f'data-abbr="{escape(a.abbr)}"{extra} fill-rule="evenodd" d="{_path(board.areas[a.id], T, precision)}"/>')
    out.append(f'</g><g id="labels" aria-hidden="true" font-size="{_fmt(label_size, 2)}">')
    for a in sorted(ref.areas.values(), key=lambda a: a.id):
        if a.id not in anchors:
            continue
        x, y = T(*anchors[a.id].label)
        coast = a.kind == "coast"
        cls = "map-label map-label--coast" if coast else "map-label"
        size = f' font-size="{_fmt(coast_label_size, 2)}"' if coast else ""
        text = a.abbr if coast else a.abbr.upper()
        out.append(f'<text class="{cls}" x="{_fmt(x, precision)}" y="{_fmt(y, precision)}"{size}>{escape(text)}</text>')
    out.append("</g></svg>")
    return "\n".join(out) + "\n"


def anchors_json(board, anchors, *, precision: int = 1) -> dict:
    T, _, view_h = _transform(board.frame)
    pt = lambda v: [round(c, precision) for c in T(*v)] if v else None
    return {"viewBox": [0, 0, VIEW_W, round(view_h, precision)],
            "areas": {i: {k: pt(getattr(a, k)) for k in ("label", "unit", "sc") if getattr(a, k)}
                      for i, a in sorted(anchors.items())}}

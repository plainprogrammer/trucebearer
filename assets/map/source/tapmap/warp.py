"""Topology-preserving warps: monotonic axis stretches and radial magnifying lenses.

Each warp is a homeomorphism of the plane, so applying it to the authored inputs
before areas are cut keeps every adjacency exactly as authored.
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Sequence

import numpy as np
import shapely


def _check_increasing(knots, name):
    xs = [k[0] for k in knots]
    ys = [k[1] for k in knots]
    if len(knots) < 2 or any(b <= a for a, b in zip(xs, xs[1:])) or any(b <= a for a, b in zip(ys, ys[1:])):
        raise ValueError(f"{name} knots must be strictly increasing in both input and output")


def _interp(v, knots):
    xs = np.array([k[0] for k in knots], float)
    ys = np.array([k[1] for k in knots], float)
    out = np.interp(v, xs, ys)
    lo, hi = v < xs[0], v > xs[-1]
    out[lo] = ys[0] + (v[lo] - xs[0]) * (ys[1] - ys[0]) / (xs[1] - xs[0])
    out[hi] = ys[-1] + (v[hi] - xs[-1]) * (ys[-1] - ys[-2]) / (xs[-1] - xs[-2])
    return out


@dataclass(frozen=True)
class AxisWarp:
    """Independent piecewise-linear stretches of x and y; linear beyond the end knots."""
    knots_x: Sequence[tuple[float, float]]
    knots_y: Sequence[tuple[float, float]]

    def __post_init__(self):
        _check_increasing(self.knots_x, "x")
        _check_increasing(self.knots_y, "y")

    def __call__(self, x, y):
        return _interp(x, self.knots_x), _interp(y, self.knots_y)

    @property
    def scale(self) -> float:
        return 0.0


@dataclass(frozen=True)
class Lens:
    """r' = r (1 + s (1 - r/R)^2) inside radius R: centre magnified (1 + s), edge fixed.

    The radial derivative 1 + s (1 - u)(1 - 3u) stays positive only for -1 < s < 3.
    """
    center: tuple[float, float]
    radius: float
    strength: float

    def __post_init__(self):
        if not (-1 < self.strength < 3) or self.radius <= 0:
            raise ValueError("lens strength must be in (-1, 3) and radius positive")

    def __call__(self, x, y):
        cx, cy = self.center
        dx, dy = x - cx, y - cy
        r = np.hypot(dx, dy)
        u = np.clip(r / self.radius, 0, 1)
        f = 1 + self.strength * (1 - u) ** 2
        return cx + dx * f, cy + dy * f

    @property
    def scale(self) -> float:
        return self.radius


def apply(geom, warps: Sequence[AxisWarp | Lens], *, max_segment: float | None = None):
    """Densify, then map every coordinate through the warps in order."""
    if not warps:
        return geom
    if max_segment is None:
        radii = [w.scale for w in warps if w.scale]
        max_segment = min(radii) / 20 if radii else None
    if max_segment:
        geom = shapely.segmentize(geom, max_segment)

    def fn(x, y):
        for w in warps:
            x, y = w(x, y)
        return x, y

    return shapely.transform(geom, lambda x, y: fn(np.asarray(x, float), np.asarray(y, float)), interleaved=False)


@dataclass(frozen=True, eq=False)
class GridWarp:
    """A displacement field on a regular lattice, interpolated bilinearly.

    Lattice point (i, j) at (x0 + i*cx, y0 + j*cy) moves to (px[j, i], py[j, i]). Off the
    lattice, a point takes the displacement of the nearest lattice edge, so the warp stays
    continuous everywhere.
    """
    x0: float
    y0: float
    cx: float
    cy: float
    px: np.ndarray
    py: np.ndarray

    def __call__(self, x, y):
        from scipy.ndimage import map_coordinates
        ny, nx = self.px.shape
        J, I = np.mgrid[0:ny, 0:nx]
        dx = self.px - (self.x0 + I * self.cx)
        dy = self.py - (self.y0 + J * self.cy)
        coords = [(y - self.y0) / self.cy, (x - self.x0) / self.cx]
        return (x + map_coordinates(dx, coords, order=1, mode="nearest"),
                y + map_coordinates(dy, coords, order=1, mode="nearest"))

    @property
    def scale(self) -> float:
        return min(self.cx, self.cy) * 20  # densify to one segment per lattice cell


def _density_grid(areas, weights, xs, ys, background):
    import shapely as sh
    X, Y = np.meshgrid(xs, ys)
    rho = np.full(X.shape, np.nan)
    for k, g in areas.items():
        mask = sh.contains_xy(g, X, Y)
        rho[mask] = weights.get(k, 0) / g.area
    rho[np.isnan(rho)] = background
    return rho


def _diffuse(rho, n_steps_max=4000):
    """Gastner-Newman diffusion cartogram with reflecting edges.

    Tracks the lattice of cell corners (one more than cells each way) in cell-centre index
    units, so corners start at -0.5 .. n-0.5. The flow has no component across the edges,
    so corner points on an edge are held on it: the domain keeps its rectangle.
    """
    from scipy.fft import dctn, idctn
    from scipy.ndimage import map_coordinates
    ny, nx = rho.shape
    rt0 = dctn(rho, type=2, norm="ortho")
    kx = np.pi * np.arange(nx) / nx
    ky = np.pi * np.arange(ny) / ny
    k2 = ky[:, None] ** 2 + kx[None, :] ** 2
    J, I = np.mgrid[0:ny + 1, 0:nx + 1].astype(float)
    pi, pj = I - 0.5, J - 0.5
    left, right = I == 0, I == nx
    bottom, top = J == 0, J == ny
    # Start slightly diffused: a sharp density step otherwise gives a velocity
    # spike that a finite step can't follow, and the lattice folds.
    t = 2.0
    t_end = 12.0 / (np.pi / max(nx, ny)) ** 2

    def velocity(t, pj, pi):
        r = idctn(rt0 * np.exp(-k2 * t), type=2, norm="ortho")
        gj, gi = np.gradient(r)
        vj, vi = -gj / r, -gi / r
        # Ghost cells beyond each wall mirror the velocity, with the component across the
        # wall reversed, so it interpolates to exactly zero on the wall itself.
        vi = np.pad(vi, 1, mode="reflect")
        vj = np.pad(vj, 1, mode="reflect")
        vi[:, 0], vi[:, -1] = -vi[:, 1], -vi[:, -2]
        vj[0, :], vj[-1, :] = -vj[1, :], -vj[-2, :]
        coords = [pj + 1, pi + 1]
        uj = map_coordinates(vj, coords, order=1, mode="nearest")
        ui = map_coordinates(vi, coords, order=1, mode="nearest")
        ui[left | right] = 0.0  # no flow across the edges
        uj[bottom | top] = 0.0
        return uj, ui

    def hold(pj, pi):
        pi = np.clip(pi, -0.5, nx - 0.5)
        pj = np.clip(pj, -0.5, ny - 0.5)
        pi[left], pi[right] = -0.5, nx - 0.5
        pj[bottom], pj[top] = -0.5, ny - 0.5
        return pj, pi

    for _ in range(n_steps_max):
        vj, vi = velocity(t, pj, pi)
        vmax = float(np.max(np.hypot(vj, vi)))
        if t >= t_end or vmax < 1e-6:
            break
        dt = min(0.05 / vmax, t_end - t) if vmax > 0 else t_end - t
        mj, mi = hold(pj + 0.5 * dt * vj, pi + 0.5 * dt * vi)
        vj2, vi2 = velocity(t + 0.5 * dt, mj, mi)
        pj, pi = hold(pj + dt * vj2, pi + dt * vi2)
        t += dt
    return pi, pj


def cartogram(areas: dict, weights: dict, frame, *, n: int = 256, pad: float = 0.5, passes: int = 2,
              outside: float = 1.0) -> list:
    """Warps (one per pass) that make each area's size proportional to its weight.

    pad = 0: the lattice is the frame itself and the frame keeps its rectangle exactly.
    pad > 0: the lattice extends past the frame by that fraction each way, where the
    density is `outside` (1.0 = the mean), and the frame's outline may move.
    """
    warps = []
    current = dict(areas)
    minx, miny, maxx, maxy = frame.bounds
    w, h = maxx - minx, maxy - miny
    if pad:
        span = max(w, h) * (1 + 2 * pad)
        x0, y0 = (minx + maxx) / 2 - span / 2, (miny + maxy) / 2 - span / 2
        nx = ny = n
        cx = cy = span / n
    else:
        x0, y0 = minx, miny
        nx = n if w >= h else max(8, round(n * w / h))
        ny = n if h >= w else max(8, round(n * h / w))
        cx, cy = w / nx, h / ny
    xs = x0 + cx * (np.arange(nx) + 0.5)
    ys = y0 + cy * (np.arange(ny) + 0.5)
    total_w = sum(weights.get(k, 0) for k in areas)
    total_a = sum(g.area for g in areas.values())
    for k_pass in range(passes):
        # Normalise so the weighted areas keep the same total size, then take only part of
        # the remaining step this pass (1/3, 1/2, then all of it for three passes): one
        # full step against strong contrast squeezes cells flat against a fixed edge.
        scaled = {k: weights.get(k, 0) * total_a / total_w for k in current}
        alpha = 1.0 / (passes - k_pass)
        target = {k: g.area * (scaled[k] / g.area) ** alpha for k, g in current.items()}
        norm = sum(g.area for g in current.values()) / sum(target.values())
        target = {k: v * norm for k, v in target.items()}
        rho = _density_grid(current, target, xs, ys, background=outside)
        pi, pj = _diffuse(rho)
        gw = GridWarp(x0, y0, cx, cy, x0 + (pi + 0.5) * cx, y0 + (pj + 0.5) * cy)
        warps.append(gw)
        current = {k: apply(g, [gw]) for k, g in current.items()}
    return warps


def folded_cells(w: GridWarp) -> int:
    """Lattice cells turned inside out by the warp (should be zero)."""
    px, py = w.px, w.py
    # Corners in order around each cell; a cell is folded if any corner turns the wrong way.
    c = [(px[:-1, :-1], py[:-1, :-1]), (px[:-1, 1:], py[:-1, 1:]), (px[1:, 1:], py[1:, 1:]), (px[1:, :-1], py[1:, :-1])]
    bad = np.zeros(px[:-1, :-1].shape, bool)
    for k in range(4):
        (x0, y0), (x1, y1), (x2, y2) = c[k - 1], c[k], c[(k + 1) % 4]
        bad |= ((x1 - x0) * (y2 - y1) - (y1 - y0) * (x2 - x1)) <= 0
    return int(bad.sum())

import pytest
from shapely.geometry import box
from tapmap.validate import geometric_pairs
from tapmap.warp import AxisWarp, Lens, apply


def test_axis_warp_rejects_non_monotonic():
    with pytest.raises(ValueError):
        AxisWarp([(0, 0), (5, 5), (4, 6)], [(0, 0), (1, 1)])
    with pytest.raises(ValueError):
        AxisWarp([(0, 0), (5, 5)], [(0, 0), (1, 1), (2, 0.5)])


def test_lens_rejects_folding_strength():
    with pytest.raises(ValueError):
        Lens((0, 0), 10, 3.0)
    with pytest.raises(ValueError):
        Lens((0, 0), 10, -1.0)
    Lens((0, 0), 10, 2.9)


def test_lens_magnifies_centre_and_fixes_outside():
    lens = Lens((0, 0), 10, 1.0)
    small = apply(box(-0.1, -0.1, 0.1, 0.1), [lens])
    assert small.area == pytest.approx(0.04 * 4, rel=0.05)  # (1 + s)^2 at the centre
    far = box(20, 20, 21, 21)
    assert apply(far, [lens]).equals(far)


def test_warp_preserves_topology():
    grid = {f"{i}{j}": box(i, j, i + 1, j + 1) for i in range(5) for j in range(5)}
    warps = [AxisWarp([(0, 0), (2, 3), (5, 5)], [(0, 0), (3, 2), (5, 6)]),
             Lens((2.5, 2.5), 2.0, 1.5), Lens((3.5, 3.0), 1.5, 2.0)]
    warped = {k: apply(g, warps) for k, g in grid.items()}
    assert geometric_pairs(warped, 0.01) == geometric_pairs(grid, 0.01)


def test_cartogram_evens_out_areas():
    from tapmap.warp import cartogram
    frame = box(0, 0, 100, 100)
    areas = {"small": box(0, 0, 20, 100), "big": box(20, 0, 100, 100)}
    warps = cartogram(areas, {"small": 1, "big": 1}, frame, n=128, passes=2)
    after = {k: apply(g, warps).area for k, g in areas.items()}
    assert 0.8 < after["small"] / after["big"] < 1.25
    assert sum(after.values()) == pytest.approx(10_000, rel=0.03)


def test_cartogram_preserves_topology():
    from tapmap.warp import cartogram
    grid = {f"{i}{j}": box(i * 10, j * 10, i * 10 + 10, j * 10 + 10) for i in range(5) for j in range(5)}
    weights = {k: (6 if k in ("11", "12", "21") else 1) for k in grid}
    warps = cartogram(grid, weights, box(0, 0, 50, 50), n=96, passes=2)
    warped = {k: apply(g, warps) for k, g in grid.items()}
    assert all(g.is_valid for g in warped.values())
    assert geometric_pairs(warped, 0.01) == geometric_pairs(grid, 0.01)


def test_cartogram_does_not_fold_on_sharp_contrast():
    from tapmap.warp import cartogram, folded_cells
    frame = box(0, 0, 100, 100)
    areas = {"tiny": box(48, 48, 50, 50), "rest": frame.difference(box(48, 48, 50, 50))}
    warps = cartogram(areas, {"tiny": 1, "rest": 1}, frame, n=128, passes=3)
    assert all(folded_cells(w) == 0 for w in warps)


def test_fixed_boundary_cartogram_keeps_the_frame_rectangular():
    from tapmap.warp import cartogram
    frame = box(0, 0, 100, 60)
    areas = {"small": box(0, 0, 20, 60), "big": box(20, 0, 100, 60)}
    warps = cartogram(areas, {"small": 1, "big": 1}, frame, n=100, passes=2, pad=0)
    warped_frame = apply(frame, warps)
    assert warped_frame.hausdorff_distance(frame) < 1e-6
    after = {k: apply(g, warps).area for k, g in areas.items()}
    assert 0.8 < after["small"] / after["big"] < 1.25


def test_gridwarp_is_continuous_across_its_lattice_edge():
    from tapmap.warp import cartogram
    frame = box(0, 0, 100, 60)
    areas = {"small": box(0, 0, 20, 60), "big": box(20, 0, 100, 60)}
    (w,) = cartogram(areas, {"small": 1, "big": 1}, frame, n=100, passes=1, pad=0)
    import numpy as np
    inside = np.array(w(np.array([30.0]), np.array([0.001])))
    outside = np.array(w(np.array([30.0]), np.array([-0.001])))
    assert np.hypot(*(inside - outside)) < 0.01


def test_fixed_boundary_cartogram_does_not_fold_under_strong_contrast():
    from tapmap.warp import cartogram, folded_cells
    frame = box(0, 0, 100, 60)
    areas = {"vast": box(0, 0, 70, 60), "a": box(70, 0, 80, 60), "b": box(80, 0, 90, 60), "c": box(90, 0, 100, 60)}
    warps = cartogram(areas, {"vast": 0.05, "a": 1, "b": 1, "c": 1}, frame, n=100, passes=3, pad=0)
    assert all(folded_cells(w) == 0 for w in warps)
    after = {k: apply(g, warps).area for k, g in areas.items()}
    assert after["a"] > 3 * 600  # the small areas really grew

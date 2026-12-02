"""Natural Earth download (pinned and checksummed) and the board projection."""
from __future__ import annotations

import datetime as dt
import hashlib
import json
import urllib.request
from pathlib import Path

from pyproj import Transformer
from shapely.geometry import box, shape
import shapely
from shapely.ops import unary_union

NE_TAG = "v5.1.2"
NE_URL = "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/{tag}/geojson/{name}.geojson"
PROJ = "+proj=lcc +lat_0=50 +lon_0=15 +lat_1=40 +lat_2=60 +datum=WGS84 +units=m +no_defs"
# Board frame in projected metres: Portugal's Atlantic to Armenia, the Sahara's
# edge to the Barents Sea.
FRAME_BOUNDS = (-2_450_000.0, -1_950_000.0, 2_350_000.0, 2_550_000.0)

SOURCE = Path(__file__).resolve().parents[1]
DATA_DIR = SOURCE / "data"
LOCK = SOURCE / "SOURCES.lock"

_fwd = Transformer.from_crs("EPSG:4326", PROJ, always_xy=True)
_inv = Transformer.from_crs(PROJ, "EPSG:4326", always_xy=True)


def to_board(geom, *, inverse: bool = False):
    t = _inv if inverse else _fwd
    return shapely.transform(geom, lambda x, y: t.transform(x, y), interleaved=False)


def frame():
    return box(*FRAME_BOUNDS)


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _read_lock(lock: Path) -> dict[str, tuple[str, str, str]]:
    if not lock.exists():
        return {}
    out = {}
    for line in lock.read_text().splitlines():
        if line.strip() and not line.startswith("#"):
            fname, tag, digest, date = line.split()
            out[fname] = (tag, digest, date)
    return out


def fetch(names: list[str], data_dir: Path = DATA_DIR, lock: Path = LOCK) -> dict[str, Path]:
    """Download missing files, then verify each against the lock (or add it)."""
    data_dir.mkdir(parents=True, exist_ok=True)
    entries = _read_lock(lock)
    paths = {}
    for name in names:
        fname = f"{name}.geojson"
        path = data_dir / fname
        if not path.exists():
            urllib.request.urlretrieve(NE_URL.format(tag=NE_TAG, name=name), path)
        digest = _sha256(path)
        if fname in entries:
            if entries[fname][1] != digest:
                raise ValueError(f"{fname}: sha256 {digest} does not match SOURCES.lock")
        else:
            entries[fname] = (NE_TAG, digest, dt.date.today().isoformat())
        paths[name] = path
    lines = ["# file tag sha256 fetched  (Natural Earth, public domain; github.com/nvkelso/natural-earth-vector)"]
    lines += [f"{f} {t} {d} {date}" for f, (t, d, date) in sorted(entries.items())]
    lock.write_text("\n".join(lines) + "\n")
    return paths


def _load(name: str):
    path = DATA_DIR / f"{name}.geojson"
    feats = json.loads(path.read_text())["features"]
    return [(f["properties"], shape(f["geometry"])) for f in feats]


def load_land(scale: str = "50m", lon_lat_clip=(-45, 25, 75, 80)):
    """Natural Earth land, clipped to a lon/lat window, projected, clipped to the frame."""
    clip = box(*lon_lat_clip)
    geoms = [g.intersection(clip) for _, g in _load(f"ne_{scale}_land") if g.intersects(clip)]
    land = to_board(unary_union(geoms).buffer(0))
    return land.intersection(frame())


def load_lakes(names: list[str], scale: str = "50m"):
    """Named Natural Earth lakes, projected (subtracted from land by the builder)."""
    wanted = {n.lower() for n in names}
    geoms = [g for p, g in _load(f"ne_{scale}_lakes") if str(p.get("name", "")).lower() in wanted]
    return to_board(unary_union(geoms)) if geoms else None

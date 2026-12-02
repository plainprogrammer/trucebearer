import sys
from pathlib import Path
import pytest

SOURCE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SOURCE))


@pytest.fixture(scope="session")
def ref():
    from tapmap.mapdata import load_reference
    return load_reference(SOURCE / "reference" / "classic.yaml")

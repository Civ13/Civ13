"""Semantic DMI comparison helper independent of Pillow's PNG byte stream."""
import io
from pathlib import Path

from PIL import Image


def same_dmi(path, drawn_bytes):
    """Return True when path matches drawn_bytes in DMI metadata, size, and RGBA pixels."""
    path = Path(path)
    if not path.is_file():
        return False
    with Image.open(path) as existing, Image.open(io.BytesIO(drawn_bytes)) as drawn:
        existing_rgba = existing.convert("RGBA")
        drawn_rgba = drawn.convert("RGBA")
        if existing.info.get("Description") != drawn.info.get("Description"):
            return False
        return existing_rgba.size == drawn_rgba.size and existing_rgba.tobytes() == drawn_rgba.tobytes()

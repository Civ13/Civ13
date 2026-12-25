"""Offline unit tests for semantic DMI comparison (issue #9919)."""
import io
from pathlib import Path
import sys
import tempfile
import unittest

from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tests" / "sprites"))

from dmi_compare import same_dmi  # noqa: E402


def _make_dmi_bytes(pixels, description, *, size=(2, 2), compress_level=6, optimize=False):
    img = Image.new("RGBA", size)
    img.putdata(pixels)
    meta = PngImagePlugin.PngInfo()
    meta.add_text("Description", description, zip=True)
    buf = io.BytesIO()
    img.save(buf, format="PNG", pnginfo=meta, compress_level=compress_level, optimize=optimize)
    return buf.getvalue()


BASE_DESC = (
    "# BEGIN DMI\n"
    "version = 4.0\n"
    "\twidth = 2\n"
    "\theight = 2\n"
    "state = \"sample\"\n"
    "\tdirs = 1\n"
    "\tframes = 1\n"
    "# END DMI\n"
)
BASE_PIXELS = [
    (255, 0, 0, 255),
    (0, 255, 0, 128),
    (0, 0, 255, 255),
    (12, 34, 56, 0),
]


class TestDmiCompare(unittest.TestCase):
    def test_accepts_different_png_encoding_with_same_pixels_and_metadata(self):
        encoded_a = _make_dmi_bytes(BASE_PIXELS, BASE_DESC, compress_level=1, optimize=False)
        encoded_b = _make_dmi_bytes(BASE_PIXELS, BASE_DESC, compress_level=9, optimize=True)
        self.assertNotEqual(encoded_a, encoded_b, "fixture should produce different PNG byte streams")
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "sample.dmi"
            path.write_bytes(encoded_a)
            self.assertTrue(same_dmi(path, encoded_b))

    def test_rejects_pixel_difference(self):
        encoded_a = _make_dmi_bytes(BASE_PIXELS, BASE_DESC)
        changed = list(BASE_PIXELS)
        changed[0] = (254, 0, 0, 255)
        encoded_b = _make_dmi_bytes(changed, BASE_DESC)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "sample.dmi"
            path.write_bytes(encoded_a)
            self.assertFalse(same_dmi(path, encoded_b))

    def test_rejects_alpha_difference(self):
        encoded_a = _make_dmi_bytes(BASE_PIXELS, BASE_DESC)
        changed = list(BASE_PIXELS)
        changed[1] = (0, 255, 0, 129)
        encoded_b = _make_dmi_bytes(changed, BASE_DESC)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "sample.dmi"
            path.write_bytes(encoded_a)
            self.assertFalse(same_dmi(path, encoded_b))

    def test_rejects_metadata_difference(self):
        encoded_a = _make_dmi_bytes(BASE_PIXELS, BASE_DESC)
        other_desc = BASE_DESC.replace("frames = 1", "frames = 2")
        encoded_b = _make_dmi_bytes(BASE_PIXELS, other_desc)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "sample.dmi"
            path.write_bytes(encoded_a)
            self.assertFalse(same_dmi(path, encoded_b))

    def test_rejects_size_difference(self):
        encoded_a = _make_dmi_bytes(BASE_PIXELS, BASE_DESC, size=(2, 2))
        encoded_b = _make_dmi_bytes(BASE_PIXELS, BASE_DESC, size=(4, 1))
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "sample.dmi"
            path.write_bytes(encoded_a)
            self.assertFalse(same_dmi(path, encoded_b))

    def test_rejects_missing_file(self):
        encoded = _make_dmi_bytes(BASE_PIXELS, BASE_DESC)
        with tempfile.TemporaryDirectory() as tmp:
            self.assertFalse(same_dmi(Path(tmp) / "missing.dmi", encoded))


if __name__ == "__main__":
    unittest.main()

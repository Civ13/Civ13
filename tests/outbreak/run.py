"""The Outbreak mode on the full game source, headless.

    python3 tests/outbreak/run.py --byond-bin ~/byond-516.1694/byond/bin --output /fresh/dir [--part county people]

Compiles civ13.dme with maps/outbreak/outbreak.dmm and probe.dm and runs its
parts side by side on the full-size county, one gigabyte and a half of memory
each. The options are those of tests/streamed_ground/run.py.
"""
from __future__ import annotations

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "streamed_ground"))
import run as streamed  # noqa: E402

PARTS = ["county", "ways_out", "people", "dead", "limbs", "home", "lessons", "survivors", "decline", "pumps", "making", "cloth", "cars", "hits", "country", "camping", "yard", "rules", "seasons", "scenarios", "rope", "highway", "road_lines", "upstairs", "floors", "windows", "high_windows", "old_county"]
# "one_day" needs the map of the scenarios, so it runs on its own.
MAP = r"maps\outbreak\outbreak_scenario.dmm" if "one_day" in sys.argv else r"maps\outbreak\outbreak.dmm"


def build(byond_bin: Path, output: Path) -> Path:
    return streamed.build(byond_bin, output, MAP, r"tests\outbreak\probe.dm")


if __name__ == "__main__":
    sys.exit(streamed.main(__doc__, PARTS, 0, build, streamed.GUARDS + ("outbreak", "zombie_city")))

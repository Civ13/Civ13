"""Headless probe of what the station's wiring costs (developer evidence, not CI).

Runs tests/station_crew/power_load_probe.dm on the Station Crew map through the
Hunger Games probe's runner: how many cables the server walks in ten seconds of
the running round, which machines hold power, that a dead trunk is noticed, and
that no deck shows a picture of the deck above.

    python3 tests/station_crew/power_load_probe.py --byond-bin ~/byond-516.1694/byond/bin --output /fresh/dir
"""
import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("round_probe_runner", ROOT / "tests/hunger_games/native_probe.py")
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)
runner.MAP = "maps\\EFT\\station_crew.dmm"
runner.PROBE = "tests\\station_crew\\power_load_probe.dm"
runner.REQUIRED_CHECKS = ("decks", "walks", "power held", "dead grid")
runner.MODE_FILES = ("cables.dm", "power_conversion.dm", "modern_generation.dm", "batteries.dm", "civ_generation.dm")

if __name__ == "__main__":
    runner.main()

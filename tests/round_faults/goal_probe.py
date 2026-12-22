"""Headless probe of a goal on the football map (developer evidence, not CI).

Runs tests/round_faults/goal_probe.dm on maps/special/football.dmm through the
Hunger Games probe's runner: a kicked ball counts once, lies in the net where
nobody can take it, and is back on its spot three seconds later.

    python3 tests/round_faults/goal_probe.py --byond-bin ~/byond-516.1693/byond/bin --output /fresh/dir
"""
import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("round_probe_runner", ROOT / "tests/hunger_games/native_probe.py")
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)
runner.MAP = "maps\\special\\football.dmm"
runner.PROBE = "tests\\round_faults\\goal_probe.dm"
runner.REQUIRED_CHECKS = ("kicked goal", "dribbled goal", "saving")
runner.MODE_FILES = ("football.dm", "barracks_world.dm")

if __name__ == "__main__":
    runner.main()

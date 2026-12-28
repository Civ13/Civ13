"""Headless probe of saved football teams (developer evidence, not CI).

Runs tests/round_faults/team_probe.dm on maps/special/football.dmm through the
Hunger Games probe's runner: a new team and every other team keep their names
and kits in SQL/sports_teams.txt, a file that lost them is repaired, and the
campaign keeps its own two teams.

    python3 tests/round_faults/team_probe.py --byond-bin ~/byond-516.1694/byond/bin --output /fresh/dir
"""
import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("round_probe_runner", ROOT / "tests/hunger_games/native_probe.py")
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)
runner.MAP = "maps\\special\\football.dmm"
runner.PROBE = "tests\\round_faults\\team_probe.dm"
runner.REQUIRED_CHECKS = ("new team", "taken names", "damaged file", "campaign")
runner.MODE_FILES = ("football.dm",)

if __name__ == "__main__":
    runner.main()

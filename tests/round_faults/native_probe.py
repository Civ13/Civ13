"""Headless probe of round faults found while filming (developer evidence, not CI).

Runs tests/round_faults/native_probe.dm on the Wild West Battle Royale map
through the Hunger Games probe's runner: how long closing a zone holds the
server, that a gun' first rounds are cartridges, that a character without a
player can be equipped, and that a walking NPC keeps the football.

    python3 tests/round_faults/native_probe.py --byond-bin ~/byond-516.1693/byond/bin --output /fresh/dir
"""
import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("round_probe_runner", ROOT / "tests/hunger_games/native_probe.py")
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)
runner.MAP = "maps\\special\\battleroyale_wildwest.dmm"
runner.PROBE = "tests\\round_faults\\native_probe.dm"
runner.REQUIRED_CHECKS = ("zone closing", "zone light", "gun rounds", "revolvers", "clientless jobs", "football")
runner.MODE_FILES = ("shrinking_zone.dm", "prison.dm", "football.dm")

if __name__ == "__main__":
    runner.main()

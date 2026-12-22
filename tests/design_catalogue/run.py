"""Draws the ready designs `/civ design` picks from, each passed by the game's own checks (catalogue.dm).

Compiles the game without its maps around a small world, as tests/house_plans does, and runs it once.
The output directory gets designs.txt (one design in JSON a line) and rejects.txt (what the checks refused).
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'house_plans'))
import run as house  # noqa: E402

if __name__ == '__main__':
    house.main('tests/design_catalogue/catalogue.dm', 'PASS: design catalogue', ('designs.txt', 'rejects.txt', 'pages.txt', 'display.txt'), r'DESIGNS KEPT: (\d+)')

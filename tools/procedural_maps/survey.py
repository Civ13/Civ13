"""Coarse survey map of a barren world for the space probe console.

The mission console (code/modules/space/survey.dm) shows players a coarse map
of the barren world instead of a real game level, so a probe costs no world
memory. This module downsamples a generated world (bodies.py) into that map:
each survey cell covers cell_tiles x cell_tiles tiles and takes the most common
class among them. Ties go to the more hazardous class, so a ridge or ice sheet
is never hidden by plains around it. Nothing here launches the game.

Rows run south to north (row 0 is the world's y = 0).
"""
import json
from pathlib import Path

from .io import read_json

SCHEMA = "civ13-survey-map/1"
# The console draws about this many cells a side, whatever the world's size.
CELLS_WIDE = 40
# One character per class; the console reads the same table.
PLAIN, CRATER, CHANNEL, ICE, RIDGE = ".", "o", "~", "*", "^"
# Tie order: the earlier class wins a tie.
TIE_ORDER = (RIDGE, ICE, CHANNEL, CRATER, PLAIN)
LEGEND = {PLAIN: "plain", CRATER: "crater floor", CHANNEL: "channel", ICE: "ice", RIDGE: "ridge"}


def cell_tiles_for(width, height):
    """Tiles a survey cell covers, 5 or more (a lander's deck needs the room)."""
    return max(5, max(width, height) // CELLS_WIDE)


def survey_rows(rows, cell_tiles):
    """rows: one string a tile row; dark and bright ground count as plains."""
    if type(cell_tiles) is not int or not 1 <= cell_tiles <= 16:
        raise ValueError("SURVEY_CELL_TILES: 1..16")
    width, height = len(rows[0]) // cell_tiles, len(rows) // cell_tiles
    if not 8 <= width <= 64 or not 8 <= height <= 64:
        raise ValueError("SURVEY_SIZE: the survey map must be 8..64 cells a side")
    out = []
    for sy in range(height):
        line = []
        band = rows[sy * cell_tiles:(sy + 1) * cell_tiles]
        for sx in range(width):
            tiles = "".join(row[sx * cell_tiles:(sx + 1) * cell_tiles] for row in band)
            counts = {k: tiles.count(k) for k in TIE_ORDER[:-1]}
            counts[PLAIN] = len(tiles) - sum(counts.values())
            line.append(max(TIE_ORDER, key=lambda k: (counts[k], -TIE_ORDER.index(k))))
        out.append("".join(line))
    return out


def build(world, sha256, cell_tiles=None):
    """The survey map of a generated world whose hash is sha256."""
    config = world["config"]
    cell_tiles = cell_tiles or cell_tiles_for(config["width"], config["height"])
    rows = survey_rows(world["rows"], cell_tiles)
    if not any(PLAIN in r for r in rows):
        raise ValueError("SURVEY_NO_PLAINS: a probe needs somewhere to land")
    return {
        "schema": SCHEMA,
        "seed": config["seed"],
        "source_width": config["width"],
        "source_height": config["height"],
        "ir_sha256": sha256,
        "cell_tiles": cell_tiles,
        "width": len(rows[0]),
        "height": len(rows),
        "legend": LEGEND,
        "rows": rows,
    }


def text(data):
    return json.dumps(data, indent=1, sort_keys=True) + "\n"


def check(folder, survey_path, catalog_root=None):
    """Does a survey map belong to this generated world? The game asks the same
    question (survey_map_matches_bundle) before a crewed launch to that region."""
    from .bodies import verify
    data = read_json(Path(survey_path))
    if not isinstance(data, dict) or data.get("schema") != SCHEMA:
        raise ValueError("SURVEY_SCHEMA: not a survey map: " + str(survey_path))
    world_sha = verify(folder, catalog_root)["generation_result"]["ir_sha256"]
    survey_sha = str(data.get("ir_sha256", ""))
    return {"schema": SCHEMA, "matches": survey_sha.lower() == world_sha.lower(),
            "survey_ir_sha256": survey_sha, "bundle_ir_sha256": world_sha}

"""Expedition lands: a playable region map from a world-chart template.

The world chart (docs/world-chart.md) keeps one template per discovered land:
biome, land type, size, the coasts that face open water, features, resources
and a seed. This module turns a template into a generator configuration, runs
the relief generator (retrying with derived seeds when a candidate is
rejected), writes the playable layout and then dresses it for its biome
(land_dressing.py): the area, ground, trees, plants and rocks.

Ore richness and food density follow the size class: smaller lands are given
more stone and supply sites per land tile, larger lands more forage. The
template's ore richness and kinds, rare finds and game animals are written to
the land report for the slot world to apply on load
(code/modules/naval/land_resources.dm).

Same template, same land: everything depends on the template's seed. Nothing
here launches the game. Run it with `python3 -m tools.procedural_maps land`.
"""
import hashlib
import json
import re
from math import isqrt
import time
from copy import deepcopy
from pathlib import Path

from .bundle import write_bundle
from .configuration import relief_preset, validate_config
from .generator import generate
from .io import json_text, new_output
from .land_dressing import BIOMES, dress, skin_types
from .playable import (apply_elevation, elevation_profile, playable_layout,
                       verify_types, write_text, DEFAULT_LAPSE)
from .repo_source import read_source
from .source_audit import parse_classic
from .terrain_files import write_terrain_files
from .validator import MAX_SIDE, unchanged

LAND_VERSION = "civ13-expedition-land/4"
MAX_ATTEMPTS = 8
# A land's map is its surface alone, on level 1. The generator's solid rock
# level held a boulder on every tile: a 690 x 690 land booted at 1.3 GB and its
# save climbed past the 3 GB a 32-bit world can hold. Its underground is rock
# storeys of the surface instead (code/modules/multiz/storey_rock.dm), which
# add no level. The largest land measured this way is 690 x 690, so a
# land may not ask for more cells than this without a new measurement.
LAND_Z = 1
MEASURED_CELLS = 480000
SIZES = ("TINY", "SMALL", "MEDIUM", "LARGE", "MASSIVE")
LAND_TYPES = ("COASTAL_PLAIN", "RIVER_DELTA", "HIGHLANDS", "ARCHIPELAGO", "FJORD_COAST", "MARSH", "VOLCANIC_ISLE",
              "PLATEAU")
ISLAND_TYPES = ("ARCHIPELAGO", "VOLCANIC_ISLE")

# The slot world's map metadata (code/modules/persistence/expedition_land.dm).
EXPEDITION_METADATA = "/obj/map_metadata/nomads/expedition"
# Where the types a land can be dressed with are declared.
SKIN_SOURCES = tuple("code/game/" + path for path in (
    "area/caribbean.dm", "turfs/floor_types.dm", "turfs/flooring/flooring_premade.dm", "objects/structures/wild.dm",
    "objects/structures/rocks.dm")) + ("code/modules/ecology/wild_forage.dm", "code/modules/persistence/expedition_land.dm")
# Smaller lands: more stone and supply sites per land tile (ore); larger
# lands: more forage sites (fertility). Generator bounds: 1..100 and 0..70.
ORE_DENSITY = {"rich": [45, 65], "good": [30, 45], "fair": [10, 30], "thin": [8, 16], "poor": [5, 10]}
FERTILITY = {"poor": [6, 14], "thin": [10, 22], "fair": [10, 35], "good": [22, 42], "rich": [30, 50]}
SIDES = ("N", "S", "E", "W")


def template_errors(t):
    """Reasons a template cannot become a land, or [] when it can."""
    problems = []
    if type(t) is not dict:
        return ["a template is a JSON object"]
    if t.get("biome") not in BIOMES:
        problems.append("unknown biome")
    if t.get("land_type") not in LAND_TYPES:
        problems.append("unknown land type")
    if t.get("size") not in SIZES:
        problems.append("unknown size")
    for key in ("width", "height"):
        if type(t.get(key)) is not int or not 64 <= t[key] <= MAX_SIDE:
            problems.append(key + " must be 64..%d tiles" % MAX_SIDE)
    if all(type(t.get(key)) is int for key in ("width", "height")) and t["width"] * t["height"] > MEASURED_CELLS:
        problems.append("%d x %d is more than the %d cells a land has been measured to hold"
                        % (t["width"], t["height"], MEASURED_CELLS))
    coast = t.get("coast")
    if type(coast) is not list or not coast or not all(s in SIDES for s in coast):
        problems.append("a land needs at least one coast side (N, S, E or W)")
    if not isinstance(t.get("seed"), str) or not t["seed"]:
        problems.append("missing seed")
    resources = t.get("resources")
    if type(resources) is not dict or resources.get("ore") not in ORE_DENSITY or resources.get("fertility") not in FERTILITY:
        problems.append("resources need ore and fertility levels")
    features = t.get("features")
    if type(features) is not dict or type(features.get("ridges", 0)) is not int:
        problems.append("features must be an object")
    return problems


# Per land type: its character (what features the relief generator builds),
# mountain and hill shares of the land (percent), rivers (per mille of land),
# lake sites per 100,000 land tiles, wetland (percent of land) and how broken
# the coast is (1 smooth .. 3 ragged).
LAND_RELIEF = {
    "COASTAL_PLAIN": dict(character="PLAIN", mountain=[0, 1], hill=[5, 8], river=[14, 20], lakes=[6, 12], swamp=[0, 1], rough=2),
    "RIVER_DELTA": dict(character="DELTA", mountain=[0, 0], hill=[2, 5], river=[18, 26], lakes=[6, 12], swamp=[5, 9], rough=2),
    "HIGHLANDS": dict(character="HIGHLANDS", mountain=[13, 18], hill=[18, 24], river=[14, 20], lakes=[10, 16], lake_max=5, swamp=[0, 0], rough=2),
    "PLATEAU": dict(character="PLATEAU", mountain=[5, 7], hill=[8, 12], river=[10, 16], lakes=[6, 10], swamp=[0, 0], rough=1),
    "FJORD_COAST": dict(character="FJORDS", mountain=[14, 19], hill=[12, 17], river=[14, 20], lakes=[8, 14], swamp=[0, 0], rough=2),
    "MARSH": dict(character="MARSH", mountain=[0, 0], hill=[2, 4], river=[20, 28], lakes=[34, 48], lake_max=9, swamp=[16, 24], rough=3),
    "ARCHIPELAGO": dict(character="ISLES", mountain=[4, 7], hill=[8, 13], river=[10, 16], lakes=[10, 16], swamp=[0, 0], rough=3),
    "VOLCANIC_ISLE": dict(character="VOLCANO", mountain=[7, 11], hill=[14, 20], river=[12, 18], lakes=[6, 10], swamp=[0, 0], rough=2),
}
DRY_BIOMES = ("DESERT", "ICE_SHEET")


def island_count(t):
    """Islands for an island land: more on a larger map, as [lo, hi]."""
    side = isqrt(t["width"] * t["height"])
    room = max(1, t["width"] * t["height"] // 1600)      # the generator wants 1,600 tiles an island
    if t["land_type"] == "VOLCANIC_ISLE":
        low, high = (2, 4) if side < 400 else (4, 6)
    else:
        low = max(4, min(13, side // 50))
        high = min(16, low + 2)
    return [min(low, room), min(high, room)]


def land_config(t, attempt=0):
    """The generator configuration for one attempt at a template's land. Every
    share below is of the land's own area, so the same template rules hold at
    any size (tools/procedural_maps/relief_generator.py)."""
    seed = "%s/a%d" % (t["seed"], attempt)
    skin = BIOMES[t["biome"]]
    relief = LAND_RELIEF[t["land_type"]]
    islands = t["land_type"] in ISLAND_TYPES
    c = relief_preset(seed, t["width"], t["height"], sea_sides=tuple(sorted(set(t["coast"]))), islands=island_count(t) if islands else None,
                      character=relief["character"])
    layout = c["relief_layout"]
    ridges = max(0, min(3, t["features"].get("ridges", 0)))
    mountain = list(relief["mountain"])
    if t["land_type"] in ("COASTAL_PLAIN", "RIVER_DELTA", "MARSH"):
        # The chart's ridges count: 0 keeps the land flat, each ridge adds two percent.
        mountain = [ridges * 2, ridges * 2 + 1] if ridges else [0, 0]
    river, lakes = list(relief["river"]), list(relief["lakes"])
    if t["biome"] in DRY_BIOMES:
        river, lakes = [max(3, river[0] // 3), max(5, river[1] // 3)], [lakes[0] // 3, lakes[1] // 3]
    swamp = list(relief["swamp"])
    if t["biome"] == "SWAMP":
        swamp = [max(swamp[0], 8), max(swamp[1], 14)]
    layout.update(mountain_pct=mountain, hill_pct=list(relief["hill"]), river_permille=river, lakes_per_100k_land=lakes,
                  swamp_pct=swamp, lake_max_pct=relief.get("lake_max", 3), coast_roughness=relief["rough"], forest_pct=list(skin["forest"]), forest_density_pct=skin["thick"],
                  lone_trees_permille=skin["lone"],
                  river_max_half_width=1 if t["width"] * t["height"] < 250000 else 2)
    if islands:
        # Islands always have a shore belt: the mix keeps COAST and scales the rest.
        mix = {"COAST": 30}
        for name, share in skin["mix"].items():
            mix[name] = mix.get(name, 0) + share * 70 // 100
        mix[max(skin["mix"], key=skin["mix"].get)] += 100 - sum(mix.values())
        c["biome_mix_pct"] = mix
    else:
        c["biome_mix_pct"] = dict(skin["mix"])
    c["climate"] = dict(moisture_range=list(skin["moisture"]), temperature_c_range=list(skin["temperature"]))
    c["resources"]["density_per_1000_land_tiles"] = list(ORE_DENSITY[t["resources"]["ore"]])
    c["vegetation"]["suitable_site_density_pct"] = list(FERTILITY[t["resources"]["fertility"]])
    return c


def _share(seed, x, y, salt):
    digest = hashlib.sha256(("%s|%s|%d|%d|%s" % (LAND_VERSION, seed, x, y, salt)).encode()).digest()
    return int.from_bytes(digest[:8], "big") / 2 ** 64


def verify_skin_types(catalog_root=None):
    declared = set()
    for path in SKIN_SOURCES:
        declared.update(re.findall(r"^(/[\w/]+)\s*$", read_source(path, catalog_root).decode("utf-8"), re.M))
    missing = sorted((skin_types() | {EXPEDITION_METADATA}) - declared)
    if missing:
        raise ValueError("LAND_TYPE_MISSING: " + ", ".join(missing))
    return True


# Grove sites: every land that grows trees gets one grove the slot world
# grows in full when it seeds the map (code/modules/ecology/grove_sites.dm).
# The site is open ground near fresh water, as close to the middle of the
# land as it can be, so it is worth holding. Ice sheets grow none.
GROVE_SITE_RADIUS = 6
GROVE_LAND_SHARE = 0.8           # share of the site that must be dry ground
GROVE_WATER = (3, 12)            # water no closer than the first, within the second
GROVE_SKIP_BIOMES = ("ICE_SHEET",)


def _ground(recipe):
    """'land', 'water' or None (rock, void, anything a tree cannot stand on)."""
    turf = next((a.split("{")[0] for a in recipe.split(",") if a.startswith("/turf/")), "")
    if "water" in turf:
        return "water"
    if turf.startswith(("/turf/floor/grass", "/turf/floor/dirt", "/turf/floor/winter", "/turf/floor/beach/sand/desert")):
        return "land"
    return None


def choose_grove(layout, t, width, height, z):
    """The grove site [x, y, radius] for the land's map layout, or None."""
    if t["biome"] in GROVE_SKIP_BIOMES:
        return None
    r = GROVE_SITE_RADIUS
    land = [[0] * (width + 2) for _ in range(height + 2)]
    water = []
    for (x, y, level), recipe in layout.items():
        if level != z:
            continue
        kind = _ground(recipe)
        if kind == "land":
            land[y][x] = 1
        elif kind == "water":
            water.append((x, y))
    cells = [(x, y) for y in range(1, height + 1) for x in range(1, width + 1) if land[y][x]]
    if not cells:
        return None
    # Summed land counts, for the share of each square site that is dry ground.
    sums = [[0] * (width + 2) for _ in range(height + 2)]
    for y in range(1, height + 1):
        run = 0
        for x in range(1, width + 1):
            run += land[y][x]
            sums[y][x] = run + sums[y - 1][x]

    def land_in(x0, y0, x1, y1):
        x0, y0, x1, y1 = max(1, x0), max(1, y0), min(width, x1), min(height, y1)
        if x0 > x1 or y0 > y1:
            return 0
        return sums[y1][x1] - sums[y0 - 1][x1] - sums[y1][x0 - 1] + sums[y0 - 1][x0 - 1]

    # Steps to the nearest water, out to the far limit.
    far = GROVE_WATER[1]
    dist = {}
    frontier = list(water)
    for p in frontier:
        dist[p] = 0
    step = 0
    while frontier and step < far:
        step += 1
        nxt = []
        for x, y in frontier:
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if 1 <= nx <= width and 1 <= ny <= height and (nx, ny) not in dist:
                    dist[(nx, ny)] = step
                    nxt.append((nx, ny))
        frontier = nxt
    cx = sum(x for x, _ in cells) / len(cells)
    cy = sum(y for _, y in cells) / len(cells)
    need = GROVE_LAND_SHARE * (2 * r + 1) ** 2
    best = None
    for watered in (True, False):
        for x, y in cells:
            if land_in(x - r, y - r, x + r, y + r) < need:
                continue
            d = dist.get((x, y))
            if watered and (d is None or d < GROVE_WATER[0]):
                continue
            key = ((x - cx) ** 2 + (y - cy) ** 2, _share(t["seed"], x, y, "grove"))
            if best is None or key < best[0]:
                best = (key, x, y)
        if best:
            return [best[1], best[2], r]
    return None


def surface_level(doc, layout):
    """The land's map: the surface layer alone, on LAND_Z, with the map's
    metadata object moved onto it from wherever the projection put it."""
    z = doc["layers"]["SURFACE"]["native_z"]
    out = {}
    metadata = None
    for (x, y, level), recipe in layout.items():
        at = recipe.find(EXPEDITION_METADATA)
        if at >= 0 and metadata is None:
            end = at + len(EXPEDITION_METADATA)
            if recipe[end:end + 1] == "{":
                end = recipe.index("}", end) + 1
            metadata = (x, y, recipe[at:end])
            recipe = (recipe[:at] + recipe[end + 1:]) if recipe[end:end + 1] == "," else recipe[:at].rstrip(",")
        if level == z:
            out[(x, y, LAND_Z)] = recipe
    if metadata is None:
        raise ValueError("LAND_METADATA")
    x, y, atom = metadata
    out[(x, y, LAND_Z)] = atom + "," + out[(x, y, LAND_Z)]
    return out


def build_land(t, out, catalog_root=None, lapse=DEFAULT_LAPSE, full_bundle=False):
    """Generates the land for template t into the new folder out: the
    generator's seed manifest and preview (bundle/), the region map
    (land.dmm) and a report (land.json). full_bundle also keeps the typed IR
    and sidecar, which `verify` and `playable` read. Returns the report."""
    problems = template_errors(t)
    if problems:
        raise ValueError("LAND_TEMPLATE: " + "; ".join(problems))
    verify_types(catalog_root, "native")
    verify_skin_types(catalog_root)
    folder = new_output(Path(out), True)
    started = time.monotonic()
    rejected = []
    for attempt in range(MAX_ATTEMPTS):
        config = land_config(t, attempt)
        errors = validate_config(config)
        if errors:
            raise ValueError("LAND_CONFIG: " + json.dumps(errors))
        result = generate(config)
        if result["document"] is not None:
            break
        rejected.append({"attempt": attempt, "reasons": result.get("reasons", [])})
    else:
        raise ValueError("LAND_REJECTED: no candidate in %d attempts: %s" % (MAX_ATTEMPTS, json.dumps(rejected[-1:])))
    generated = time.monotonic()
    doc = result["document"]
    # The generator has just validated and hashed this document; nothing below changes it.
    with unchanged(doc, [], result["manifest"]["generation_result"]["ir_sha256"]):
        write_bundle(new_output(folder / "bundle", True), result["document"], result["manifest"], catalog_root, True, fresh=True,
                     light=not full_bundle)
        layout, counts = playable_layout(doc, "native")
        placed = dress(doc, layout, t["biome"], t["seed"], result["sketch"])
        profile = elevation_profile(doc, lapse, {"SURFACE": LAND_Z})
        apply_elevation(layout, profile, EXPEDITION_METADATA)
        layout = surface_level(doc, layout)
        grove = choose_grove(layout, t, doc["width"], doc["height"], LAND_Z)
        text = write_text(doc, layout, (LAND_Z,))
        _, parsed, dims = parse_classic(text, (LAND_Z,))
        if parsed != layout or dims != [[doc["width"], doc["height"], LAND_Z]]:
            raise ValueError("LAND_LAYOUT_MISMATCH")
        (folder / "land.dmm").write_text(text, encoding="utf-8", newline="\n")
        terrain = write_terrain_files(folder, doc, layout, LAND_Z)
    finished = time.monotonic()
    report = {
        "schema": LAND_VERSION,
        "template": deepcopy(t),
        "attempt": attempt,
        "rejected": rejected,
        "profile": doc["profile"],
        "width": doc["width"],
        "height": doc["height"],
        "area": BIOMES[t["biome"]]["area"],
        "dmm_sha256": hashlib.sha256(text.encode()).hexdigest(),
        "starts": len(doc["starts"]),
        "supplies": dict(sorted(counts.items())),
        # Every plant and rock on the land: the world adds none of its own at the start.
        "planted": True,
        "placed": placed,
        "features": {k: v for k, v in result["sketch"].items() if k != "lava"},
        # Grown by the slot world when it seeds the map: [[x, y, radius]].
        "groves": [grove] if grove else [],
        # Hill levels, river currents and flood reaches beside the map (terrain_files.py).
        "terrain": terrain,
        # Applied by the slot world, not placed in the map (docs/expedition-lands.md).
        "slot_world": {"ore": t["resources"]["ore"], "ores": t["resources"].get("ores", []), "rare": t["resources"].get("rare", []),
                       "game": t["resources"].get("game", [])},
        "seconds": {"generate": round(generated - started, 2), "total": round(finished - started, 2)},
    }
    (folder / "land.json").write_text(json_text(report), encoding="utf-8", newline="\n")
    return report

"""What a land's ground and plants look like, tile by tile.

The relief generator decides where the sea, hills, rivers and woods are; this
module gives the surface its biome: the area (which sets the in-game climate),
the ground underfoot, the kinds of tree and the plants and rocks between them.
Ground and plants come in patches from smooth noise, never one flat colour and
never evenly scattered:

- hills are bare in places, not brown all over; rocks lie at the foot of cliffs;
- tall grass stands in meadows, bushes and ferns along and under the woods,
  flowers in glades;
- a desert is green round its water, a savanna's grass is dry away from it, and
  a volcano has dark beaches and tongues of old lava.

A dressed land has all its plants, so its world does not scatter more over it
when it starts (`planted` in the land report, expedition_land.dm).
"""
from .dmm_export import TREES
from .land_noise import Fields, mix
from .playable import BUSH, ROCK, SURFACE_AREA, TALL_GRASS
from .validator import stable_u64

DRESSING_VERSION = "civ13-land-dressing/1"
GRASS, DIRT, SAND = "/turf/floor/grass", "/turf/floor/dirt", "/turf/floor/beach/sand"
DRY_GRASS, JUNGLE_GRASS = "/turf/floor/grass/jungle/savanna", "/turf/floor/grass/jungle"
SNOW, SNOW_GRASS, SNOW_DIRT = "/turf/floor/winter", "/turf/floor/winter/grass", "/turf/floor/dirt/winter"
JUNGLE_DIRT, DUST = "/turf/floor/dirt/jungledirt", "/turf/floor/dirt/dust"
DESERT_SAND, DARK_SAND = "/turf/floor/beach/sand/desert", "/turf/floor/beach/sand/dark"
LAVA_GROUND = "/turf/floor/dirt/dry_lava"
OAK, PINE = "/obj/structure/wild/tree/live_tree", "/obj/structure/wild/tree/live_tree/pine"
DEAD, CACTUS = "/obj/structure/wild/tree/dead_tree", "/obj/structure/wild/tree/cactus"
PALM, ACACIA = "/obj/structure/wild/palm", "/obj/structure/wild/jungle/acacia"
JUNGLE, BIG_JUNGLE, BAMBOO = "/obj/structure/wild/jungle", "/obj/structure/wild/largejungle", "/obj/structure/wild/bamboo"
FERN, FLOWERS = "/obj/structure/wild/fern", "/obj/structure/wild/flowers"
JUNGLE_BUSH, DRY_TUFT, SNOW_BUSH = "/obj/structure/wild/junglebush", "/obj/structure/wild/tallgrass2", "/obj/structure/wild/smallbush/winter"
BOULDER = "/obj/structure/wild/rock/basalt"

# Per biome. area: its climate in play. ground: the common ground; bare: the
# ground of bare patches and hills; dry: the ground of its dry bands; shore:
# its beaches. bare_from: noise above this is bare. trees: kind and weight;
# clump: a kind that stands in thickets of its own. forest, thick, lone: the
# share of plantable land under woods (percent), the trees in the thick of
# them (percent of tiles) and lone trees elsewhere (per mille). meadow, under,
# open: plants of the meadows, of the woods and of open ground, each a list of
# (kind, per mille of tiles).
BIOMES = {
    "ICE_SHEET": dict(area="/area/caribbean/nomads/ice", ground=SNOW, bare=SNOW_DIRT, dry=SNOW, shore=SNOW, bare_from=0.62,
                      trees=((PINE, 7), (DEAD, 3)), clump=None, forest=(1, 3), thick=12, lone=2,
                      meadow=(), under=((SNOW_BUSH, 40),), open=((SNOW_BUSH, 6),),
                      mix={"STEPPE": 100}, moisture=[20, 50], temperature=[-40, -5]),
    "TUNDRA": dict(area="/area/caribbean/nomads/tundra", ground=SNOW_GRASS, bare=SNOW_DIRT, dry=SNOW, shore=SAND, bare_from=0.34,
                   trees=((PINE, 9), (DEAD, 1)), clump=None, forest=(8, 14), thick=26, lone=5,
                   meadow=((SNOW_BUSH, 90),), under=((SNOW_BUSH, 80), (BUSH, 30)), open=((SNOW_BUSH, 20), (BUSH, 8)),
                   mix={"STEPPE": 70, "TEMPERATE": 30}, moisture=[20, 60], temperature=[-25, 10]),
    "BOREAL": dict(area="/area/caribbean/nomads/taiga", ground=GRASS, bare=DIRT, dry=GRASS, shore=SAND, bare_from=0.42,
                   trees=((PINE, 17), (OAK, 2), (DEAD, 1)), clump=None, forest=(56, 68), thick=50, lone=22,
                   meadow=((TALL_GRASS, 240), (BUSH, 40)), under=((FERN, 70), (BUSH, 60)), open=((BUSH, 30), (TALL_GRASS, 20)),
                   mix={"TEMPERATE": 70, "STEPPE": 30}, moisture=[40, 80], temperature=[-15, 18]),
    "TEMPERATE_FOREST": dict(area="/area/caribbean/nomads/forest", ground=GRASS, bare=DIRT, dry=GRASS, shore=SAND, bare_from=0.42,
                             trees=((OAK, 1),), clump=PINE, forest=(46, 58), thick=46, lone=22,
                             meadow=((TALL_GRASS, 280), (FLOWERS, 50), (BUSH, 30)), under=((FERN, 90), (BUSH, 60), (TALL_GRASS, 25)),
                             open=((BUSH, 34), (TALL_GRASS, 26), (FLOWERS, 6)),
                             mix={"TEMPERATE": 80, "LUSH": 20}, moisture=[45, 85], temperature=[0, 28]),
    "GRASSLAND": dict(area="/area/caribbean/nomads", ground=GRASS, bare=DIRT, dry=GRASS, shore=SAND, bare_from=0.46,
                      trees=((OAK, 1),), clump=None, forest=(10, 16), thick=38, lone=8,
                      meadow=((TALL_GRASS, 340), (FLOWERS, 50)), under=((FERN, 40), (BUSH, 80)), open=((TALL_GRASS, 60), (BUSH, 24), (FLOWERS, 6)),
                      mix={"STEPPE": 60, "TEMPERATE": 40}, moisture=[25, 60], temperature=[0, 30]),
    "DESERT": dict(area="/area/caribbean/nomads/desert", ground=DESERT_SAND, bare=DUST, dry=DESERT_SAND, shore=DESERT_SAND, bare_from=0.24,
                   trees=((CACTUS, 1),), clump=None, forest=(2, 4), thick=22, lone=5,
                   meadow=((DRY_TUFT, 60),), under=((DRY_TUFT, 60),), open=((DRY_TUFT, 10), (BUSH, 6), (DEAD, 2)),
                   mix={"DESERT": 70, "ARID": 30}, moisture=[0, 25], temperature=[15, 45]),
    "SAVANNA": dict(area="/area/caribbean/nomads/forest/savanna", ground=DRY_GRASS, bare=DUST, dry=DRY_GRASS, shore=SAND, bare_from=0.36,
                    trees=((ACACIA, 1),), clump=None, forest=(12, 18), thick=20, lone=12,
                    meadow=((TALL_GRASS, 330),), under=((BUSH, 60), (TALL_GRASS, 80)), open=((TALL_GRASS, 70), (BUSH, 22), (JUNGLE_BUSH, 4)),
                    mix={"ARID": 50, "STEPPE": 50}, moisture=[20, 50], temperature=[18, 38]),
    "RAINFOREST": dict(area="/area/caribbean/nomads/forest/Jungle", ground=JUNGLE_GRASS, bare=JUNGLE_DIRT, dry=JUNGLE_GRASS, shore=SAND,
                       bare_from=0.30, trees=((JUNGLE, 8), (BIG_JUNGLE, 1), (PALM, 1)), clump=BAMBOO, forest=(74, 84), thick=54, lone=40,
                       meadow=((TALL_GRASS, 240), (FLOWERS, 30)), under=((FERN, 100), (JUNGLE_BUSH, 90), (BUSH, 30)),
                       open=((JUNGLE_BUSH, 30), (TALL_GRASS, 60), (BUSH, 30), (FLOWERS, 8)),
                       mix={"LUSH": 80, "TEMPERATE": 20}, moisture=[70, 100], temperature=[20, 35]),
    "SWAMP": dict(area="/area/caribbean/nomads/forest/Jungle", ground=JUNGLE_GRASS, bare=JUNGLE_DIRT, dry=JUNGLE_GRASS, shore=JUNGLE_DIRT,
                  bare_from=0.16, trees=((JUNGLE, 6), (DEAD, 2), (PALM, 1)), clump=BAMBOO, forest=(44, 56), thick=36, lone=26,
                  meadow=((TALL_GRASS, 330),), under=((FERN, 110), (JUNGLE_BUSH, 70)), open=((TALL_GRASS, 90), (JUNGLE_BUSH, 30)),
                  mix={"LUSH": 100}, moisture=[80, 100], temperature=[15, 32]),
}
_GENERATED_TREES = set(TREES.values())
_GENERATED_PLANTS = {TALL_GRASS, BUSH}
_NEAR = ((1, 0), (-1, 0), (0, 1), (0, -1))


def skin_types():
    """Every type a dressing can place."""
    found = {LAVA_GROUND, DARK_SAND, BOULDER, ROCK, GRASS}
    for skin in BIOMES.values():
        found.update((skin["area"], skin["ground"], skin["bare"], skin["dry"], skin["shore"]))
        found.update(kind for kind, _ in skin["trees"] + skin["meadow"] + skin["under"] + skin["open"])
        found.update([skin["clump"]] if skin["clump"] else [])
    return found


def _pick(options, roll):
    """The first of options ((kind, weight), ...) whose share of the total roll falls in."""
    roll %= sum(weight for _, weight in options)
    for kind, weight in options:
        if roll < weight:
            return kind
        roll -= weight


def _spread(sources, width, height, limit):
    """Steps to the nearest source tile, out to limit, as a dict."""
    found = {p: 0 for p in sources}
    front = list(sources)
    for step in range(1, limit + 1):
        reached = []
        for x, y in front:
            for dx, dy in _NEAR:
                q = (x + dx, y + dy)
                if q not in found and 0 <= q[0] < width and 0 <= q[1] < height:
                    found[q] = step
                    reached.append(q)
        front = reached
    return found


def dress(doc, layout, biome, seed, sketch):
    """Rewrites the surface tiles of layout for biome. Returns counts of what it placed."""
    skin = BIOMES[biome]
    z = doc["layers"]["SURFACE"]["native_z"]
    cells = doc["layers"]["SURFACE"]["cells"]
    width, height = doc["width"], doc["height"]

    def draw(stage, x=0, y=0):
        return stable_u64(seed, DRESSING_VERSION, "", "", stage, "SURFACE", x, y)

    fields = Fields(width, height, draw)
    bare, meadow, clump = fields.warped("bare", 13), fields.warped("meadow", 17), fields.warped("clump", 15)
    salt, kind_salt, rock_salt = draw("plants"), draw("kinds"), draw("rocks")
    lava = {tuple(p) for p in sketch["lava"]}
    dark = sketch["volcano"] is not None
    reach = 4 if biome == "DESERT" else 3
    watered = _spread([(x, y) for y, row in enumerate(cells) for x, c in enumerate(row) if c["water"] in ("LAKE", "RIVER")],
                      width, height, reach) if biome in ("DESERT", "SAVANNA") else {}
    scree = _spread([(x, y) for y, row in enumerate(cells) for x, c in enumerate(row) if c["terrain"] == "MOUNTAIN"], width, height, 3)
    starts = {(x, y) for x, y, _ in doc["starts"]}
    counts = {}

    def shaded(x, y):
        return sum(cells[yy][xx]["tree"] != "NONE" for yy in range(max(0, y - 1), min(height, y + 2))
                   for xx in range(max(0, x - 1), min(width, x + 2))) >= 2

    for y, row in enumerate(cells):
        for x, c in enumerate(row):
            key = (x + 1, y + 1, z)
            recipe = layout[key]
            if c["water"] != "NONE" or c["terrain"] == "MOUNTAIN":
                layout[key] = recipe.replace(SURFACE_AREA, skin["area"])
                continue
            i = y * width + x
            atoms = recipe.split(",")
            here = [a for a in atoms if a.startswith("/obj/")]
            placed = [a for a in here if a.split("{")[0] not in _GENERATED_TREES and a not in _GENERATED_PLANTS]
            roughness = bare[i] + (0.30 if c["terrain"] == "HILL" else 0.0) + mix(rock_salt, i) % 100 * 0.0012
            oasis = biome == "DESERT" and (x, y) in watered and watered[(x, y)] <= reach - (bare[i] > 0.1)
            if (x, y) in lava:
                turf = LAVA_GROUND
            elif c["terrain"] == "BEACH":
                turf = DARK_SAND if dark and skin["shore"] == SAND else skin["shore"]
            elif oasis:
                turf = GRASS
            elif biome == "SAVANNA" and (x, y) in watered and bare[i] < 0.2:
                turf = GRASS
            elif roughness > skin["bare_from"]:
                turf = skin["bare"]
            else:
                turf = skin["dry"] if c["biome"] in ("ARID", "DESERT") or biome == "TUNDRA" and roughness < -0.42 else skin["ground"]
            roll = mix(salt, i)
            if c["tree"] != "NONE":
                if oasis or c["tree"] == "PALM":
                    tree = PALM
                elif skin["clump"] and clump[i] > 0.48 and roll % 5:
                    tree = skin["clump"]
                else:
                    tree = _pick(skin["trees"], mix(kind_salt, i))
                placed.append(tree)
            elif not placed and (x, y) not in starts and (x, y) not in lava:
                far = scree.get((x, y))
                chance = roll % 1000
                if c["terrain"] == "BEACH":
                    options = ((ROCK, 14), (BOULDER, 4)) if bare[i] > 0.25 else ()
                elif far is not None and far <= 3:
                    options = ((ROCK, 150 // far), (BOULDER, 60 // far))
                elif shaded(x, y):
                    options = skin["under"]
                elif oasis:
                    options = ((TALL_GRASS, 200), (BUSH, 40), (PALM, 45))
                elif turf == skin["bare"] and turf != skin["ground"]:
                    options = ((ROCK, 34), (BOULDER, 7), (BUSH, 12))
                elif meadow[i] > 0.26:
                    options = skin["meadow"]
                else:
                    options = skin["open"] + ((ROCK, 7), (BOULDER, 2))
                for kind, share in options:
                    if chance < share:
                        placed.append(kind)
                        break
                    chance -= share
            for atom in placed:
                name = atom.split("{")[0]
                counts[name] = counts.get(name, 0) + 1
            layout[key] = ",".join(placed + [turf, skin["area"]])
    return dict(sorted(counts.items()))

"""Station Crew draft map generator. No runtime hooks; nothing selects this map.

Writes maps/WIP/station_crew_levels.dmm: a first-draft orbital station for the
planned "Station Crew" round mode, authored as five z-levels for review:

  z1 Deck 1 - Engineering and Supply
  z2 Maintenance level A (its own storey between Deck 1 and Deck 2)
  z3 Deck 2 - Main deck
  z4 Maintenance level B (between Deck 2 and Deck 3)
  z5 Deck 3 - Command and crew

Every level shares one hull footprint (a chamfered box with a west wing, a
forked east wing and north/south bulges; the maintenance storeys keep the box
only). Two turbolift shafts, two stairwells and six Jefferies tube shafts sit
at the same x,y on every level. Only existing Civ13 types are used; rooms are
named through the area name.

  python3 tests/station_crew/build_map.py            # write the map
  python3 tests/station_crew/build_map.py --check    # fail if the map is stale
  python3 tests/station_crew/build_map.py --label DIR  # label renders in DIR (needs Pillow)

The generator itself is standard library only. --label draws room names and a
legend over byond-devtools renders named level-N-*.png in DIR.
"""
from __future__ import annotations

import argparse
import sys
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAP_PATH = ROOT / "maps/WIP/station_crew_levels.dmm"
W, H = 120, 100

LEVELS = {
    1: ("Deck 1", "Deck 1 - Engineering and Supply", "level-1-deck-1-engineering-supply"),
    2: ("Maint A", "Maintenance level A (between Deck 1 and Deck 2)", "level-2-maintenance-a"),
    3: ("Deck 2", "Deck 2 - Main deck", "level-3-deck-2-main"),
    4: ("Maint B", "Maintenance level B (between Deck 2 and Deck 3)", "level-4-maintenance-b"),
    5: ("Deck 3", "Deck 3 - Command and crew", "level-5-deck-3-command"),
}
DECKS = (1, 3, 5)

# ---------------------------------------------------------------- palette
SPACE = "/turf/floor/space/orbit"
SPACE_AREA = "/area/caribbean/nomads/orbit"
ROOM_AREA = "/area/caribbean/roofed"
HULL = "/turf/wall/habitat_shell"
BULK = "/turf/wall/sub_bulkhead"
SHIELD = "/turf/wall/sub_bulkhead/sub_shielding"
STEEL = "/turf/floor/plating/steel"
DARK = "/turf/floor/plating/marble/grid"  # security and secure rooms
SHAFT = "/turf/floor/plating"
CONCRETE = "/turf/floor/plating/concrete"
BLUE = "/turf/floor/carpet/bluecarpet"
SCI = "/turf/floor/plating/marble/decorative_tile"
WHITE = "/turf/floor/plating/white"
PLATING = "/turf/floor/habitat"  # industrial deck grating
GRID = "/turf/floor/habitat"
CARPET = "/turf/floor/carpet"
WOOD = "/turf/floor/wood"
MARBLE = "/turf/floor/plating/marble/tile"
MGRID = "/turf/floor/plating/marble/grid"
BLACKM = "/turf/floor/plating/marble/black"
GRASS = "/turf/floor/grass"

DOORS = {
    "std": "/obj/structure/simple_door/iron",
    "double": "/obj/structure/simple_door/key_door/anyone/doubledoor",
    "hatch": "/obj/structure/simple_door/habitat_hatch",
    "sec": "/obj/structure/simple_door/key_door/anyone/high_sec",
    "cell": "/obj/structure/simple_door/cell",
    "blast": "/obj/structure/simple_door/blast",
}
DOCK = "/obj/structure/docking_port"
LIFT = "/obj/structure/lift_platform/iron"
LIFT_CALL = "/obj/structure/lift_call/button"
STAIR_UP = "/obj/structure/multiz/ladder/ww2/stairsup"
STAIR_DOWN = "/obj/structure/multiz/ladder/ww2/stairsdown"
LADDER_UP = "/obj/structure/multiz/ladder/ww2/up"
LADDER_DOWN = "/obj/structure/multiz/ladder/ww2"
TRUSS = "/obj/structure/orbit_truss"
RADIATOR = '/obj/structure/props/radiator{name = "radiator panel"}'

TABLE = "/obj/structure/table/modern"
RTABLE = "/obj/structure/table/modern/retable"
GTABLE = "/obj/structure/table/glass"
WTABLE = "/obj/structure/table/wood"
RACK = "/obj/structure/table/rack"
SHELF = "/obj/structure/table/rack/shelf"
CHAIR = "/obj/structure/bed/chair"
BED = "/obj/structure/bed"
BUNK = "/obj/structure/bed/bunk"
ROLLER = "/obj/structure/bed/roller"
SOFA = "/obj/structure/bed/sofa"
LOCKER = "/obj/structure/closet"
CABINET = "/obj/structure/closet/cabinet"
CRATE = "/obj/structure/closet/crate"
FRIDGE = "/obj/structure/closet/fridge"
MEDCAB = "/obj/structure/closet/chemical"
WARDROBE = "/obj/structure/closet/wardrobe"
DECKLOCKER = "/obj/structure/closet/deck_locker"
SAFE = "/obj/structure/safe"
FILING = "/obj/structure/filingcabinet"
BOOKS = "/obj/structure/bookcase"
PLANT = "/obj/structure/potted_plant"
CONSOLE = "/obj/structure/machinery/sub_control"
RADAR = "/obj/structure/machinery/sub_control/radar_panel"
HELM = "/obj/structure/machinery/sub_control/maneuver_panel"
RADIO = "/obj/structure/machinery/sub_control/radio_console"
MAPDISP = "/obj/structure/machinery/sub_control/map_display"
REACTOR_PANEL = "/obj/structure/machinery/sub_control/reactor_panel"
ORBIT_CONSOLE = "/obj/structure/orbit_console"
DESKTOP = "/obj/structure/computer/nopower"
LABCOMP = "/obj/structure/props/computerprops/lab"
RESCOMP = "/obj/structure/props/computerprops/research"
TERMINAL = "/obj/structure/props/computerprops/terminal"
SERVER = "/obj/structure/props/server"
SERVER_COMM = "/obj/structure/props/server/comm"
SERVER_CPU = "/obj/structure/props/server/processor"
VESSEL = '/obj/structure/reactor_core/compact{name = "thorium molten-salt reactor vessel"}'
TURBINE = "/obj/structure/civ_generator/steam_turbine"
PUMP = "/obj/structure/machinery/sub_physical/coolant_pump"
HEATEX = '/obj/structure/life_support/radiator{name = "salt-to-salt heat exchanger"}'
DRAINTANK = '/obj/structure/machinery/sub_physical/fuel_storage{name = "fuel salt drain tank"}'
SALTTANK = '/obj/structure/machinery/sub_physical/fuel_storage{name = "coolant salt tank"}'
FUELPROC = "/obj/structure/reactor_fuel_processor"
FUELBENCH = "/obj/structure/fuel_fabrication_bench"
SCRUBBER = "/obj/structure/life_support/scrubber"
ELECTRO = "/obj/structure/life_support/electrolyser"
RECYCLER = "/obj/structure/life_support/water_recycler"
RECLAIM = "/obj/structure/life_support/oxygen_reclaimer"
AIRFILTER = "/obj/structure/air_filter"
DUCT = "/obj/structure/machinery/sub_physical/vent_duct"
BATTERY = "/obj/structure/battery/lithium_ion"
FUELCELL = "/obj/structure/civ_generator/fuel_cell"
ISOTOPE = "/obj/structure/civ_generator/isotope"
TRANSFORMER = "/obj/structure/civ_generator/power_converter"
GYRO = "/obj/structure/orbit_gyroscope"
RCS = "/obj/structure/orbit_rcs_jets"
DRILL = "/obj/structure/drill"
FORKLIFT = "/obj/structure/machinery/forklift"
CONVEYOR = "/obj/machinery/conveyor"
ANVIL = "/obj/structure/anvil/steel"
OPTABLE = "/obj/structure/optable"
MEDBED = "/obj/structure/medicalbed"
IV = "/obj/structure/iv_drip"
DIVIDER = "/obj/structure/medical_divider/full"
MORGUE = "/obj/structure/morgue"
CHEMDISP = "/obj/structure/chemical_dispenser"
CHEMMASTER = "/obj/structure/chem_master"
CENTRIFUGE = "/obj/structure/centrifuge"
DISTILL = "/obj/structure/lab_distillery"
MICROSCOPE = "/obj/machinery/microscope"
DNA = "/obj/machinery/dnaforensics"
STOVE = "/obj/structure/oven/stove"
GRIDDLE = "/obj/structure/oven/griddle"
KSINK = "/obj/structure/sink/kitchen"
SINK = "/obj/structure/sink"
TOILET = "/obj/structure/toilet"
SHOWER = "/obj/structure/shower"
URINAL = "/obj/structure/urinal"
WASHER = "/obj/machinery/washing_machine"
TRAY = "/obj/structure/hydroponics_tray"
BOOZE = "/obj/structure/chemical_dispenser/alcohol"
COFFEE = "/obj/structure/chemical_dispenser/coffee"
GALLEY = "/obj/structure/machinery/sub_physical/galley"
TV = "/obj/structure/TV"
PIANO = "/obj/structure/piano"
BILLIARD = "/obj/structure/table/modern/billiard"
SLOTS = "/obj/machinery/slotmachine"
ALTAR = "/obj/structure/altar/iron"
GRILLE = "/obj/structure/grille"
POD = "/obj/structure/orbit_pod"
PIPE = "/obj/structure/props/piping/small/pipe"
PIPE_BIG = "/obj/structure/props/piping/pipe"
CABLE = "/obj/structure/cable/yellow"
SIGN_RAD = "/obj/structure/sign/radiation2"
SIGN_SEC = "/obj/structure/sign/securearea"

DENSE_FREE = (PIPE, PIPE_BIG, CABLE, "/obj/structure/sign", CONVEYOR, TRUSS, DOCK, "/obj/structure/cable")

# ---------------------------------------------------------------- hull


def _in_body(x, y):
    if not (18 <= x <= 93 and 14 <= y <= 87):
        return False
    dx = min(x - 18, 93 - x)
    dy = min(y - 14, 87 - y)
    return dx + dy >= 6


def in_hull(x, y, z):
    if _in_body(x, y):
        return True
    if z not in DECKS:
        return False
    if 6 <= x <= 17 and 40 <= y <= 61:  # west wing
        return True
    if 94 <= x <= 105 and 40 <= y <= 61:  # east wing
        return True
    if 106 <= x <= 114 and (55 <= y <= 61 or 40 <= y <= 46):  # escape prongs
        return True
    if 44 <= x <= 67 and (88 <= y <= 93 or 8 <= y <= 13):  # bulges
        return True
    return False


def is_interior(x, y, z):
    return all(in_hull(x + dx, y + dy, z) for dx in (-1, 0, 1) for dy in (-1, 0, 1))


# Vertical links: the same x,y on every level.
# id -> (label, kind, shaft cells x1,y1,x2,y2, deck doors, maint A doors, maint B doors)
LINKS = {
    "TL-A": ("Turbolift A", "lift", (40, 50, 41, 51), [(39, 50), (39, 51)], [(39, 50)], [(42, 50)]),
    "TL-B": ("Turbolift B", "lift", (70, 50, 71, 51), [(72, 50), (72, 51)], [(72, 50)], [(69, 50)]),
    "ST-N": ("Stairwell North", "stairs", (55, 64, 56, 65), [(55, 66), (56, 66)], [(55, 66)], [(55, 63)]),
    "ST-S": ("Stairwell South", "stairs", (55, 36, 56, 37), [(55, 35), (56, 35)], [(55, 35)], [(55, 38)]),
    "JT-1": ("Jefferies tube 1", "tube", (33, 68, 34, 69), [(35, 68)], None, None),
    "JT-2": ("Jefferies tube 2", "tube", (77, 68, 78, 69), [(76, 68)], None, None),
    "JT-3": ("Jefferies tube 3", "tube", (33, 32, 34, 33), [(35, 33)], None, None),
    "JT-4": ("Jefferies tube 4", "tube", (77, 32, 78, 33), [(76, 33)], None, None),
    "JT-5": ("Jefferies tube 5", "tube", (28, 54, 29, 55), [(28, 53)], None, None),
    "JT-6": ("Jefferies tube 6", "tube", (82, 54, 83, 55), [(82, 53)], None, None),
}


class Room:
    def __init__(self, level, name, x1, y1, x2, y2, label=True):
        self.L, self.name, self.x1, self.y1, self.x2, self.y2, self.label = level, name, x1, y1, x2, y2, label

    @property
    def w(self):
        return self.x2 - self.x1 + 1

    @property
    def h(self):
        return self.y2 - self.y1 + 1

    def at(self, dx, dy, *types):
        """Place types at an offset from the room's south-west floor tile; negative offsets count from the far side."""
        x = self.x1 + dx if dx >= 0 else self.x2 + 1 + dx
        y = self.y1 + dy if dy >= 0 else self.y2 + 1 + dy
        for t in types:
            self.L.put(x, y, t)
        return self

    def wall(self, side, types, step=1, start=0, end=0, inset=0):
        """Line types along the inside of one wall (N, S, E or W), cycling through the list."""
        if isinstance(types, str):
            types = [types]
        if side in "NS":
            y = self.y2 - inset if side == "N" else self.y1 + inset
            cells = [(x, y) for x in range(self.x1 + start, self.x2 + 1 - end, step)]
        else:
            x = self.x2 - inset if side == "E" else self.x1 + inset
            cells = [(x, y) for y in range(self.y1 + start, self.y2 + 1 - end, step)]
        for i, (x, y) in enumerate(cells):
            self.L.put(x, y, types[i % len(types)])
        return self

    def grid(self, types, mx=1, my=1, sx=2, sy=2):
        """Place types on a regular grid inside the room, leaving a margin."""
        if isinstance(types, str):
            types = [types]
        i = 0
        for y in range(self.y1 + my, self.y2 + 1 - my, sy):
            for x in range(self.x1 + mx, self.x2 + 1 - mx, sx):
                self.L.put(x, y, types[i % len(types)])
                i += 1
        return self

    def block(self, dx1, dy1, dx2, dy2, t):
        for dy in range(dy1, dy2 + 1):
            for dx in range(dx1, dx2 + 1):
                self.at(dx, dy, t)
        return self


class Level:
    def __init__(self, z):
        self.z = z
        self.short, self.title, self.slug = LEVELS[z]
        self.turf, self.area, self.objs = {}, {}, {}
        self.rooms, self.doors, self.airlocks, self.notes = [], [], [], []
        self.structure_area = f"{self.short} - Hull and structure"
        for y in range(1, H + 1):
            for x in range(1, W + 1):
                if not in_hull(x, y, z):
                    self.turf[x, y] = SPACE
                    self.area[x, y] = None
                else:
                    self.turf[x, y] = BULK if is_interior(x, y, z) else HULL
                    self.area[x, y] = self.structure_area
                self.objs[x, y] = []

    # -- helpers
    def is_floor(self, x, y):
        return "/turf/floor" in self.turf[x, y] and self.turf[x, y] != SPACE

    def carve(self, x1, y1, x2, y2, floor, area):
        for y in range(y1, y2 + 1):
            for x in range(x1, x2 + 1):
                if is_interior(x, y, self.z):
                    self.turf[x, y] = floor
                    self.area[x, y] = f"{self.short} - {area}"

    def room(self, name, x1, y1, x2, y2, floor=STEEL, label=True, check=True):
        if check:
            for y in range(y1, y2 + 1):
                for x in range(x1, x2 + 1):
                    if self.is_floor(x, y):
                        raise SystemExit(f"z{self.z} room {name!r} overlaps floor at {x},{y}")
        self.carve(x1, y1, x2, y2, floor, name)
        r = Room(self, name, x1, y1, x2, y2, label)
        self.rooms.append(r)
        return r

    def hall(self, name, *rects, floor=STEEL, label_rect=None):
        for (x1, y1, x2, y2) in rects:
            self.carve(x1, y1, x2, y2, floor, name)
        if label_rect:
            self.rooms.append(Room(self, name, *label_rect))

    def wall(self, x1, y1, x2, y2, turf=BULK):
        for y in range(y1, y2 + 1):
            for x in range(x1, x2 + 1):
                if is_interior(x, y, self.z):
                    self.turf[x, y] = turf
                    self.area[x, y] = self.structure_area
                    self.objs[x, y] = []

    def door(self, x, y, kind="std", floor=STEEL):
        if not is_interior(x, y, self.z):
            raise SystemExit(f"z{self.z} door at {x},{y} is on the hull; use airlock()")
        area = None
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if self.is_floor(x + dx, y + dy):
                area = self.area[x + dx, y + dy]
                break
        if area is None:
            raise SystemExit(f"z{self.z} door at {x},{y} touches no floor")
        self.turf[x, y] = floor
        self.area[x, y] = area
        self.objs[x, y] = [DOORS[kind]]
        self.doors.append((x, y))

    def airlock(self, x, y, out, name, kind="hatch"):
        """A hatch in the hull at x,y with a docking collar on the vacuum tile towards `out`."""
        if not in_hull(x, y, self.z) or is_interior(x, y, self.z):
            raise SystemExit(f"z{self.z} airlock at {x},{y} is not on the hull")
        ix, iy = x - out[0], y - out[1]
        if not self.is_floor(ix, iy):
            raise SystemExit(f"z{self.z} airlock at {x},{y} has no floor behind it")
        self.turf[x, y] = STEEL
        self.area[x, y] = self.area[ix, iy]
        self.objs[x, y] = [DOORS[kind]]
        self.doors.append((x, y))
        ox, oy = x + out[0], y + out[1]
        if self.turf[ox, oy] != SPACE:
            raise SystemExit(f"z{self.z} airlock at {x},{y} does not face vacuum")
        self.objs[ox, oy].append(DOCK)
        self.airlocks.append((x, y, name))

    def put(self, x, y, t):
        if not self.is_floor(x, y) or (x, y) in self.doors:
            return False
        dense = not t.startswith(DENSE_FREE)
        if dense and any(not o.startswith(DENSE_FREE) for o in self.objs[x, y]):
            return False
        self.objs[x, y].append(t)
        return True

    def outside(self, x, y, t):
        if self.turf[x, y] != SPACE:
            raise SystemExit(f"z{self.z} outside object at {x},{y} is not in vacuum")
        self.objs[x, y].append(t)

    def run(self, x1, y1, x2, y2, t=CABLE):
        """A straight cable or pipe run on floor tiles."""
        horizontal = y1 == y2
        if t.startswith("/obj/structure/cable"):
            obj = t if horizontal else t + '{icon_state = "vertical"}'
        else:
            obj = t + "{dir = 4}" if horizontal else t
        for y in range(min(y1, y2), max(y1, y2) + 1):
            for x in range(min(x1, x2), max(x1, x2) + 1):
                if self.is_floor(x, y) and (x, y) not in self.doors:
                    self.objs[x, y].append(obj)

    # -- vertical links
    def links(self):
        z = self.z
        for key, (label, kind, (x1, y1, x2, y2), deck_doors, a_doors, b_doors) in LINKS.items():
            name = f"{label} shaft"
            if z in DECKS or kind != "tube":
                self.wall(x1 - 1, y1 - 1, x2 + 1, y2 + 1)
                self.carve(x1, y1, x2, y2, SHAFT, name)
                for y in range(y1, y2 + 1):
                    for x in range(x1, x2 + 1):
                        self.objs[x, y] = []
                doors = deck_doors if z in DECKS else (a_doors if z == 2 else b_doors)
                for (dx, dy) in doors:
                    self.door(dx, dy, "std" if z in DECKS and kind != "tube" else "hatch", SHAFT)
            else:
                for y in range(y1, y2 + 1):
                    for x in range(x1, x2 + 1):
                        self.objs[x, y] = []
                        self.area[x, y] = f"{self.short} - {name}"
            cells = [(x1, y1), (x2, y2)]
            if kind == "lift":
                for y in range(y1, y2 + 1):
                    for x in range(x1, x2 + 1):
                        self.objs[x, y].append(LIFT)
                self.objs[x1, y2].append(LIFT_CALL)
            else:
                up, down = (STAIR_UP, STAIR_DOWN) if kind == "stairs" else (LADDER_UP, LADDER_DOWN)
                if z < 5:
                    self.objs[cells[0]].append(up)
                if z > 1:
                    self.objs[cells[1]].append(down)

    # -- checks
    def clear_doorways(self):
        """Dense furniture never stands directly in front of a door."""
        for (x, y) in self.doors:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                c = (x + dx, y + dy)
                if c in self.objs and c not in self.doors:
                    self.objs[c] = [o for o in self.objs[c] if o.startswith(DENSE_FREE) or o in (LIFT, LIFT_CALL)
                                    or "/multiz/" in o]

    def unreachable(self):
        start = (37, 50) if self.z in DECKS else LINKS["JT-1"][2][:2]
        seen, queue = {start}, deque([start])
        while queue:
            x, y = queue.popleft()
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                c = (x + dx, y + dy)
                if c not in seen and c in self.turf and self.is_floor(*c):
                    seen.add(c)
                    queue.append(c)
        missing = sorted({self.area[c] for c in self.turf if self.is_floor(*c) and c not in seen})
        return missing


# ---------------------------------------------------------------- shared deck parts
RING = [(36, 67, 75, 69), (36, 32, 75, 34), (36, 32, 38, 69), (73, 32, 75, 69)]


def deck_ring(L):
    L.hall("Central Ring Hallway", *RING)
    L.rooms.append(Room(L, "Central Ring Hallway", 44, 67, 53, 69))
    for (x, y) in ((36, 32), (36, 69), (75, 32), (75, 69)):
        L.put(x, y, PLANT)


def radiator_field(L, x1, y1, x2, y2, spine_y):
    """Truss boom with radiator panels in vacuum."""
    for y in range(y1, y2 + 1):
        for x in range(x1, x2 + 1):
            L.outside(x, y, TRUSS)
            if y != spine_y and (x - x1) % 2 == 0:
                L.outside(x, y, RADIATOR)
            if y == spine_y:
                L.outside(x, y, PIPE + "{dir = 4}")


# ---------------------------------------------------------------- Deck 1
def build_deck1():
    L = Level(1)
    deck_ring(L)
    # spokes
    L.hall("Supply Corridor", (27, 50, 35, 52), label_rect=(27, 50, 35, 52))
    L.hall("Disposals Corridor", (76, 50, 93, 52), label_rect=(79, 50, 92, 52))
    L.hall("Engineering Spine North", (55, 70, 57, 86), floor=STEEL, label_rect=(55, 72, 57, 86))
    L.hall("Engineering Spine South", (55, 15, 57, 31), floor=STEEL, label_rect=(55, 15, 57, 29))

    # --- reactor complex (the isolated core inside the ring)
    L.wall(50, 45, 61, 56, SHIELD)
    core = L.room("Thorium Molten-Salt Reactor Core", 52, 47, 59, 54, GRID)
    for (x, y) in ((55, 50), (56, 50), (55, 51), (56, 51)):
        L.put(x, y, VESSEL)
    L.run(53, 48, 58, 48, PIPE_BIG)
    L.run(53, 53, 58, 53, PIPE_BIG)
    L.run(53, 49, 53, 52, PIPE_BIG)
    L.run(58, 49, 58, 52, PIPE_BIG)
    core.at(0, 0, PUMP).at(-1, 0, PUMP).at(0, -1, PUMP).at(-1, -1, PUMP)
    core.at(3, 0, SIGN_RAD)
    # shielded access lock through the west shielding, clear of the turbolift
    L.carve(49, 54, 51, 54, GRID, "Reactor Core Access Lock")
    L.door(49, 54, "blast", GRID)
    L.door(51, 54, "blast", GRID)

    control = L.room("Reactor Control Room", 40, 36, 52, 43, BLUE)
    control.wall("N", [REACTOR_PANEL, CONSOLE, REACTOR_PANEL, MAPDISP], start=2, end=2)
    control.wall("N", CHAIR, start=3, end=3, inset=1, step=2)
    control.at(0, 0, FILING).at(1, 0, LOCKER).at(-1, 0, COFFEE).at(-2, 0, TABLE).at(5, 3, TABLE).at(6, 3, TABLE)
    L.room("Reactor Access Corridor", 54, 40, 57, 43, STEEL)
    hp = L.room("Health Physics and Decon", 59, 36, 71, 43, WHITE)
    hp.wall("N", [SHOWER, SHOWER, LOCKER, LOCKER, DECKLOCKER, DECKLOCKER], start=1, end=1)
    hp.at(0, 0, SINK).at(1, 0, MEDCAB).at(-1, 0, TABLE).at(-2, 0, TABLE).at(-1, 3, SIGN_RAD)

    fuel = L.room("Fuel Salt Processing", 40, 45, 48, 56, GRID)
    fuel.at(4, -1, FUELPROC).at(6, -1, FUELBENCH).at(4, 0, SALTTANK).at(6, 0, SALTTANK).at(8, 0, "/obj/structure/centrifuge_cascade")
    fuel.at(-1, 3, SIGN_RAD).at(5, 5, TABLE).at(5, 6, TABLE)
    drain = L.room("Drain Tank Room", 63, 45, 71, 56, GRID)
    drain.block(1, 1, 3, 2, DRAINTANK).block(1, -3, 3, -2, DRAINTANK)
    drain.at(0, 5, PUMP).at(0, 6, PUMP)
    L.run(63, 48, 63, 53, PIPE_BIG)

    turbine = L.room("Turbine Hall", 40, 58, 52, 65, GRID)
    turbine.grid(TURBINE, mx=2, my=2, sx=3, sy=3)
    turbine.wall("N", [TRANSFORMER, CONSOLE], start=1, end=2, step=3)
    L.run(41, 59, 51, 59, CABLE)
    L.room("Coolant Pump Gallery", 54, 58, 57, 61, GRID).at(0, -1, PUMP).at(-1, -1, PUMP)
    loop = L.room("Intermediate Coolant Loop", 59, 58, 71, 65, GRID)
    loop.grid(HEATEX, mx=2, my=2, sx=3, sy=3)
    loop.wall("N", [SALTTANK, PUMP], start=1, end=1, step=3)
    L.run(60, 59, 70, 59, PIPE_BIG)

    L.door(46, 35)
    L.door(65, 35)
    L.door(53, 41)
    L.door(58, 41)
    L.door(44, 44, "sec", BLUE)
    L.door(65, 44, "sec", WHITE)
    L.door(44, 57)
    L.door(65, 57)
    L.door(53, 60)
    L.door(58, 60)
    L.door(46, 66, "double")
    L.door(65, 66, "double")

    # --- supply (west)
    bay = L.room("Cargo Bay", 7, 41, 25, 60, CONCRETE)
    for y in (50, 51, 52):
        L.airlock(6, y, (-1, 0), "Cargo shuttle docking port", "blast")
        L.door(26, y, "double")
    L.run(7, 51, 14, 51, CONVEYOR)
    bay.block(1, 1, 6, 2, CRATE).block(1, 5, 6, 6, CRATE).block(1, -3, 6, -2, CRATE).block(1, -7, 6, -6, CRATE)
    bay.block(10, 1, 15, 1, RACK).block(10, -2, 15, -2, RACK).at(9, 8, FORKLIFT).at(16, 12, CONSOLE)
    qm = L.room("Quartermaster's Office", 27, 41, 34, 48, CARPET)
    qm.at(3, 4, WTABLE).at(4, 4, WTABLE).at(3, 5, CHAIR).at(0, -1, FILING).at(1, -1, FILING).at(-1, -1, SAFE).at(0, 0, PLANT).at(4, 3, DESKTOP)
    desk = L.room("Supply Desk", 31, 54, 34, 60, STEEL)
    desk.wall("N", [TABLE, TABLE, DESKTOP, RACK]).at(0, 3, TABLE).at(1, 3, TABLE)
    ware = L.room("Warehouse", 19, 62, 34, 74, CONCRETE)
    ware.grid([CRATE, RACK, SHELF], mx=1, my=1, sx=2, sy=3)
    mining = L.room("Mining and Salvage", 19, 32, 34, 39, CONCRETE)
    mining.wall("S", [DRILL, CRATE, CRATE, RACK], start=1, end=4, step=2).wall("N", [LOCKER, DECKLOCKER], start=5, end=2)
    salvage = L.room("Salvage Workshop", 19, 15, 34, 30, CONCRETE)
    salvage.grid([RTABLE, ANVIL, CRATE, RACK], mx=2, my=2, sx=3, sy=3)
    L.door(31, 49)
    L.door(35, 45)
    L.door(32, 53)
    L.door(35, 58)
    L.door(22, 61, "double")
    L.door(35, 64)
    L.door(22, 40, "double")
    L.door(35, 37)
    L.door(26, 31)

    # --- engineering (north)
    store = L.room("Engineering Storage", 19, 76, 34, 86, PLATING)
    store.grid([RACK, CRATE, SHELF, LOCKER], mx=1, my=1, sx=2, sy=2)
    atmos = L.room("Atmospherics", 36, 71, 53, 86, PLATING)
    atmos.wall("N", [SCRUBBER, ELECTRO, RECLAIM, AIRFILTER], start=1, end=1, step=2)
    atmos.block(2, 8, 3, 11, SALTTANK.replace("coolant salt tank", "oxygen tank"))
    atmos.block(6, 8, 7, 11, SALTTANK.replace("coolant salt tank", "nitrogen tank"))
    atmos.block(10, 8, 11, 11, SALTTANK.replace("coolant salt tank", "air mix tank"))
    atmos.at(14, 9, CONSOLE).at(15, 9, CONSOLE).at(14, 8, CHAIR)
    for y in (73, 75, 77):
        L.run(37, y, 52, y, PIPE)
    north = L.room("Radiator Pump Room North", 45, 88, 66, 92, GRID)
    north.wall("N", [PUMP, HEATEX], start=1, end=1, step=3)
    L.run(46, 89, 65, 89, PIPE_BIG)
    shop = L.room("Engineering Workshop", 59, 71, 75, 78, CONCRETE)
    shop.grid([RTABLE, RTABLE, ANVIL], mx=2, my=2, sx=3, sy=3).wall("N", [RACK, LOCKER], start=1, end=1, step=2)
    ce = L.room("Chief Engineer's Office", 59, 80, 66, 86, CARPET)
    ce.at(3, 3, WTABLE).at(4, 3, WTABLE).at(3, 4, CHAIR).at(4, 2, DESKTOP).at(0, -1, FILING).at(-1, -1, LOCKER).at(-1, 0, PLANT).at(1, -1, CONSOLE)
    power = L.room("Power Storage", 68, 75 + 5, 75, 86, PLATING)
    power.grid([BATTERY, TRANSFORMER], mx=1, my=1, sx=2, sy=2)
    tech = L.room("Tech Storage", 77, 71, 92, 78, PLATING)
    tech.grid([RACK, SHELF, SERVER], mx=1, my=1, sx=2, sy=2)
    locker = L.room("Engineering Lockers and Break Room", 77, 80, 92, 86, STEEL)
    locker.wall("N", [LOCKER, DECKLOCKER], start=1, end=4).at(3, 1, TABLE).at(4, 1, TABLE).at(3, 2, CHAIR).at(4, 0, CHAIR).at(8, 1, COFFEE).at(9, 1, GALLEY)
    L.door(35, 81)
    L.door(45, 70, "double")
    L.door(54, 78)
    L.door(56, 87, "double")
    L.door(58, 75)
    L.door(67, 70, "double")
    L.door(58, 83)
    L.door(71, 79)
    L.door(76, 75)
    L.door(84, 79)
    radiator_field(L, 24, 89, 43, 93, 91)
    radiator_field(L, 68, 89, 87, 93, 91)

    # --- life support, power, waste (east)
    life = L.room("Life Support", 77, 57, 92, 69, PLATING)
    life.grid([RECYCLER, SCRUBBER, ELECTRO, RECLAIM], mx=2, my=2, sx=3, sy=3)
    aux = L.room("Auxiliary Power", 77, 41, 92, 48, PLATING)
    aux.grid([FUELCELL, BATTERY, ISOTOPE], mx=1, my=1, sx=3, sy=2)
    haz = L.room("Hazmat and Rad Waste Store", 77, 32, 92, 39, PLATING)
    haz.grid([CRATE, "/obj/structure/props/barrel"], mx=3, my=1, sx=2, sy=2).at(-1, -1, SIGN_RAD)
    waste = L.room("Disposals and Waste Processing", 95, 41, 104, 60, PLATING)
    L.run(96, 44, 96, 58, CONVEYOR)
    L.run(96, 58, 103, 58, CONVEYOR)
    L.run(96, 43, 103, 43, CONVEYOR)
    waste.grid([CRATE, "/obj/structure/props/barrel", RTABLE], mx=3, my=5, sx=2, sy=3)
    rec = L.room("Recycling Plant", 106, 56, 113, 60, PLATING)
    rec.wall("N", [RECYCLER, "/obj/structure/props/computerprops/machine", CRATE], step=2)
    L.run(106, 58, 112, 58, CONVEYOR)
    L.room("Waste Ejection Lock", 106, 41, 113, 45, PLATING)
    L.run(106, 43, 113, 43, CONVEYOR)
    L.airlock(114, 43, (1, 0), "Waste ejection lock")
    L.door(76, 62)
    L.door(84, 49)
    L.door(76, 36)
    L.door(94, 51, "double")
    L.door(105, 58)
    L.door(105, 43, "blast")

    # --- south
    gyro = L.room("Station-Keeping (Gyros and RCS)", 59, 15, 75, 30, PLATING)
    gyro.grid([GYRO, RCS], mx=3, my=3, sx=4, sy=4).wall("N", [CONSOLE, ORBIT_CONSOLE], start=2, end=2, step=3)
    south = L.room("Radiator Pump Room South", 45, 9, 66, 13, GRID)
    south.wall("S", [PUMP, HEATEX], start=1, end=1, step=3)
    L.run(46, 12, 65, 12, PIPE_BIG)
    mach = L.room("Machine Shop", 36, 22, 53, 30, CONCRETE)
    mach.grid([RTABLE, "/obj/structure/props/computerprops/machine", ANVIL], mx=2, my=2, sx=3, sy=3)
    thor = L.room("Thorium Fuel Store", 36, 15, 53, 20, PLATING)
    thor.grid([CRATE, SAFE], mx=2, my=1, sx=2, sy=2).at(0, -1, SIGN_RAD)
    eva = L.room("Engineering Suit Storage", 77, 15, 92, 30, STEEL)
    eva.wall("N", [DECKLOCKER, LOCKER], start=1, end=4).wall("W", [RACK], start=2, end=3, step=2).at(6, 6, TABLE).at(7, 6, TABLE)
    L.door(58, 22)
    L.door(56, 14, "double")
    L.door(45, 31, "double")
    L.door(54, 26)
    L.door(45, 21, "sec", PLATING)
    L.door(76, 22)
    radiator_field(L, 24, 8, 43, 12, 10)
    radiator_field(L, 68, 8, 87, 12, 10)
    L.notes.append(("Radiator panels", 24, 89, 43, 93))
    L.notes.append(("Radiator panels", 68, 89, 87, 93))
    L.notes.append(("Radiator panels", 24, 8, 43, 12))
    L.notes.append(("Radiator panels", 68, 8, 87, 12))
    L.notes.append(("Cargo shuttle berth", 1, 49, 5, 53))
    return L


# ---------------------------------------------------------------- Deck 2
def build_deck2():
    L = Level(3)
    deck_ring(L)
    L.hall("Arrivals Hallway", (19, 50, 35, 52), label_rect=(19, 50, 27, 52))
    L.hall("Science Hallway", (76, 50, 93, 52), label_rect=(84, 50, 93, 52))
    L.hall("North Hallway", (55, 70, 57, 86), label_rect=(55, 72, 57, 86))
    L.hall("Medbay Entrance", (55, 25, 57, 31), floor=WHITE, label_rect=(55, 25, 57, 31))
    L.hall("Medbay Hallway", (19, 22, 92, 23), (55, 15, 57, 21), floor=WHITE, label_rect=(22, 22, 34, 23))

    # --- arrivals and the checkpoint (west)
    arr = L.room("Arrivals Dock", 7, 41, 17, 60, STEEL)
    L.airlock(6, 45, (-1, 0), "Arrivals dock port 1")
    L.airlock(6, 56, (-1, 0), "Arrivals dock port 2")
    arr.wall("N", CHAIR, start=1, end=1).wall("S", CHAIR, start=1, end=1).at(0, 9, PLANT).at(0, 11, PLANT)
    arr.at(5, 5, TABLE).at(5, 14, TABLE).at(-1, 1, TERMINAL).at(-1, -2, TERMINAL)
    L.door(18, 50, "double")
    L.door(18, 52, "double")
    check = L.room("Security Checkpoint", 19, 54, 26, 60, DARK)
    check.wall("S", [RTABLE, RTABLE, DESKTOP, RTABLE], start=1, end=3).at(1, 1, CHAIR).at(-1, -1, LOCKER).at(-2, -1, LOCKER).at(0, -1, FILING)
    det = L.room("Detective's Office", 31, 54, 34, 60, WOOD)
    det.at(1, 3, WTABLE).at(2, 3, WTABLE).at(1, 4, CHAIR).at(0, -1, FILING).at(-1, -1, CABINET)
    court = L.room("Courtroom", 19, 62, 34, 69, WOOD)
    court.at(1, 3, WTABLE).at(1, 4, WTABLE).at(0, 3, CHAIR).grid(CHAIR, mx=5, my=1, sx=2, sy=2)
    lock = L.room("Arrivals Lockers", 19, 41, 26, 48, STEEL)
    lock.wall("S", LOCKER).wall("W", WARDROBE, start=2, end=1)
    wc = L.room("Public Restrooms", 28, 41, 34, 48, MARBLE)
    wc.wall("S", TOILET, step=2).wall("W", SINK, start=3, end=1, step=2).wall("E", URINAL, start=3, end=2, step=2)
    tools = L.room("Primary Tool Storage", 19, 32, 34, 39, STEEL)
    tools.grid([RACK, SHELF, TABLE], mx=1, my=1, sx=2, sy=2)
    L.door(22, 53, "sec", DARK)
    L.door(35, 57)
    L.door(35, 64, "double")
    L.door(22, 49)
    L.door(31, 49)
    L.door(35, 37)

    # --- security (north-west)
    sec = L.room("Security Office", 36, 71, 53, 76, DARK)
    sec.at(4, 2, RTABLE).at(5, 2, RTABLE).at(6, 2, DESKTOP).at(5, 3, CHAIR).wall("N", [LOCKER, LOCKER, FILING], start=11, end=1)
    sec.at(0, 0, SIGN_SEC).at(13, 1, TABLE).at(14, 1, TABLE).at(13, 2, CHAIR)
    L.hall("Brig", (36, 78, 53, 79), floor=DARK, label_rect=(36, 78, 53, 79))
    for i, x0 in enumerate((36, 40, 44, 48)):
        cell = L.room(f"Brig Cell {i + 1}", x0, 81, x0 + 2, 86, DARK, label=(i == 0))
        cell.at(0, -1, BED).at(-1, -1, TOILET)
        L.door(x0 + 1, 80, "cell", DARK)
    hos = L.room("Head of Security's Office", 27, 79, 34, 86, CARPET)
    hos.at(3, 3, WTABLE).at(4, 3, WTABLE).at(3, 4, CHAIR).at(4, 2, DESKTOP).at(0, -1, FILING).at(-1, -1, SAFE).at(0, 1, PLANT)
    arm = L.room("Armory", 19, 79, 25, 86, DARK)
    arm.wall("W", RACK, start=1, end=1).wall("N", [RACK, SAFE], start=1).at(3, 1, RTABLE).at(4, 1, RTABLE)
    inter = L.room("Interrogation", 27, 72, 34, 77, DARK)
    inter.at(3, 2, RTABLE).at(4, 2, RTABLE).at(3, 3, CHAIR).at(4, 1, CHAIR).at(3, 1, CHAIR)
    equip = L.room("Security Equipment", 19, 71, 25, 77, DARK)
    equip.wall("W", [LOCKER, DECKLOCKER], start=1, end=1).wall("N", RACK, start=2)
    L.door(45, 70, "double")
    L.door(44, 77, "sec", DARK)
    L.door(54, 78, "sec", DARK)
    L.door(35, 79, "sec", DARK)
    L.door(26, 82, "sec", DARK)
    L.door(35, 74, "sec", DARK)
    L.door(26, 74, "sec", DARK)
    obs = L.room("Observation Lounge", 45, 88, 66, 92, CARPET)
    obs.wall("N", [SOFA, SOFA, PLANT], start=1, end=1).at(3, 1, WTABLE).at(-4, 1, WTABLE).at(10, 1, PIANO)
    L.door(56, 87, "double")

    # --- science (north-east and east)
    rnd = L.room("Research and Development Lab", 59, 71, 75, 78, SCI)
    rnd.grid([GTABLE, MICROSCOPE, GTABLE, RESCOMP], mx=2, my=2, sx=3, sy=3).wall("N", [LABCOMP, RACK], start=1, end=1, step=3)
    rd = L.room("Research Director's Office", 59, 80, 66, 86, CARPET)
    rd.at(3, 3, GTABLE).at(4, 3, GTABLE).at(3, 4, CHAIR).at(4, 2, RESCOMP).at(0, -1, FILING).at(-1, -1, SAFE).at(-1, 0, PLANT)
    srv = L.room("Server Room", 68, 80, 75, 86, PLATING)
    srv.grid([SERVER, SERVER_CPU, SERVER_COMM], mx=1, my=1, sx=2, sy=2)
    xeno = L.room("Xenobiology", 77, 71, 92, 78, SCI)
    for x0 in (79, 83, 87):
        for x in range(x0, x0 + 3):
            L.put(x, 75, GRILLE)
        L.put(x0, 76, GRILLE)
        L.put(x0, 77, GRILLE)
        L.put(x0, 78, GRILLE)
    xeno.at(1, 1, GTABLE).at(2, 1, DNA).at(3, 1, LABCOMP).at(-2, 1, FRIDGE)
    rng = L.room("Testing Range", 77, 80, 92, 86, SCI)
    rng.wall("W", RTABLE, start=1, end=1).at(-2, 1, "/obj/structure/barricade/steel").at(-2, 3, "/obj/structure/barricade/steel").at(-2, 5, "/obj/structure/barricade/steel")
    exp = L.room("Experimental Lab", 77, 57, 92, 69, SCI)
    exp.grid([GTABLE, CENTRIFUGE, DISTILL, GTABLE], mx=3, my=2, sx=3, sy=3)
    robo = L.room("Robotics", 77, 41, 92, 48, SCI)
    robo.grid([RTABLE, RTABLE, "/obj/structure/props/computerprops/machine"], mx=2, my=2, sx=3, sy=3).wall("S", [RACK, LOCKER], start=1, end=1, step=3)
    rstore = L.room("Research Storage", 77, 32, 92, 39, SCI)
    rstore.grid([RACK, CRATE, SHELF], mx=3, my=1, sx=2, sy=2)
    probe = L.room("Research Dock and Probe Bay", 95, 41, 104, 60, SCI)
    probe.at(4, 9, "/obj/structure/orbit_satellite").at(1, 1, RTABLE).at(2, 1, RTABLE).at(1, -2, RACK).at(2, -2, RACK).at(-2, -2, CONSOLE)
    tele = L.room("Observatory", 106, 56, 113, 60, SCI)
    tele.wall("N", [RADAR, CONSOLE, ORBIT_CONSOLE], step=2).at(3, 1, CHAIR)
    L.room("Sample Airlock", 106, 41, 113, 45, WHITE).at(1, -1, FRIDGE).at(2, -1, GTABLE)
    L.airlock(114, 43, (1, 0), "Sample airlock")
    L.door(67, 70, "double")
    L.door(58, 75)
    L.door(62, 79)
    L.door(71, 79, "sec", DARK)
    L.door(76, 74)
    L.door(84, 79)
    L.door(76, 62)
    L.door(84, 70)
    L.door(84, 49)
    L.door(76, 36)
    L.door(94, 51, "double")
    L.door(105, 58)
    L.door(105, 43, "blast", WHITE)

    # --- medical (south)
    treat = L.room("Treatment", 36, 25, 45, 30, WHITE)
    treat.wall("N", [MEDBED, IV, DIVIDER], start=0, end=0).at(0, 0, MEDCAB).at(1, 0, SINK)
    rec = L.room("Medbay Reception", 47, 25, 53, 30, WHITE)
    rec.wall("N", CHAIR, start=1, end=1).at(1, 2, TABLE).at(2, 2, TABLE).at(3, 2, DESKTOP).at(2, 1, CHAIR)
    chem = L.room("Chemistry", 59, 25, 66, 30, WHITE)
    chem.at(0, 2, CHEMDISP).at(0, 3, CHEMMASTER).at(-1, 2, CHEMDISP).at(-1, 3, CENTRIFUGE).at(0, -1, GTABLE).at(1, -1, GTABLE).at(-1, -1, MEDCAB).at(-2, -1, FRIDGE)
    cmo = L.room("Chief Medical Officer's Office", 68, 25, 75, 30, CARPET)
    cmo.at(3, 3, GTABLE).at(4, 3, GTABLE).at(3, 4, CHAIR).at(4, 2, DESKTOP).at(0, -1, FILING).at(-1, -1, MEDCAB).at(-1, 1, PLANT)
    ward = L.room("Patient Ward", 77, 25, 92, 30, WHITE)
    ward.wall("N", [BED, IV, DIVIDER], start=1, end=1)
    para = L.room("Paramedic Bay", 19, 25, 34, 30, WHITE)
    para.wall("N", [ROLLER, LOCKER, MEDCAB], start=4, end=1).at(8, 1, TABLE).at(9, 1, TABLE)
    mlock = L.room("Medical Lockers", 19, 15, 34, 20, WHITE)
    mlock.wall("S", [LOCKER, WARDROBE], start=6, end=1).at(-1, -1, SHOWER).at(-2, -1, SHOWER)
    surg = L.room("Surgery", 36, 15, 44, 20, WHITE)
    surg.at(3, 2, OPTABLE).at(5, 2, OPTABLE).at(0, 0, SINK).at(1, 0, MEDCAB).at(-1, 0, IV).at(4, 0, TABLE)
    cryo = L.room("Cryogenics", 46, 15, 53, 20, WHITE)
    cryo.wall("S", [FRIDGE, MEDBED], start=1, end=1).at(0, -1, CONSOLE)
    morgue = L.room("Morgue", 59, 15, 66, 20, PLATING)
    morgue.wall("S", MORGUE, start=1, end=1).at(-1, -1, OPTABLE)
    mstore = L.room("Medical Storage", 68, 15, 75, 20, WHITE)
    mstore.wall("S", [MEDCAB, RACK, FRIDGE], start=0, end=0).at(0, -1, CRATE)
    viro = L.room("Virology", 77, 15, 92, 20, WHITE)
    viro.wall("S", [GTABLE, MICROSCOPE, FRIDGE, BED], start=1, end=5).at(0, -1, SHOWER)
    quar = L.room("Quarantine Ward", 45, 9, 66, 13, WHITE)
    quar.wall("S", [BED, DIVIDER, IV], start=1, end=1)
    for x, y in ((41, 24), (50, 24), (62, 24), (71, 24), (84, 24), (27, 24), (27, 21), (40, 21), (50, 21), (62, 21),
                 (71, 21), (84, 21)):
        L.door(x, y, "std", WHITE)
    L.door(56, 24, "double", WHITE)
    L.door(54, 28, "std", WHITE)
    L.door(62, 31, "std", WHITE)
    L.door(56, 14, "sec", WHITE)

    # --- service core (inside the ring)
    hop = L.room("Head of Personnel's Office", 40, 58, 47, 65, CARPET)
    hop.at(0, 2, WTABLE).at(0, 3, WTABLE).at(0, 4, WTABLE).at(1, 3, CHAIR).at(1, 4, DESKTOP).at(-1, -1, FILING).at(-2, -1, FILING).at(-1, 0, SAFE).at(4, -1, PLANT)
    jan = L.room("Janitor's Closet", 40, 54, 47, 56, PLATING)
    jan.wall("N", [RACK, SINK, LOCKER, CRATE], start=2)
    lib = L.room("Library", 40, 36, 47, 47, WOOD)
    lib.wall("E", BOOKS, start=1, end=1).block(3, 1, 3, 4, BOOKS).block(3, 7, 3, 10, BOOKS).at(0, 9, WTABLE).at(0, 10, WTABLE).at(1, 10, CHAIR)
    kit = L.room("Kitchen", 49, 58, 62, 61, MARBLE)
    kit.wall("N", [STOVE, GRIDDLE, KSINK, TABLE, TABLE], start=1, end=1).at(3, 0, TABLE).at(4, 0, TABLE).at(9, 0, TABLE).at(10, 0, TABLE)
    cold = L.room("Cold Room", 49, 63, 52, 65, MARBLE)
    cold.wall("N", FRIDGE)
    pantry = L.room("Pantry", 59, 63, 62, 65, MARBLE)
    pantry.wall("N", [SHELF, CRATE])
    bar = L.room("Bar", 49, 45, 62, 56, WOOD)
    for x in range(52, 60):
        L.put(x, 54, WTABLE)
    bar.at(4, -1, BOOZE).at(6, -1, BOOZE).at(8, -1, COFFEE).at(1, 1, PIANO)
    for (dx, dy) in ((2, 5), (6, 5), (10, 5), (4, 2), (9, 2)):
        bar.at(dx, dy, WTABLE).at(dx - 1, dy, CHAIR).at(dx + 1, dy, CHAIR)
    L.hall("Diner", (49, 40, 62, 43), (49, 36, 52, 39), (59, 36, 62, 39), floor=MARBLE, label_rect=(49, 40, 62, 43))
    for x in (50, 53, 58, 61):
        L.put(x, 42, TABLE)
        L.put(x, 41, CHAIR)
        L.put(x, 43, CHAIR)
    hydro = L.room("Hydroponics", 64, 54, 71, 65, GRASS)
    hydro.grid(TRAY, mx=1, my=1, sx=2, sy=2).at(0, 0, SINK)
    chap = L.room("Chapel", 64, 36, 71, 47, BLACKM)
    chap.at(3, -2, ALTAR).grid(CHAIR, mx=1, my=2, sx=2, sy=2)
    L.door(39, 61)
    L.door(39, 55)
    L.door(39, 42, "double")
    L.door(50, 62)
    L.door(61, 62)
    L.door(50, 66)
    L.door(55, 57)
    L.door(56, 57)
    L.door(63, 60)
    L.door(55, 44, "double")
    L.door(56, 44, "double")
    L.door(50, 35, "double")
    L.door(61, 35, "double")
    L.door(72, 58)
    L.door(72, 42, "double")
    L.notes.append(("Arrivals shuttle berth", 1, 43, 5, 58))
    return L


# ---------------------------------------------------------------- Deck 3
def build_deck3():
    L = Level(5)
    deck_ring(L)
    L.hall("Pod Bay Corridor", (19, 50, 35, 52), label_rect=(19, 50, 27, 52))
    L.hall("Escape Corridor", (76, 50, 93, 52), label_rect=(84, 50, 93, 52))
    L.hall("Quarters Hallway", (55, 70, 57, 86), (21, 78, 90, 79), floor=CARPET, label_rect=(36, 78, 53, 79))
    L.hall("Recreation Hallway", (55, 15, 57, 31), label_rect=(55, 15, 57, 29))

    # --- command core (inside the ring)
    bridge = L.room("Bridge", 49, 47, 62, 61, BLUE)
    bridge.wall("N", [HELM, CONSOLE, RADAR, MAPDISP, RADIO, CONSOLE], start=2, end=2)
    bridge.wall("N", CHAIR, start=3, end=3, inset=1, step=2)
    bridge.at(6, 7, CHAIR).at(5, 6, RTABLE).at(6, 6, MAPDISP).at(7, 6, RTABLE).at(8, 6, RTABLE)
    bridge.wall("W", [CONSOLE, CHAIR], start=3, end=4, step=3).wall("E", [CONSOLE, CHAIR], start=3, end=4, step=3)
    stc = L.room("Space Traffic Control", 40, 54, 47, 65, BLUE)
    stc.wall("N", [RADAR, ORBIT_CONSOLE, RADAR, RADIO], start=1, end=1).wall("N", CHAIR, start=2, end=2, inset=1, step=2)
    stc.at(0, 4, MAPDISP).at(0, 5, ORBIT_CONSOLE).at(1, 5, CHAIR).at(-1, 0, FILING)
    er = L.room("Bridge Emergency Room", 64, 54, 71, 65, WHITE)
    er.wall("N", [MEDBED, IV, MEDCAB, DECKLOCKER], start=1, end=1).at(-1, 2, LOCKER).at(-1, 3, LOCKER).at(-1, 4, RACK).at(0, 0, SINK).at(3, 4, OPTABLE)
    cap = L.room("Captain's Office", 40, 42, 47, 47, CARPET)
    cap.at(2, 3, WTABLE).at(3, 3, WTABLE).at(4, 3, WTABLE).at(3, 4, CHAIR).at(3, 2, CHAIR).at(0, -1, FILING).at(1, -1, SAFE).at(0, 0, PLANT)
    capq = L.room("Captain's Quarters", 40, 36, 40 + 7, 40, CARPET)
    capq.at(0, 0, BED).at(1, 0, "/obj/structure/table/nightstand").at(-1, 0, WARDROBE).at(-1, -1, SHOWER).at(-2, 0, TOILET).at(3, 0, SOFA).at(4, 0, TV)
    meet = L.room("Meeting Room", 49, 40, 62, 45, CARPET)
    for x in range(52, 60):
        L.put(x, 42, WTABLE)
        L.put(x, 43, WTABLE)
        L.put(x, 41, CHAIR)
        L.put(x, 44, CHAIR)
    L.room("Command Foyer West", 49, 36, 52, 38, STEEL, label=False).at(0, 0, PLANT)
    L.room("Command Foyer East", 59, 36, 62, 38, STEEL, label=False).at(-1, 0, PLANT)
    L.wall(64, 36, 71, 47, SHIELD)
    vault = L.room("Vault", 65, 37, 70, 46, DARK)
    vault.wall("E", SAFE, start=1, end=1, step=2).wall("N", [CRATE, SAFE], start=1, end=1).at(0, 0, SIGN_SEC)
    L.carve(63, 43, 63, 43, DARK, "Vault")
    L.door(63, 43, "sec", DARK)
    L.door(64, 43, "blast", DARK)
    L.door(48, 58, "sec", DARK)
    L.door(39, 60, "sec", DARK)
    L.door(63, 58, "sec", DARK)
    L.door(72, 60)
    L.door(48, 47, "sec", DARK)
    L.door(39, 45, "sec", DARK)
    L.door(44, 41)
    L.door(55, 46, "sec", DARK)
    L.door(56, 46, "sec", DARK)
    L.door(50, 39, "sec", DARK)
    L.door(61, 39, "sec", DARK)
    L.door(50, 35, "double")
    L.door(61, 35, "double")

    # --- pod bay and EVA (west)
    pod = L.room("Pod Bay", 7, 41, 17, 60, PLATING)
    L.airlock(12, 61, (0, 1), "Escape pod 1")
    L.airlock(12, 40, (0, -1), "Escape pod 2")
    L.airlock(6, 45, (-1, 0), "Pod bay EVA lock")
    L.airlock(6, 56, (-1, 0), "Pod bay EVA lock")
    L.outside(12, 65, POD)
    L.outside(12, 36, POD)
    pod.wall("W", [DECKLOCKER, RACK], start=6, end=6).at(-1, 1, CONSOLE).at(-1, -2, CONSOLE).at(5, 5, CRATE).at(5, 14, CRATE)
    L.door(18, 50, "double")
    L.door(18, 52, "double")
    eva = L.room("EVA Storage", 19, 32, 34, 39, PLATING)
    eva.wall("S", [DECKLOCKER, DECKLOCKER, RACK], start=1, end=4).wall("N", [DECKLOCKER, RACK], start=1, end=2, step=2)
    prep = L.room("EVA Prep", 19, 41, 34, 48, STEEL)
    prep.wall("S", [RTABLE, RACK], start=1, end=8).at(-2, 1, SALTTANK.replace("coolant salt tank", "suit oxygen tank")).at(-3, 1, SALTTANK.replace("coolant salt tank", "suit oxygen tank"))
    dock = L.room("Docking Office", 31, 54, 34, 60, STEEL)
    dock.wall("N", [CONSOLE, ORBIT_CONSOLE, FILING, FILING]).at(1, 4, CHAIR)
    emer = L.room("Emergency Supplies", 19, 54, 26, 60, STEEL)
    emer.wall("N", [CRATE, RACK, MEDCAB], start=0).wall("W", [DECKLOCKER], start=1, end=2)
    wash = L.room("Crew Laundry and Showers", 19, 62, 34, 69, MARBLE)
    wash.wall("N", SHOWER, start=1, end=6).wall("S", [WASHER, WASHER, SINK], start=1, end=5).wall("W", TOILET, start=2, end=2, step=2)
    L.door(35, 37)
    L.door(31, 49)
    L.door(26, 40)
    L.door(35, 57)
    L.door(22, 53)
    L.door(35, 64)

    # --- crew quarters (north)
    n = 0
    for x0 in (22, 27, 32, 37, 42, 47, 59, 64, 69, 74, 79, 84):
        n += 1
        c = L.room(f"Crew Cabin {n}", x0, 81, x0 + 3, 86, WOOD, label=False)
        c.at(0, -1, BUNK).at(-1, -1, WARDROBE).at(0, 1, "/obj/structure/table/nightstand")
        L.door(x0 + 1, 80)
    for x0 in (22, 27, 78, 83, 88):
        n += 1
        c = L.room(f"Crew Cabin {n}", x0, 71, x0 + 3, 76, WOOD, label=False)
        c.at(0, 0, BUNK).at(-1, 0, WARDROBE).at(0, 4, "/obj/structure/table/nightstand")
        L.door(x0 + 1, 77)
    L.rooms.append(Room(L, "Crew Quarters (cabins 1-6)", 22, 82, 50, 85))
    L.rooms.append(Room(L, "Crew Quarters (cabins 7-12)", 59, 82, 87, 85))
    L.rooms.append(Room(L, "Cabins 13-14", 22, 72, 30, 75))
    L.rooms.append(Room(L, "Cabins 15-17", 78, 72, 91, 75))
    lounge = L.room("Crew Lounge", 36, 71, 53, 76, CARPET)
    lounge.wall("N", [SOFA, SOFA, PLANT, TV], start=1, end=1, step=2).at(4, 1, BILLIARD).at(10, 1, WTABLE).at(11, 1, WTABLE).at(10, 2, CHAIR)
    mess = L.room("Crew Mess", 59, 71, 75, 76, MARBLE)
    mess.grid([TABLE, CHAIR], mx=1, my=1, sx=1, sy=2).at(0, -1, GALLEY).at(1, -1, COFFEE)
    garden = L.room("Arboretum", 45, 88, 66, 92, GRASS)
    garden.grid(PLANT, mx=1, my=1, sx=3, sy=2).at(10, 0, SOFA)
    L.door(45, 77)
    L.door(45, 70, "double")
    L.door(67, 77)
    L.door(67, 70, "double")
    L.door(56, 87, "double", CARPET)

    # --- recreation (south)
    rec = L.room("Recreation Lounge", 36, 15, 53, 30, CARPET)
    rec.at(3, 4, BILLIARD).at(3, 10, BILLIARD).wall("S", [SLOTS, SLOTS, SOFA, TV], start=5, end=2, step=2).at(12, 7, WTABLE).at(13, 7, WTABLE).at(12, 8, CHAIR).at(13, 6, CHAIR).at(10, 12, PIANO)
    gym = L.room("Gym", 19, 15, 34, 30, WOOD)
    gym.grid(["/obj/structure/bed/fieldbed", RACK], mx=4, my=3, sx=3, sy=3).wall("N", LOCKER, start=2, end=8)
    theatre = L.room("Theatre", 59, 15, 75, 30, CARPET)
    theatre.grid(CHAIR, mx=2, my=2, sx=2, sy=2)
    for x in range(63, 72):
        L.put(x, 29, WTABLE)
    holo = L.room("Arcade and Holo-Suite", 77, 15, 92, 30, "/turf/floor/carpet/purplecarpet")
    holo.wall("N", [SLOTS, TV], start=1, end=3, step=2).at(4, 6, BILLIARD).at(9, 6, TABLE).at(10, 6, TABLE)
    court = L.room("Sports Court", 45, 9, 66, 13, WOOD)
    court.at(0, 2, "/obj/structure/barricade/steel_crowd").at(-1, 2, "/obj/structure/barricade/steel_crowd")
    L.door(45, 31, "double")
    L.door(54, 22)
    L.door(35, 22)
    L.door(58, 22)
    L.door(67, 31, "double")
    L.door(76, 22)
    L.door(56, 14, "double")

    # --- escape wing (east)
    L.hall("Escape Shuttle Dock", (95, 41, 104, 60), (105, 56, 113, 60), (105, 41, 113, 45), label_rect=(95, 47, 104, 54))
    L.rooms.append(Room(L, "Escape Prong North", 105, 56, 113, 60))
    L.rooms.append(Room(L, "Escape Prong South", 105, 41, 113, 45))
    for x in (108, 111):
        L.airlock(x, 55, (0, -1), "Escape shuttle dock (north prong)")
        L.airlock(x, 46, (0, 1), "Escape shuttle dock (south prong)")
    for y in (42, 44, 57, 59):
        for x in range(96, 104, 1):
            L.put(x, y, CHAIR)
    L.put(95, 50, MEDCAB)
    L.put(95, 52, DECKLOCKER)
    heads = L.room("Heads of Staff Quarters", 77, 57, 92, 69, CARPET)
    for x0 in (80, 84, 88):
        heads.at(x0 - 77, -1, BED).at(x0 - 77 + 1, -1, WARDROBE)
        heads.at(x0 - 77, 0, BED).at(x0 - 77 + 1, 0, WARDROBE)
    heads.at(6, 6, WTABLE).at(7, 6, WTABLE).at(6, 7, SOFA).at(1, 6, PLANT)
    post = L.room("Escape Security Post", 77, 41, 92, 48, DARK)
    post.wall("N", [RTABLE, RTABLE, DESKTOP], start=3, end=8).wall("S", [LOCKER, RACK], start=1, end=9).at(-2, 2, BED)
    estore = L.room("Emergency Storage", 77, 32, 92, 39, STEEL)
    estore.grid([CRATE, RACK, DECKLOCKER], mx=3, my=1, sx=2, sy=2)
    L.door(76, 62)
    L.door(84, 49, "sec", DARK)
    L.door(76, 36)
    L.door(94, 50, "double")
    L.door(94, 52, "double")
    L.notes.append(("Escape shuttle berth", 106, 47, 114, 54))
    L.notes.append(("Escape pod 1", 10, 63, 14, 67))
    L.notes.append(("Escape pod 2", 10, 34, 14, 38))
    return L


# ---------------------------------------------------------------- maintenance
def junction(L, key):
    x1, y1, x2, y2 = LINKS[key][2]
    r = L.room(f"{LINKS[key][0]} junction", x1 - 2, y1 - 2, x2 + 2, y2 + 2, PLATING, label=False, check=False)
    r.at(0, 0, DUCT).at(-1, -1, CRATE)
    return r


def crawl(L, name, *rects, label_rect=None):
    L.hall(name, *rects, floor=PLATING, label_rect=label_rect)


def build_maint_a():
    L = Level(2)
    # reactor shield plug over the core: sealed, no access
    L.wall(50, 45, 61, 56, SHIELD)
    L.notes.append(("Reactor shield plug (sealed)", 50, 45, 61, 56))
    crawl(L, "Cable Tray Loop", (33, 32, 34, 69), (77, 32, 78, 69), (33, 68, 78, 69), (33, 32, 78, 33),
          label_rect=(40, 68, 52, 69))
    for k in ("JT-1", "JT-2", "JT-3", "JT-4", "JT-5", "JT-6"):
        junction(L, k)
    crawl(L, "Shaft Access Stubs", (55, 67, 56, 67), (55, 34, 56, 34), (35, 50, 38, 51), (73, 50, 76, 51),
          (32, 54, 32, 55), (79, 54, 79, 55))
    crawl(L, "Hull Crawlway", (21, 55, 25, 55), (21, 21, 21, 80), (24, 83, 54, 83), (24, 18, 87, 18), (90, 21, 90, 80),
          (58, 83, 87, 83), (86, 55, 90, 55), label_rect=(60, 17, 76, 19))
    for (cx, sx) in ((21, 1), (90, -1)):  # stepped corners inside the chamfered hull
        for (cy, sy) in ((21, -1), (80, 1)):
            for i in range(3):
                L.carve(cx + sx * (i + 1), cy + sy * i, cx + sx * (i + 1), cy + sy * i, PLATING, "Hull Crawlway")
                L.carve(cx + sx * (i + 1), cy + sy * (i + 1), cx + sx * (i + 1), cy + sy * (i + 1), PLATING, "Hull Crawlway")
    crawl(L, "Pipe Crawlway", (47, 34, 47, 43), (47, 58, 47, 67), (64, 34, 64, 43), (64, 58, 64, 67),
          (44, 70, 44, 82), (67, 19, 67, 31), (31, 72, 31, 77), (72, 70, 72, 80), (40, 22, 40, 31), (35, 43, 46, 43),
          (65, 58, 76, 58), label_rect=None)
    L.rooms.append(Room(L, "crawlway", 47, 36, 47, 42))
    L.rooms.append(Room(L, "dead end", 72, 78, 72, 80))
    L.rooms.append(Room(L, "dead end", 40, 22, 40, 24))
    L.rooms.append(Room(L, "dead end", 31, 75, 31, 77))
    # small rooms
    pg = L.room("Pipe Gallery", 38, 37, 45, 41, PLATING)
    for y in (38, 40, 41):
        L.run(38, y, 45, y, PIPE_BIG)
    ah = L.room("Air Handling Plant", 66, 37, 73, 41, PLATING)
    ah.grid([AIRFILTER, DUCT, SCRUBBER], mx=1, my=1, sx=2, sy=2)
    wt = L.room("Water Tanks", 38, 60, 45, 65, PLATING)
    wt.grid(SALTTANK.replace("coolant salt tank", "water tank"), mx=1, my=1, sx=2, sy=2)
    es = L.room("Electrical Substation", 66, 60, 73, 65, PLATING)
    es.grid([TRANSFORMER, BATTERY], mx=1, my=1, sx=2, sy=2)
    L.room("Abandoned Store", 23, 72, 29, 79, PLATING).grid([CRATE, RACK], mx=1, my=1, sx=2, sy=3)
    L.room("Duct Plenum", 26, 20, 32, 25, PLATING).grid(DUCT, mx=1, my=1, sx=2, sy=2)
    L.room("Spare Parts", 79, 20, 85, 26, PLATING).grid([RACK, SHELF, CRATE], mx=1, my=1, sx=2, sy=2)
    L.room("Forgotten Bunk Room", 82, 72, 88, 79, PLATING).at(0, 0, BUNK).at(0, 2, BUNK).at(-1, -1, TABLE).at(-1, 0, LOCKER)
    L.room("Coolant Riser Room", 48, 75, 53, 81, PLATING).wall("W", [PUMP, SALTTANK], start=1, end=1, step=2)
    L.room("Radiator Manifold", 59, 75, 64, 81, PLATING).wall("E", [PUMP, HEATEX], start=1, end=1, step=2)
    crawl(L, "Shaft Access Stubs", (40, 34, 40, 35), (70, 34, 70, 35), (40, 67, 40, 67), (70, 67, 70, 67))
    for (x, y) in ((40, 36), (70, 36), (40, 66), (70, 66), (22, 76), (29, 19), (82, 19), (89, 76), (51, 82), (61, 82)):
        L.door(x, y, "hatch", PLATING)
    # runs
    L.run(33, 34, 33, 67, CABLE)
    L.run(78, 34, 78, 67, CABLE)
    L.run(35, 69, 76, 69, CABLE)
    L.run(35, 32, 76, 32, CABLE)
    L.run(34, 36, 34, 66, PIPE)
    L.run(77, 36, 77, 66, PIPE)
    L.run(25, 18, 86, 18, PIPE)
    L.run(21, 22, 21, 79, CABLE)
    L.run(90, 22, 90, 79, CABLE)
    L.run(47, 34, 47, 43, PIPE)
    L.run(64, 58, 64, 67, PIPE)
    return L


def build_maint_b():
    L = Level(4)
    crawl(L, "Hull Service Loop", (21, 20, 22, 81), (89, 20, 90, 81), (24, 17, 87, 18), (24, 83, 87, 84),
          (21, 81, 24, 84), (21, 17, 24, 20), (87, 81, 90, 84), (87, 17, 90, 20), label_rect=(60, 83, 76, 84))
    for k in ("JT-1", "JT-2", "JT-3", "JT-4", "JT-5", "JT-6"):
        junction(L, k)
    crawl(L, "Central Duct Spine", (43, 50, 68, 51), (55, 39, 56, 62), label_rect=(43, 50, 50, 51))
    hub = L.room("Ventilation Hub", 51, 46, 60, 55, PLATING, check=False)
    hub.at(0, 0, AIRFILTER).at(-1, 0, AIRFILTER).at(0, -1, AIRFILTER).at(-1, -1, AIRFILTER).at(2, 2, DUCT).at(-3, 2, DUCT).at(2, -3, DUCT).at(-3, -3, DUCT)
    crawl(L, "Tube Crawlway", (23, 68, 30, 68), (23, 33, 30, 33), (81, 68, 88, 68), (81, 33, 88, 33), (23, 54, 25, 54),
          (86, 54, 88, 54), (37, 68, 47, 68), (47, 52, 47, 68), (64, 33, 75, 33), (64, 33, 64, 49),
          (71, 69, 75, 69), (36, 19, 36, 29), (75, 72, 75, 82), (23, 60, 34, 60), (37, 32, 44, 32))
    L.rooms.append(Room(L, "crawlway", 47, 56, 47, 64))
    L.rooms.append(Room(L, "crawlway", 64, 36, 64, 46))
    L.rooms.append(Room(L, "dead end", 36, 26, 36, 29))
    L.rooms.append(Room(L, "dead end", 42, 32, 44, 32))
    L.rooms.append(Room(L, "dead end", 32, 60, 34, 60))
    L.room("Deck 3 Water Tanks", 24, 73, 31, 80, PLATING).grid(SALTTANK.replace("coolant salt tank", "water tank"), mx=1, my=1, sx=2, sy=2)
    L.room("Cable Vault", 80, 73, 87, 80, PLATING).grid([TRANSFORMER, SERVER], mx=1, my=1, sx=2, sy=2)
    L.room("Scrubber Bank", 24, 21, 31, 28, PLATING).grid([SCRUBBER, RECLAIM], mx=1, my=1, sx=2, sy=2)
    L.room("Dusty Storage", 80, 21, 87, 28, PLATING).grid([CRATE, RACK, "/obj/structure/props/barrel"], mx=1, my=1, sx=2, sy=2)
    L.room("Pipe Chase North", 40, 76, 52, 81, PLATING)
    for y in (77, 79, 80):
        L.run(40, y, 52, y, PIPE_BIG)
    L.room("Comms Relay Closet", 59, 76, 70, 81, PLATING).wall("S", [SERVER_COMM, RADIO, SERVER], start=1, end=1, step=2)
    L.room("Battery Backup", 40, 20, 52, 25, PLATING).grid(BATTERY, mx=1, my=1, sx=2, sy=2)
    L.room("Old Workshop", 59, 20, 70, 25, PLATING).grid([RTABLE, ANVIL, RACK], mx=1, my=1, sx=3, sy=2)
    for (x, y) in ((23, 77), (88, 77), (23, 24), (88, 24), (46, 82), (64, 82), (46, 19), (64, 19)):
        L.door(x, y, "hatch", PLATING)
    L.run(21, 21, 21, 80, CABLE)
    L.run(90, 21, 90, 80, CABLE)
    L.run(25, 84, 86, 84, CABLE)
    L.run(25, 17, 86, 17, CABLE)
    L.run(22, 21, 22, 80, PIPE)
    L.run(89, 21, 89, 80, PIPE)
    L.run(43, 51, 50, 51, PIPE)
    L.run(61, 51, 68, 51, PIPE)
    L.run(56, 39, 56, 45, PIPE)
    L.run(56, 56, 56, 62, PIPE)
    return L


# ---------------------------------------------------------------- assembly
def build_levels():
    levels = [build_deck1(), build_maint_a(), build_deck2(), build_maint_b(), build_deck3()]
    for L in levels:
        L.links()
        L.clear_doorways()
        missing = L.unreachable()
        if missing:
            raise SystemExit(f"z{L.z}: unreachable areas: {missing}")
        # no floor or door may touch vacuum except through an airlock hatch
        for (x, y), t in L.turf.items():
            if t == SPACE or "/turf/wall" in t:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if L.turf.get((x + dx, y + dy)) == SPACE and not any("simple_door" in o for o in L.objs[x, y]):
                    raise SystemExit(f"z{L.z}: hull hole at {x},{y}")
    return levels


def tile_text(L, x, y):
    area = L.area[x, y]
    area_text = SPACE_AREA if area is None else f'{ROOM_AREA}{{name = "{area}"}}'
    return ",".join(L.objs[x, y] + [L.turf[x, y], area_text])


def render_dmm(levels):
    keys, order = {}, []
    alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
    grids = []
    for L in levels:
        rows = []
        for y in range(H, 0, -1):
            row = []
            for x in range(1, W + 1):
                t = tile_text(L, x, y)
                if t not in keys:
                    i = len(order)
                    keys[t] = alphabet[i // 2704] + alphabet[(i // 52) % 52] + alphabet[i % 52]
                    order.append(t)
                row.append(keys[t])
            rows.append("".join(row))
        grids.append(rows)
    out = ["// Station Crew draft station: five authored levels (decks 1-3 with a maintenance storey between each pair).",
           "// Generated by tests/station_crew/build_map.py - edit the generator, not this file."]
    out += [f'"{keys[t]}" = ({t})' for t in order]
    for i, rows in enumerate(grids):
        out += ["", f'(1,1,{i + 1}) = {{"'] + rows + ['"}']
    return "\n".join(out) + "\n"


# ---------------------------------------------------------------- labels (Pillow)
def label_renders(levels, directory):
    from PIL import Image, ImageDraw, ImageFont
    directory = Path(directory)
    font_path = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

    def font(size):
        try:
            return ImageFont.truetype(font_path, size)
        except OSError:
            return ImageFont.load_default()

    colours = {"lift": (255, 214, 0), "stairs": (255, 140, 0), "tube": (0, 229, 255), "dock": (90, 255, 120)}
    labelled = []
    for L in levels:
        src = directory / f"{L.slug}.png"
        base = Image.open(src).convert("RGBA")
        T = base.width // W
        legend_h = 6 * T
        img = Image.new("RGBA", (base.width, base.height + legend_h + 3 * T), (12, 14, 20, 255))
        img.paste(base, (0, 3 * T))
        d = ImageDraw.Draw(img, "RGBA")

        def box(x1, y1, x2, y2):
            return (x1 - 1) * T, 3 * T + (H - y2) * T, x2 * T, 3 * T + (H - y1 + 1) * T

        def text_in(rect, text, fill=(255, 255, 255, 255), sizes=(26, 22, 18, 15, 13, 11), back=(0, 0, 0, 150)):
            px1, py1, px2, py2 = box(*rect)
            bw, bh = px2 - px1, py2 - py1
            best = None
            for s in sizes:
                f = font(s)
                words, lines, cur = text.split(), [], ""
                for w in words:
                    trial = (cur + " " + w).strip()
                    if d.textlength(trial, font=f) <= bw - 4 or not cur:
                        cur = trial
                    else:
                        lines.append(cur)
                        cur = w
                lines.append(cur)
                tw = max(d.textlength(ln, font=f) for ln in lines)
                th = len(lines) * (s + 3)
                best = (f, lines, tw, th, s)
                if tw <= bw - 2 and th <= bh - 2:
                    break
            f, lines, tw, th, s = best
            cx, cy = (px1 + px2) / 2, (py1 + py2) / 2
            d.rectangle((cx - tw / 2 - 3, cy - th / 2 - 2, cx + tw / 2 + 3, cy + th / 2 + 1), fill=back)
            for i, ln in enumerate(lines):
                lw = d.textlength(ln, font=f)
                d.text((cx - lw / 2, cy - th / 2 + i * (s + 3)), ln, font=f, fill=fill, stroke_width=2, stroke_fill=(0, 0, 0, 255))

        d.text((T, T // 2), f"Station Crew draft - z{L.z}: {L.title}", font=font(2 * T - 8), fill=(255, 255, 255, 255))
        for r in L.rooms:
            if r.label:
                text_in((r.x1, r.y1, r.x2, r.y2), r.name)
        for (name, x1, y1, x2, y2) in L.notes:
            d.rectangle(box(x1, y1, x2, y2), outline=(200, 200, 200, 200), width=2)
            text_in((x1, y1, x2, y2), name, fill=(220, 230, 255, 255))
        for key, (label, kind, (x1, y1, x2, y2), *_rest) in LINKS.items():
            c = colours[kind]
            d.rectangle(box(x1 - 1, y1 - 1, x2 + 1, y2 + 1), outline=c + (255,), width=5)
            f = font(20)
            px1, py1, px2, py2 = box(x1 - 1, y1 - 1, x2 + 1, y2 + 1)
            tw = d.textlength(key, font=f)
            d.rectangle(((px1 + px2) / 2 - tw / 2 - 3, py1 - 26, (px1 + px2) / 2 + tw / 2 + 3, py1 - 1), fill=(0, 0, 0, 200))
            d.text(((px1 + px2) / 2 - tw / 2, py1 - 25), key, font=f, fill=c + (255,))
        for (x, y, name) in L.airlocks:
            d.rectangle(box(x, y, x, y), outline=colours["dock"] + (255,), width=5)
        # legend
        ly = 3 * T + base.height + T // 2
        f = font(T - 4)
        items = [("lift", "Turbolift shaft (TL-A, TL-B)"), ("stairs", "Stairwell (ST-N, ST-S)"),
                 ("tube", "Jefferies tube shaft: ladder and hatch (JT-1 to JT-6)"), ("dock", "Airlock / docking port in the hull")]
        x = T
        for kind, text in items:
            d.rectangle((x, ly, x + T, ly + T), outline=colours[kind] + (255,), width=5)
            d.text((x + T + 10, ly - 2), text, font=f, fill=(255, 255, 255, 255))
            x += T + 30 + int(d.textlength(text, font=f))
        docks = sorted({name for (_x, _y, name) in L.airlocks})
        line2 = "Hull: habitat shell (dark). Vertical links sit at the same x,y on every level. 1 tile = 32 px. Map 120 x 100 tiles."
        d.text((T, ly + T + 14), line2, font=f, fill=(200, 210, 225, 255))
        d.text((T, ly + 2 * T + 28), "Docks on this level: " + (", ".join(docks) if docks else "none (sealed storey, reached by Jefferies tubes)"),
               font=f, fill=(200, 210, 225, 255))
        out = directory / f"{L.slug}-labelled.png"
        img.convert("RGB").save(out)
        labelled.append(img.convert("RGB"))
        print("wrote", out)
    # overview: all five side by side
    scale = 0.4
    thumbs = [im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS) for im in labelled]
    gap = 24
    sheet = Image.new("RGB", (sum(t.width for t in thumbs) + gap * (len(thumbs) + 1), thumbs[0].height + 2 * gap), (12, 14, 20))
    x = gap
    for t in thumbs:
        sheet.paste(t, (x, gap))
        x += t.width + gap
    out = directory / "overview-all-levels.png"
    sheet.save(out)
    print("wrote", out)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="fail if the committed map differs from the generator")
    parser.add_argument("--label", metavar="DIR", help="label the level renders in DIR and build the overview (needs Pillow)")
    parser.add_argument("--rooms", action="store_true", help="print the room list per level")
    args = parser.parse_args(argv)
    levels = build_levels()
    text = render_dmm(levels)
    if args.check:
        if not MAP_PATH.exists() or MAP_PATH.read_text() != text:
            print(f"{MAP_PATH.relative_to(ROOT)} is stale; run tests/station_crew/build_map.py", file=sys.stderr)
            return 1
        print("station crew map is current")
        return 0
    MAP_PATH.write_text(text)
    print(f"wrote {MAP_PATH.relative_to(ROOT)}: {W}x{H}x{len(levels)}")
    if args.rooms:
        for L in levels:
            names = sorted({a.split(" - ", 1)[1] for a in L.area.values() if a and a != L.structure_area})
            print(f"z{L.z} {L.title}: " + "; ".join(names))
    if args.label:
        label_renders(levels, args.label)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

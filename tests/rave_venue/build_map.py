#!/usr/bin/env python3
"""Generate the rave venue: a concert hall whose three storeys can all be seen at once.

The hall is a tall room open to its glass roof. Each gallery is set back three
tiles further from the middle than the one below it, so a camera on the top
gallery (or a tilted one) sees the dance floor, the first gallery and the second
gallery side by side, with nothing hidden under a floor. The south side has no
gallery: that is the side a side view looks in from.

The map is authored as four z-levels, maps/WIP/rave_venue_levels.dmm (street,
first gallery, second gallery, roof), and folded into storeys of the street level
by byond-devtools `storeys`, maps/WIP/rave_venue.dmm. It is a candidate for the
rave video: it is not in any vote list and has no round mode.

  python3 tests/rave_venue/build_map.py            write the levels
  python3 tests/rave_venue/build_map.py --check    fail if they are stale
  python3 tests/rave_venue/build_map.py --fold DEVTOOLS --byond BIN   write the folded map too

The lighting rig is truss with a walkway beside every length of it, so that each
lamp can be reached on foot. The back rig and the two sides hang at the height of
the second gallery. The front rig hangs one storey lower: the 2.5D view draws a
storey three rows of tiles high, and from the second gallery the rig would cover
the band. The band stands on the stage in front of the video screen. Nothing hangs
from the roof, which cameras look in through: speakers hang from towers that stand
on the floor, and the mirror ball from the truss over the screen.
"""
from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tests/station_crew"))
from station_kit import P as STATION  # noqa: E402

LEVELS_PATH = ROOT / "maps/WIP/rave_venue_levels.dmm"
FOLDED_PATH = ROOT / "maps/WIP/rave_venue.dmm"
W, H = 60, 40
BX, BTOP = 15, 38  # the building's west wall and north wall
S, I, C = "/obj/structure/", "/obj/item/", "/obj/structure/concert/"
OPEN = "/turf/floor/broken_floor"
INSIDE, OUTSIDE = "/area/caribbean/roofed", "/area/caribbean/no_mans_land"
BRICK, PLASTER = "/turf/wall/brick", "/turf/wall/cement"

FLOOR = {
    "resin": "/turf/floor/plating/concrete", "wood": "/turf/floor/plating/concrete", "steel": "/turf/floor/plating/concrete",
    "concrete": "/turf/floor/plating/concrete", "grass": "/turf/floor/grass", "road": "/turf/floor/plating/road",
}
CARPET = "/obj/covers/club_carpet"
# What is laid over the concrete. The game's own carpets are woven in a lattice, so these are the plain ones.
# Boards make fine stripes, so the bars and landings have brown carpet too.
FINISH = {"wood": CARPET + "/umber", "steel": "/obj/covers/dance_floor", "purple": CARPET + "/plum", "blue": CARPET + "/navy", "red": CARPET + "/wine",
          "teal": CARPET + "/teal", "black": CARPET}
DANCE, DECK, LIP = "/obj/covers/dance_floor", "/obj/covers/stage_deck", "/obj/covers/stage_deck/lip"
FRONT = "/obj/structure/railing/built/gallery_front"
PIPE = "/obj/structure/railing/built/steel_pipe"
VIOLET, SEA, ROSE, AMBER, INDIGO = "#7A5CFF", "#22A6C8", "#C64B9A", "#E0934A", "#4A62E0"

# One character is one tile: its things, in drawing order. "name:dir" turns it.
K = {
    # stage and sound
    "X": ["=" + C + "tower"], "<": ["=" + C + "line_array"], "U": ["=" + C + "sub"], "w": ["=" + C + "wedge:2"], "B": ["=" + C + "decks"],
    "O": ["=" + C + "sound_desk"], "a": ["=" + C + "amp_rack"], "f": ["=" + C + "flight_case"], "h": ["=" + C + "hazer"],
    "0": ["=" + C + "flight_case/open"], "9": ["=" + C + "flight_case/open/lamps"],
    "Q": ["=" + C + "confetti"], "I": ["=" + C + "truss_leg"], "x": ["=" + C + "barrier"], "i": ["=" + C + "wedge:2"],
    # bars
    "K": ["=" + S + "table/rack/shelf/store", "whiskey", "gin", "rum"], "J": ["=" + S + "table/rack/shelf/store", "wine", "vodka", "cognac"],
    "D": ["booze"], "C": ["mtable", "glass"], "b": ["=" + I + "weapon/barstool/black"], "H": ["=" + S + "table/marble", "beermug", "glass"],
    # lounges: a sofa is its end, middles and other end, and "l" and "r" are the sides of whoever sits in it
    "s": ["fsofa_r:2"], "S": ["fsofa:2"], "z": ["fsofa_l:2"], "1": ["fsofa_l:1"], "2": ["fsofa:1"], "3": ["fsofa_r:1"],
    "T": ["gtable", "wine"], "t": ["gtable", "glass"], "p": ["plant"], "W": ["billiard"], "j": ["jukebox"], "e": ["arcade"],
    "m": ["v_drinks:2"], "c": ["v_snack:2"], "V": ["rope"], "^": ["chair:1"], "u": ["chair:2"],
    # rooms
    "o": ["clothes"], "l": ["locker"], "k": ["shelf", "box"], "n": ["wtable", "desklamp"], "E": ["medbed"], "Z": ["toilet:4"],
    "N": ["sink:8"], "L": ["=" + C + "light_desk"], "q": ["wtable", "=" + S + "modular_computer/desktop"], "P": ["piano"],
    # the band
    "&": ["=" + C + "drum_kit"], "$": ["=" + S + "piano/stage_keyboard"], "|": ["=" + C + "mic_stand"], "?": ["=" + S + "postwar_appliance/guitar_amp"],
    "%": ["=/obj/covers/catwalk/dark"],
    "v": ["bin"], "A": ["aid"], "y": ["workbench"], "d": ["toolrack"],
    # ways up
    "R": ["stair_up"], "r": ["stair_down"],
    # odds and ends
    "/": ["keg"], "@": ["poker", "beermug"], "(": ["chair:4"], ")": ["chair:8"], "5": ["linen"], "6": ["crate"], "8": ["wcooler"], "7": ["fridge"], "4": ["coffee"],
    ";": ["=" + C + "cable_ramp"],
    # plant on the roof
    "g": ["ahu"], "G": ["watertank"], "Y": ["dish"], "F": ["bench"], "M": ["=" + S + "lamp/lamp_big/alwayson"],
    ".": [], "_": [], ",": [], ":": [],
}
# The way each flight climbs, by its lower storey and tile. Both of its pieces face that way: the view draws the steps by it.
NORTH, SOUTH, EAST, WEST = 1, 2, 4, 8
STEP = {NORTH: (0, 1), SOUTH: (0, -1), EAST: (1, 0), WEST: (-1, 0)}
FLIGHTS = {
    (0, 32, 14): WEST, (0, 17, 29): EAST, (0, 44, 29): WEST,
    (1, 17, 26): WEST, (1, 44, 26): EAST,
    (2, 44, 7): EAST, (2, 44, 33): EAST,
}
WAYS_OUT_OF_FLOOR = {".", ",", ":", "b", "^", "u", "F", "R", "r", "s", "S", "z", "1", "2", "3", "w", "h", "i", "E", "Z", "_", "(", ")", ";", "%", "|", "?"}

# ---------------------------------------------------------------- storey 0: the street, the floor and the stage
# Cases and racks only stand where their job shows: unloaded in the dock, waiting to be rolled on beside the stage, put away
# in the gear store, and racks in the dimmer room and behind the speakers. Every group of cases has an open one.
BACK = [  # dressing room | crew room | loading dock
    ("#nnnnoool#", "mc7T4..lloo", "#XXUU..f0f#"),
    ("#^^^^...l#", "...........", "#........9#"),
    ("#....t...#", ".(TT)(@)...", "+.........G"),
    ("#psSSz.v.#", ".(TT)(@)...", "#.........G"),
    ("#.(tt)P..+", "......@...8", "#.........#"),
    ("#p.123..p#", "p.123...v.p", "#dy.....pv#"),
]
DOORS_N = "######+########+##########+#####"
FLOOR_0 = [  # bar | stage and dance floor | booths
    ("#p.....", "p.uuu......uuu.8.p", "....p.#"),
    ("#.R.oo.", "..................", "....R.#"),
    ("#l...oo", "aa.f0...h.....||aa", "..lll.#"),
    ("##+####", "..................", "#####+#"),
    ("#D.Cb..", "X,,[YYYYYYYYYY],,X", "..sSSz#"),
    ("#K.Cb.H", "U*??,,,,,,,,,,,,*U", "I..TT.#"),
    ("#J.C...", "U,+,,&,,B_,,$,,+,U", "..1223#"),
    ("#K.Cb.I", "<Qw,,,,w,,w,,,,wQ<", "..p..p#"),
    ("#/.Cb..", "x------,|,,------x", "H.sSSz#"),
    ("#K.C..H", "xxxxxx.,,,,.xxxxxx", "b..TT.#"),
    ("#K.Cb..", "::::::x,,,,x::::::", "I.1223#"),
    ("#J.Cb.I", "::::::x----x::::::", "..pmcp#"),
    ("#D.C..b", "::::::::::::::::::", "H.....#"),
    ("#/CC.bH", "::::::::::::::::::", "b.sSSz#"),
    ("#......", "::::::::::::::::::", "I..TT.#"),
    ("#sSz@..", ":::::::8tt8:::::::", "..1223#"),
    ("#(t)..I", ":::::::v..R:::::::", "p..p.v#"),
]
DOORS_S = "##########++########++##########"
FRONT_0 = [  # washroom and first aid | foyer | cloakroom
    ("#ZZZZ..N#", "p..sSz..sSz..p", "#oooooo.#"),
    ("#......N#", "c............m", "#.......#"),
    ("#8...5..+", "....V....V....", "#oooooo.#"),
    ("#########", "m...V....V...c", "#.......#"),
    ("#EA.....+", "....VCCCCV...v", "#CCCCC.p#"),
    ("#E..n^nl#", "pt....^^......", "+......p#"),
]
STREET_0 = "##==####==#++#=##=#++#==####==##"

# ---------------------------------------------------------------- storey 1: the first gallery
BACK_1 = [  # green room | video studio | dimmer room
    ("#sSSz.KDj#", "qqq.kkk.qqq", "#aaaa.aaaa#"),
    ("#.TT....8#", "^^^.....^^^", "#.........#"),
    ("#......W.#", "p..........", "+..yy.nq..#"),
    ("#p1223...#", ".TTTT..sSz.", "#..^^.^^..#"),
    ("#.....(@.+", ".^..^..(t).", "#.........#"),
    ("#p..oo..p#", "p.kk......p", "#kk...d.v.#"),
]
FLOOR_1 = [
    ("#p.....", "p..(TT)...sSSz.8.p", "....p.#"),
    ("#.r....", ".......uu.........", "....r.#"),
    ("#(t....", "..!....L_....!....", "....t)#"),
    ("#sSz.t.", "                  ", "p.j..k#"),
    ("#.R..^.", "                  ", "H...R.#"),
    ("#ttt..H", "                  ", ".....t#"),
    ("#123..b", "                  ", "b.WW.u#"),
    ("#p...p.", "                  ", "H....t#"),
    ("#sSSz.H", "                  ", "b.....#"),
    ("#.TT..b", "                  ", ".sSSz.#"),
    ("#1223..", "                  ", "H.TT.p#"),
    ("#p...H.", "                  ", "b1223.#"),
    ("#KJKD.b", "                  ", "......#"),
    ("#...C.H", "                  ", "H.tut.#"),
    ("#.CCC..", "%%%%%%%%%%%%%%%%%%", "..ttt.#"),
    ("#.p....", "       .O_.       ", "......#"),
    ("#123.tp", "       .^.r       ", "p..mcm#"),
]
DOORS_S1 = "####+####==============####+####"
FRONT_1 = [
    "#tp.....sSSz..sSSz..sSSz.....pt#",
    "#K.......tt....tt....tt....mcm.#",
    "#D.CC..1223..1223..1223..p...).#",
    "#K..Cb.....p.....p.....j..eee.p#",
    "#K..Cb.WW..H..WW..H..WW.u......#",
    "#CCCC..b...b.122223.b..(@).p.kk#",
]
STREET_1 = "##==####====##====##====####==##"

# ---------------------------------------------------------------- storey 2: the second gallery
BACK_2 = [  # rehearsal room | gear store | workshop
    ("#XU.?.?UX#", "kkkkk.kkkkk", "#kkk.dd.yy#"),
    ("#....&...#", "...........", "#.........#"),
    ("#P.....v.#", "kk..ff0.kk.", "+..yyy...p#"),
    ("#^...|...#", "kk..ff9..UU", "#..^^^....#"),
    ("#.13..t..+", "...........", "#.......R.#"),
    ("#p.^^^..p#", "p..???....p", "#kk...ll.v#"),
]
SIDE_2 = ["p..", "t.!", ".r.", "u.H", "t.b", "^..", "..H", "j.!", "..b", "t.H", "^.b", "p.H", "k.!", "u.b", "t.H"]
CATWALKS = {1: 16, 2: 28}  # storey: row of the rig's catwalk there, open to the gallery at both ends
FLOOR_2 = [
    ("#p.....", "p..sSSz.....(t)..p", "....p.#"),
    ("#......", "..................", "......#"),
] + [("#" + side + ("%" if y == CATWALKS[2] else " ") * 3, ("%" if y == CATWALKS[2] else " ") * 18, ("%" if y == CATWALKS[2] else " ") * 3 + side[::-1].replace("j", "e").replace("k", "m") + "#")
      for y, side in zip(range(28, 13, -1), SIDE_2)]
DOORS_S2 = "##+##======================##+##"
FRONT_2 = [
    "#...sSSz...ee..ee..ee...sSSz...#",
    "#K...tt..p...(t)....p....tt.tp.#",
    "#D.CC...WW..e...WW..@...1223..u#",
    "#J..Cb...........p......p..p..t#",
    "#K..Cb...(t)..(t)..(t)...H..H..#",
    "#CCC..p...^....^....^...b..b.R.#",
]

# ---------------------------------------------------------------- storey 3: the roof
ROOF_N = ["~" * 32] + ["~gg..GG..gg...YY...GG..gg...GG.~", "~..............................~", "~gg..GG..gg...yy...GG..gg...GG.~",
                       "~..............................~", "~..FF..v.........FF..........r.~", "~..............................~"] + ["~" * 32]
ROOF_S = [
    "~" * 32,
    "~p.sSSz.p..sSSz..p..sSSz..p.pp.~",
    "~...TT......TT.......TT........~",
    "~KD..C.........................~",
    "~J...Cb..H..H..p..H..H..p......~",
    "~K...Cb..b..b.....b..b.......p.~",
    "~CCCC..p...1223..p..1223..p..r.~",
    "~" * 32,
]


class Level:
    def __init__(self, z, title):
        self.z, self.title = z, title
        self.turf, self.area, self.things, self.char = {}, {}, {}, {}

    def put(self, x, y, turf, area, things=(), char="."):
        self.turf[x, y], self.area[x, y], self.things[x, y], self.char[x, y] = turf, area, list(things), char

    def add(self, x, y, *things):
        self.things[x, y] += things

    def solid(self, x, y):
        return self.turf.get((x, y), "").startswith("/turf/wall") or self.char.get((x, y)) == "="


def thing(key, **over):
    """-> map text of a palette key ("fsofa:2") or a type path ("=/obj/...")."""
    d = None
    if ":" in key:
        key, d = key.rsplit(":", 1)
    path = key[1:] if key.startswith("=") else STATION[key]
    if d:
        over = {"dir": d, **over}
    if not over:
        return path
    extra = "; ".join(f"{k} = {v}" for k, v in over.items())
    return path[:-1] + "; " + extra + "}" if path.endswith("}") else path + "{" + extra + "}"


def colours(*names):
    return "list(" + ", ".join(f'"{c}"' for c in names) + ")"


def lamp(kind, head_start, *names, **over):
    return thing("=" + C + "light/" + kind, on=1, head_start=head_start, colours=colours(*names), **over)


def rows(level, ytop, lines, floor, area, room=None):
    """Lays rows of characters from x = BX, the first at ytop."""
    for r, line in enumerate(lines):
        line = "".join(line)
        if len(line) != 32:
            raise SystemExit(f"storey {level.z - 1} row {ytop - r}: {len(line)} wide, not 32: {line!r}")
        for c, ch in enumerate(line):
            x, y = BX + c, ytop - r
            fl = floor(c, y) if callable(floor) else floor
            edge = c in (0, 31) or y in (BTOP, 6)
            if ch == " ":
                level.put(x, y, OPEN, INSIDE, char=" ")
            elif ch == "#":
                level.put(x, y, BRICK if edge else PLASTER, INSIDE, char="#")
            elif ch == "=":
                level.put(x, y, FLOOR["steel"], INSIDE, [STATION["window"]], "=")
            elif ch == "+" and not (level.z == 1 and y == 24):
                level.put(x, y, FLOOR["steel"], INSIDE, [STATION["door"]], "+")
            elif ch == "G" and level.z == 1:
                level.put(x, y, FLOOR["steel"], INSIDE, [STATION["gdoor"]], "+")
            else:
                level.put(x, y, FLOOR.get(fl, FLOOR["concrete"]), INSIDE, special(level, ch, c, y, None if ch == "%" else FINISH.get(fl)), ch)


def special(level, ch, c, y, finish=None):
    """The things of one floor tile, with the stage's own floors and lights."""
    out = []
    if level.z == 1:
        on_stage = 8 <= c - 0 <= 23 and 23 <= y <= 26 or 14 <= c <= 17 and 20 <= y <= 22
        if ch == ":" or 7 <= c <= 24 and 14 <= y <= 18:
            out.append(DANCE)
        elif ch == "-":
            return [LIP]
        elif on_stage:
            out.append(DECK)
    if finish and not out:
        out.append(finish)
    if ch == "[":
        return out + [lamp("panel/screen/left", 0, VIOLET, SEA, ROSE)]
    if ch == "]":
        return out + [lamp("panel/screen/right", 0.92, VIOLET, SEA, ROSE)]
    if ch == "Y" and level.z == 1:
        return out + [lamp("panel/screen", (c - 10) / 12, VIOLET, SEA, ROSE)]
    if ch == "*":
        return out + [lamp("stand", 0.1 if c < 16 else 0.6, ROSE, VIOLET, INDIGO)]
    if ch == "+":
        return out + [lamp("par", 0.35 if c < 16 else 0.85, SEA, INDIGO, VIOLET, rest_angle=180)]
    if ch == "!":
        turn = 0 if 7 <= c <= 24 else (-68 if c < 16 else 68)
        return out + [thing("=" + C + "light/follow_spot", on=1, rest_angle=turn, swing=14, head_start=round((c * 7 + y * 3) % 10 / 10, 1))]
    if ch not in K:
        raise SystemExit(f"no legend for {ch!r}")
    return out + pieces(level, ch, BX + c, y)


def pieces(level, ch, x, y):
    """The things a character stands for. Stairs are turned the way their flight climbs."""
    if ch in "Rr":
        return [thing(K[ch][0], dir=FLIGHTS[level.z - (1 if ch == "R" else 2), x, y])]
    return [thing(k) for k in K[ch]]


def rails(level, xs, ys, kind):
    """Rails on every floor tile that looks over open air."""
    for x in xs:
        for y in ys:
            if level.char.get((x, y), " ") in " #=+" or level.char.get((x, y)) == "r" and level.z == 2 and x == BX + 17:
                continue
            for d, (dx, dy) in ((1, (0, 1)), (2, (0, -1)), (4, (1, 0)), (8, (-1, 0))):
                if level.char.get((x + dx, y + dy)) == " ":
                    level.add(x, y, thing("=" + (PIPE if level.char[x, y] == "%" else kind), dir=d))


def strips(level, xs, ys, start):
    """Light strips along the front of a gallery. The lower one starts first, so a chase climbs the building."""
    for x in xs:
        for y in ys:
            if level.char.get((x, y), " ") in " #=+%":
                continue
            for d, (dx, dy) in ((1, (0, 1)), (2, (0, -1)), (4, (1, 0)), (8, (-1, 0))):
                if level.char.get((x + dx, y + dy)) == " ":
                    level.add(x, y, lamp("panel/strip", round(start + 0.3 * (30 - y) / 16, 2), VIOLET, ROSE, SEA, dir=d))


# Gear with a picture two tiles high. It covers the foot of the wall behind it, so no light hangs there.
TALL = tuple(C + name for name in ("tower", "line_array", "amp_rack", "truss_leg", "light/stand", "light/follow_spot", "light/panel/screen"))


def wall_lights(level):
    """Light tubes: along the north wall of every room, the front wall and the sides of the building."""
    for (x, y), ch in sorted(level.char.items()):
        if ch == "=" and y == 13 and x % 5 == 0:
            level.add(x, y, thing("light:2"))
        if ch != "#":
            continue
        inside = lambda dx, dy: level.char.get((x + dx, y + dy), "#") not in "#=+ ~"
        hidden = any(t.startswith(TALL) for t in level.things.get((x, y - 1), ()))
        if y > 6 and not 14 <= y <= 30 and x % 4 == 1 and inside(0, -1) and not hidden:
            level.add(x, y, thing("light:2"))
        if y == 31 and x % 6 == 2 and inside(0, 1):
            level.add(x, y, thing("light:1"))
        elif y == 6 and x % 5 == 0 and inside(0, 1):
            level.add(x, y, thing("light:1"))
        elif x in (BX, BX + 31) and y % 6 == 3 and inside(1 if x == BX else -1, 0):
            level.add(x, y, thing("light:4" if x == BX else "light:8"))


def house_lights(level):
    """Warm lamps over the bars, lounges and back rooms, which the stage lights don't reach."""
    for c in (4, 7, 13, 18, 24, 28):
        for y in (34, 9):
            if level.char.get((BX + c, y), "#") not in "#=+ ":
                level.add(BX + c, y, thing("=" + C + "light/house", on=1))


def street(level):
    """The road, the pavement and the yards on either side of the building."""
    for y in range(1, H + 1):
        for x in range(1, W + 1):
            if (x, y) in level.turf:
                continue
            if y <= 3:
                level.put(x, y, FLOOR["road"], OUTSIDE, char=",")
            elif y <= 5:
                level.put(x, y, FLOOR["concrete"], OUTSIDE, char=",")
            else:
                level.put(x, y, FLOOR["grass" if x < BX else "concrete"], OUTSIDE)

    def at(x, y, *keys, ch="p"):
        level.add(x, y, *[thing(k) for k in keys])
        level.char[x, y] = ch

    # The queue along the front.
    for x in list(range(17, 25)) + list(range(37, 45)):
        at(x, 5, "=" + C + "barrier")
    for x in (28, 32):
        at(x, 5, "rope")
    for x in (3, 13, 47, 58):
        at(x, 5, "bin")
    # West: the garden, tables under trees, a food stall and a bar.
    stall = "=" + S + "vending/sales/market_stall/prepared"
    for x, y in ((3, 36), (6, 36), (9, 36), (3, 24)):
        at(x, y, stall)
    for x, y in ((3, 31), (8, 32), (12, 30), (4, 27), (9, 26), (13, 25), (5, 20), (10, 21), (3, 16), (8, 15), (12, 17), (5, 11), (10, 10), (13, 13)):
        at(x, y, "wtable", "beermug", "glass")
        at(x - 1, y, "wchair:4", ch="u")
        if x < 13:
            at(x + 1, y, "wchair:8", ch="u")
    for x, y in ((12, 37), (2, 33), (11, 34), (6, 29), (2, 22), (12, 22), (7, 18), (2, 13), (11, 12), (7, 8), (13, 7)):
        at(x, y, "tree" if (x + y) % 2 else "bush")
    for x, y in ((4, 34), (9, 29), (2, 28), (7, 24), (11, 19), (4, 18), (9, 13), (3, 8), (12, 28), (5, 15), (10, 7), (8, 21)):
        at(x, y, "flowers", ch=".")
    for x, y in ((14, 36), (14, 21), (14, 9), (1, 30), (1, 18), (1, 8)):
        at(x, y, "=" + S + "lamp/streetlight/alwayson", ch=".")
    # East: the yard where the show is unloaded and powered.
    for x, y in ((49, 37), (52, 37), (55, 37)):
        at(x, y, "container")
    for x, y in ((50, 28), (52, 28), (54, 28), (56, 28)):
        at(x, y, "genset")
    for x, y in ((50, 26), (54, 26)):
        at(x, y, "bigxfmr")
    for x, y in ((58, 27), (58, 25), (58, 23)):
        at(x, y, "fueltank")
    # What has just come out of the middle container, on its way in through the roller door.
    for x, y, kind in ((52, 35, ""), (53, 35, ""), (54, 35, "/open"), (49, 34, "")):
        at(x, y, "=" + C + "flight_case" + kind)
    for x, y in ((49, 20), (52, 19), (58, 15), (47, 12), (50, 11)):
        at(x, y, "pallet")
    for x in range(48, 58):
        at(x, 9, "=" + C + "barrier")
    for x, y in ((57, 12), (57, 7), (47, 7)):
        at(x, y, "dumpster")
    for x, y in ((53, 13), (55, 14), (50, 14), (47, 27), (47, 19)):
        at(x, y, "=" + S + "lamp/streetlight/alwayson" if x % 2 else "barrel")


def build():
    ground, first, second, roof = Level(1, "Street, dance floor and stage"), Level(2, "First gallery"), Level(3, "Second gallery"), Level(4, "Roof")
    blank = "#" * 32
    back_floor = lambda c, y: "blue" if c < 9 and 33 <= y <= 36 else ("concrete" if c > 21 else "wood")
    rows(ground, BTOP, [blank] + BACK + [DOORS_N], back_floor, INSIDE)
    rows(ground, 30, FLOOR_0, lambda c, y: "steel" if y >= 27 or 7 <= c <= 24 or c <= 3 else ("red" if c >= 27 else "wood"), INSIDE)
    rows(ground, 13, [DOORS_S] + FRONT_0 + [STREET_0], lambda c, y: "purple" if 9 <= c <= 22 else "wood", INSIDE)

    rows(first, BTOP, [blank] + BACK_1 + [DOORS_N], lambda c, y: "teal" if c < 9 else ("concrete" if c > 21 else "wood"), INSIDE)
    rows(first, 30, FLOOR_1, lambda c, y: "steel" if y >= 28 or 7 <= c <= 24 else ("purple" if c <= 4 else "blue" if c >= 27 else "wood"), INSIDE)
    rows(first, 13, [DOORS_S1] + FRONT_1 + [STREET_1], lambda c, y: "teal" if 6 <= c <= 24 and y >= 10 else "wood", INSIDE)

    rows(second, BTOP, [blank] + BACK_2 + [DOORS_N], lambda c, y: "red" if c < 9 else "concrete", INSIDE)
    rows(second, 30, FLOOR_2, lambda c, y: "steel" if y >= 29 else "wood", INSIDE)
    rows(second, 13, [DOORS_S2] + FRONT_2 + [STREET_1], lambda c, y: "black" if c > 6 and y >= 9 else "wood", INSIDE)

    # The rig. Truss runs along both sides of the front catwalk, along the front of the back one, over the top of the
    # video screen, and down the edge of each side gallery, so every lamp has a walkway next to it. Every lamp faces out
    # from the walkway beside it: the stage side of the front catwalk lights the band, the other side the back rows. The
    # lounge windows are close behind those, so the beams there are short and no laser points that way. The lighting cage
    # opens onto the front catwalk, so there is no truss between the two.
    back, front = (second, 27, 14), CATWALKS[1]
    for (level, y, up), run, movers, lasers, strobes in (
        (back, range(4, 28), (5, 7, 10, 12, 19, 21, 24, 26), (9, 22), (14, 17)),
        ((first, front + 1, -12), range(7, 25), (7, 9, 11, 13, 18, 20, 22, 24), (8, 15, 16, 23), ()),
        ((first, front - 1, 12), (*range(7, 14), *range(18, 25)), (7, 9, 11, 13, 18, 20, 22, 24), (), (10, 12, 19, 21)),
    ):
        for c in run:
            level.add(BX + c, y, thing("=" + C + "truss", dir=1 if up > 0 else 2, pixel_y=up))
        short = {"beam_length": 0.45} if y == front - 1 else {}
        ahead = (lambda fan: 180 - fan) if y == front + 1 else (lambda fan: fan)
        for i, c in enumerate(movers):
            pair = (VIOLET, SEA) if i % 2 == (y == front - 1) else (ROSE, INDIGO)
            level.add(BX + c, y, lamp("mover", round((i * 3 + y) % 8 / 8, 3), *pair, rest_angle=ahead(round((15.5 - c) * -1.6)), pixel_y=up, **short))
        for c in lasers:
            level.add(BX + c, y, thing("=" + C + "light/laser", on=1, head_start=0.25 if c < 16 else 0.75, rest_angle=ahead((15 - c) * -2), pixel_y=up))
        for c in strobes:
            level.add(BX + c, y, thing("=" + C + "light/strobe", on=1, pixel_y=up))
    for c, side in ((4, -1), (27, 1)):
        for y in range(17, 27):
            second.add(BX + c, y, thing("=" + C + "truss", dir=4 if side > 0 else 8, pixel_x=side * 12))
        for i, y in enumerate((18, 21, 23, 25)):
            second.add(BX + c, y, lamp("mover", round((i * 3 + c) % 8 / 8, 3), AMBER, ROSE, rest_angle=side * 75, pixel_x=side * 12))
    second.add(BX + 15, back[1] - 1, thing("=" + C + "mirror_ball", pixel_x=16))  # its arm is clamped to the truss

    # Lamps at the foot of the stage, so that the singer and the DJ don't stand in the dark between the beams.
    for c, y in ((14, 20), (17, 20), (13, 23), (18, 23)):
        ground.add(BX + c, y, lamp("par", c / 31, AMBER, ROSE, VIOLET, rest_angle=180))

    hall_x, hall_y = range(BX + 1, BX + 31), range(14, 31)
    rails(first, hall_x, hall_y, FRONT)
    rails(second, hall_x, hall_y, FRONT)
    for level, start in ((first, 0.0), (second, 0.4)):
        strips(level, hall_x, hall_y, start)
    for level in (ground, first, second):
        wall_lights(level)
        house_lights(level)

    # The roof: a terrace in front, plant behind, glass over the hall (open here, so that cameras see in).
    for top, lines in ((BTOP, ROOF_N), (13, ROOF_S)):
        for r, line in enumerate(lines):
            for c, ch in enumerate(line):
                x, y = BX + c, top - r
                if ch == "~":
                    roof.put(x, y, FLOOR["concrete"], OUTSIDE, char="~")
                else:
                    roof.put(x, y, FLOOR["wood" if y < 14 else "concrete"], OUTSIDE, [FINISH["wood"]] * (y < 14) + pieces(roof, ch, x, y), ch)
    # A parapet rail round each part of it.
    for (x, y), ch in list(roof.char.items()):
        if ch == "~":
            for d, (dx, dy) in ((1, (0, 1)), (2, (0, -1)), (4, (1, 0)), (8, (-1, 0))):
                if (x + dx, y + dy) not in roof.char:
                    roof.add(x, y, thing("=" + PIPE, dir=d))
    street(ground)
    for level in (first, second, roof):
        for y in range(1, H + 1):
            for x in range(1, W + 1):
                if (x, y) not in level.turf:
                    level.put(x, y, OPEN, OUTSIDE, char=" ")
    return [ground, first, second, roof]


def problems(levels):
    """-> a list of things wrong: tiles nobody can reach, blocked doors, stairs that don't line up."""
    out = []
    walk = WAYS_OUT_OF_FLOOR | {"+", "*"} - {"*"}
    seen = {(1, 30, 4)}
    queue = deque(seen)
    ok = lambda z, x, y: levels[z - 1].char.get((x, y)) in walk
    while queue:
        z, x, y = queue.popleft()
        steps = [(z, x + 1, y), (z, x - 1, y), (z, x, y + 1), (z, x, y - 1)]
        ch = levels[z - 1].char[x, y]
        if ch == "R":
            steps.append((z + 1, x, y))
        if ch == "r":
            steps.append((z - 1, x, y))
        for s in steps:
            if s not in seen and 1 <= s[0] <= 4 and ok(*s):
                seen.add(s)
                queue.append(s)
    for level in levels:
        cut = [(x, y) for (x, y), ch in level.char.items() if ch in ".,:+Rr" and (level.z, x, y) not in seen]
        if cut:
            out.append(f"storey {level.z - 1}: {len(cut)} tiles cut off, such as {sorted(cut)[:6]}")
        for (x, y), ch in level.char.items():
            if ch == "R" and levels[level.z].char.get((x, y)) != "r":
                out.append(f"storey {level.z - 1}: the stairs at {x},{y} lead nowhere")
            elif ch == "R":
                dx, dy = STEP[FLIGHTS[level.z - 1, x, y]]
                if not (ok(level.z, x - dx, y - dy) and ok(level.z + 1, x + dx, y + dy)):
                    out.append(f"storey {level.z - 1}: the stairs at {x},{y} have no floor at their foot or head")
            if ch == "+":
                sides = [(level.char.get((x - 1, y)), level.char.get((x + 1, y))), (level.char.get((x, y - 1)), level.char.get((x, y + 1)))]
                if not any(a in walk and b in walk for a, b in sides):
                    out.append(f"storey {level.z - 1}: the door at {x},{y} is blocked")
    return out


def bare(level):
    """-> share of indoor floor with neither a thing nor a carpet on it. The dance floor and the stage are left for people."""
    inside = [(ch, level.things[x, y]) for (x, y), ch in level.char.items() if BX < x < BX + 31 and 6 < y < BTOP and ch not in "#=+ ~:,-"]
    return sum(ch == "." and not any(CARPET in t and "umber" not in t for t in things) for ch, things in inside) / max(1, len(inside))


def render(levels):
    keys, body = {}, []
    letters = "abcdefghijklmnopqrstuvwxyz"
    for level in levels:
        lines = []
        for y in range(H, 0, -1):
            line = ""
            for x in range(1, W + 1):
                text = ",".join(level.things[x, y] + [level.turf[x, y], level.area[x, y]])
                if text not in keys:
                    n = len(keys)
                    keys[text] = letters[n // 676] + letters[n // 26 % 26] + letters[n % 26]
                line += keys[text]
            lines.append(line)
        body += ["", f'(1,1,{level.z}) = {{"'] + lines + ['"}']
    head = ["// Rave venue candidate: street, first gallery, second gallery, roof.", "// Generated by tests/rave_venue/build_map.py - edit the generator, not this file."]
    return "\n".join(head + [f'"{k}" = ({t})' for t, k in keys.items()] + body) + "\n"


def hung_free(line):
    """A map line without the floor board that `storeys` lays under everything, where a thing hangs over the open hall."""
    if C + "mirror_ball" in line:
        return re.sub(r"/obj/structure/loft/built\{[^}]*\},", "", line)
    return line


def fold(devtools, byond):
    cli = [shutil.which("node") or "node", str(Path(devtools).resolve() / "src/cli.js")]
    staging = FOLDED_PATH.with_name(".rave_venue_fold.dmm")
    shutil.copyfile(LEVELS_PATH, staging)
    try:
        with tempfile.TemporaryDirectory(prefix="rave-storeys-") as tmp:
            common = ["--root", str(ROOT), "--map", staging.relative_to(ROOT).as_posix()]
            patch = str(Path(tmp) / "storeys.json")
            for step in (["storeys", *common, "--dme", "civ13.dme", "--byond", str(byond), "--surface", "1", "--out", patch],
                         ["edit", *common, "--patch", patch, "--apply", "--inverse-out", str(Path(tmp) / "undo.json")],
                         ["resize", *common, "--max-z", "1", "--apply"]):
                done = subprocess.run(cli + step, capture_output=True, text=True)
                if done.returncode:
                    raise SystemExit(f"{step[0]} failed: {done.stdout[-3000:]}{done.stderr[-3000:]}")
                if step[0] == "storeys":
                    print(done.stdout[:1500])
        lines = [hung_free(line) for line in staging.read_text().split("\n") if not line.startswith("//")]
    finally:
        staging.unlink(missing_ok=True)
    head = "// Rave venue candidate, folded onto storeys of the street level.\n// Generated by tests/rave_venue/build_map.py --fold - edit the generator, not this file.\n"
    FOLDED_PATH.write_text(head + "\n".join(lines))


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--fold", metavar="DEVTOOLS")
    parser.add_argument("--byond", metavar="BIN")
    args = parser.parse_args()
    levels = build()
    wrong = problems(levels)
    for line in wrong:
        print("PROBLEM", line)
    for level in levels:
        print(f"storey {level.z - 1} {level.title}: {bare(level):.0%} of the floor indoors is bare")
    text = render(levels)
    if args.check:
        if wrong or not LEVELS_PATH.exists() or LEVELS_PATH.read_text() != text:
            print("the rave venue levels are stale or broken", file=sys.stderr)
            return 1
        return 0
    LEVELS_PATH.write_text(text)
    print("wrote", LEVELS_PATH.relative_to(ROOT))
    if args.fold:
        fold(args.fold, args.byond)
        print("wrote", FOLDED_PATH.relative_to(ROOT))
    return 1 if wrong else 0


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
"""Draw the big stage gear from every side for the 2.5D view: drum kit, keyboard, DJ decks, hanging speakers, truss tower.

The models are built and drawn as create_solid_models.py explains, in two sheets: concert_tilt.dmi, and for what
reaches farther than a tile concert_tilt_wide.dmi. Each stands where its flat picture does, pixel offset included.

  python3 tests/sprites/create_concert_solids.py            write both in icons/obj/
  python3 tests/sprites/create_concert_solids.py --check    compare with them
"""
import argparse
import math
import sys

from create_concert import CABLES, GELS, MICS
from create_solid_models import CASE, DARK, INK, ROOT, STEEL, Picture, Solid, dmi_bytes, mix
from dmi_compare import same_dmi

#: the size of a picture in each sheet, how far up it the middle of the tile's floor is, and what is in it (None: all the rest)
SHEETS = {
    ROOT / "icons/obj/concert_tilt_wide.dmi": ((104, 96), 32, ("drum_kit", "stage_keyboard", "dj_decks", "sound_desk", "light_desk", "mirror_ball")),
    ROOT / "icons/obj/concert_tilt.dmi": ((64, 104), 16, None),
}
SHELL, HOOP, SKIN, RIM, BRASS = (132, 42, 60), (172, 68, 86), (208, 204, 196), (172, 168, 162), (182, 148, 66)


def drum_kit():
    s = Solid(64, 44, 36, -16, -1)

    def drum(x, y, r, low, top):
        def skin(a, b, z, out):
            if z == top - 1:
                return RIM if out > 0.84 else SKIN
            return RIM if z in (low, top - 2) else SHELL

        s.drum(x, y, r, r, low, top, skin)

    def bass(x, y, z, out):
        if y == 14:
            return HOOP if out > 0.86 else INK if out > 0.76 else (60, 58, 68)
        if y == 29:
            return HOOP if out > 0.86 else SKIN
        return HOOP if out > 0.8 and (y < 16 or y > 27) else SHELL

    s.roll(32, 11, 11, 14, 30, bass)
    drum(18, 30, 6, 9, 17)
    drum(47, 31, 7, 3, 17)
    for foot in ((13, 27, 0), (21, 34, 0)):
        s.line((18, 30, 9), foot, STEEL)
    for x, y in ((41, 27), (52, 27), (47, 37)):
        s.box(x, y, 0, x + 1, y + 1, 4, STEEL)
    drum(26, 24, 5.5, 23, 31)
    drum(38, 24, 5.5, 23, 31)
    s.box(31, 22, 21, 33, 25, 27, STEEL)
    for x, y, z, r in ((9, 31, 21, 6), (14, 20, 32, 8), (51, 20, 32, 8.5)):  # the cymbals on their stands
        s.box(x, y, 0, x + 1, y + 1, z, STEEL)
        for a, b in ((-4, -2), (4, -2), (0, 4)):
            s.line((x, y, 5), (x + a, y + b, 0), STEEL)
        s.drum(x + 0.5, y + 0.5, r, r, z, z + 1, lambda a, b, c, out: (214, 184, 104) if out < 0.25 else (150, 118, 52) if out > 0.88 else BRASS)
    return s.drum(9.5, 31.5, 6, 6, 19, 20, (150, 118, 52))


def stage_keyboard():
    s = Solid(56, 14, 20, -12, 21)
    for y in (2, 11):
        s.line((8, y, 0), (46, y, 14), STEEL).line((46, y, 0), (8, y, 14), STEEL)
    for x in (6, 44):
        s.box(x, 1, 0, x + 3, 13, 1, INK)
    s.box(0, 0, 14, 56, 14, 19, lambda x, y, z: (48, 48, 58) if z == 18 else CASE)
    s.box(2, 8, 18, 54, 14, 19, lambda x, y, z: (40, 40, 48) if 9 < y < 12 and x % 5 < 2 else (222, 222, 216))
    s.box(20, 0, 15, 36, 1, 18, (28, 28, 34))
    for x in (6, 10, 14, 41, 45, 49):
        s.box(x, 3, 19, x + 2, 5, 20, (88, 92, 104))
    return s.box(22, 3, 18, 34, 6, 19, (84, 146, 170))


def dj_decks():
    def cloth(along):
        def fold(x, y, z):
            if z == 14:
                return 78, 68, 106
            return (36, 31, 52) if ((y if along else x) + 1) % (9 if along else 13) == 0 else (46, 40, 66)

        return fold

    s = Solid(62, 20, 27, 1, 12).box(1, 0, 0, 61, 1, 15, cloth(False)).box(1, 0, 0, 2, 17, 15, cloth(True)).box(60, 0, 0, 61, 17, 15, cloth(True))
    s.box(4, 16, 0, 6, 18, 15, STEEL).box(56, 16, 0, 58, 18, 15, STEEL).box(2, 1, 4, 60, 16, 6, (30, 30, 36))
    s.box(8, 4, 6, 20, 13, 13, (36, 36, 44)).box(40, 4, 6, 54, 13, 13, (36, 36, 44))
    s.box(0, 0, 15, 62, 19, 17, lambda x, y, z: (56, 56, 66) if z == 16 else (28, 28, 34))
    for x, label in ((3, (206, 84, 104)), (41, (84, 148, 196))):  # the players
        s.box(x, 2, 17, x + 18, 17, 20, CASE)
        s.drum(x + 7.5, 9.5, 6.5, 6.5, 20, 21, lambda a, b, z, out: label if out < 0.3 else (70, 70, 82) if out > 0.94 else (26, 26, 32))
        s.line((x + 16, 14, 21), (x + 12, 7, 21), (190, 194, 204)).set(x + 16, 3, 20, (112, 196, 120))

    def mixer(x, y, z):
        if z == 20 and x in (26, 29, 32, 35) and 4 < y < 10:
            return STEEL
        return (206, 172, 70) if z == 20 and 11 < y < 14 and x % 3 == 2 else (52, 52, 62)

    return s.box(23, 2, 17, 39, 17, 21, mixer)


def line_array():
    """Five slim speakers in a line, on two chains from the arm of a truss tower that stands on the floor behind them."""
    bright, dull, lace, chain = (92, 95, 107), (56, 58, 68), (72, 75, 87), (206, 210, 220)
    s = Solid(30, 38, 74, 1, -8)
    for x0, y0, x1, y1 in ((3, 20, 27, 22), (3, 34, 27, 36), (6, 12, 8, 38), (22, 12, 24, 38)):  # the legs it stands on
        s.box(x0, y0, 1, x1, y1, 3, dull)
    for x in (6, 22):
        for y in (12, 36):
            s.box(x - 1, y, 0, x + 3, y + 2, 2, INK)
    s.box(8, 24, 3, 22, 34, 8, lambda x, y, z: (74, 76, 88) if z == 7 else (54, 56, 66))  # weights
    for x in (8, 20):
        for y in (22, 32):
            s.box(x, y, 3, x + 2, y + 2, 74, lambda a, b, z: bright if a == x and b == y else dull)
    for z in range(9, 69, 12):
        for q in (22, 33):
            s.line((10, q, z), (19, q, z + 6), lace).line((19, q, z + 6), (10, q, z + 12), lace)
        for q in (8, 21):
            s.line((q, 24, z), (q, 31, z + 6), lace).line((q, 31, z + 6), (q, 24, z + 12), lace)
    for x in (8, 20):  # the arm
        s.box(x, 4, 72, x + 2, 34, 74, bright).box(x, 6, 68, x + 2, 22, 69, dull)
        for y in range(6, 22, 8):
            s.line((x, y, 69), (x, y + 4, 72), lace).line((x, y + 4, 72), (x, y + 8, 69), lace)
    for y in (4, 12, 20, 32):
        s.box(8, y, 72, 22, y + 2, 74, dull)
    for x in (8, 21):  # the chains, link by link
        for z in range(60, 72):
            s.set(x, 7, z, chain if z % 3 else (120, 124, 136))
    s.box(4, 5, 58, 26, 10, 60, (128, 132, 146)).box(7, 6, 60, 10, 9, 61, STEEL).box(20, 6, 60, 23, 9, 61, STEEL)
    for i, front in enumerate((4, 4, 3, 2, 0)):  # each lower one tips further towards the crowd
        low, top, back = 50 - 8 * i, 58 - 8 * i, front + 13 - i // 2

        def case(x, y, z):
            row = z - low
            if y == front:  # a cone at each side of a horn, on a pale front
                out = math.hypot(min(abs(x - 5.5), abs(x - 23.5)), row - 3.5)
                if row in (0, 7) or x in (0, 29):
                    return INK if row == 0 else (72, 75, 87)
                if out < 3.2:
                    return (172, 176, 188) if out < 1 else (24, 24, 30)
                return (60, 62, 73) if 11 < x < 18 and 1 < row < 6 else (124, 128, 142)
            if x in (0, 29):  # a handle, and the steel that joins it to the next one
                return STEEL if y in (front + 1, back - 2) else (128, 132, 146) if front + 4 < y < front + 9 and row == 4 else CASE if row else INK
            if y == back - 1:
                return (96, 170, 200) if x == 24 and row == 5 else (128, 132, 146) if 5 < x < 12 and row == 4 else CASE if row else INK
            if row == 7:
                return 50, 51, 61
            return CASE

        s.box(0, front, low, 30, back, top, case)
    s.line((15, 16, 20), (15, 16, 56), (32, 32, 40))  # the cable down their backs
    return s.line((15, 16, 20), (15, 23, 9), (32, 32, 40))


def mirror_ball():
    """On a chain from the end of an arm that is clamped to a truss, 38 behind the middle of its tile and 31 over its storey."""
    s = Solid(24, 51, 37, 4, 5, -2)
    for z in range(18):
        r = 11 * math.sqrt(max(0, 1 - ((z - 8.5) / 9) ** 2))  # seen from above, a ball as high as it is wide would look like an egg
        if r > 0.5:
            s.drum(12, 11, r, r, z, z + 1, lambda x, y, z, out: (240, 244, 250) if (x * 5 + y * 3 + z * 7) % 43 == 0 else mix((92, 102, 124), (198, 206, 222), z / 17))
    s.box(10, 9, 17, 14, 13, 19, STEEL)
    for z in range(19, 33):
        s.box(11, 10, z, 13, 12, z + 1, (196, 200, 210) if z % 4 else (120, 124, 136))
    s.box(10, 8, 33, 14, 51, 36, lambda x, y, z: (128, 132, 146) if z == 35 else (82, 85, 97))
    return s.box(7, 45, 28, 17, 51, 37, STEEL)


def truss_leg():
    bright, dull, lace = (84, 87, 98), (52, 54, 63), (66, 69, 80)
    s = Solid(23, 23, 57, 4, 4).box(0, 0, 0, 23, 23, 4, dull).box(0, 0, 3, 23, 23, 4, bright)
    for x in (4, 16):
        for y in (4, 16):
            s.box(x, y, 4, x + 3, y + 3, 57, lambda a, b, z: bright if a == x and b == y else dull)
    for z in range(4, 44, 13):
        for q in (5, 17):
            for a, b, low, top in ((6, 16, 0, 7), (16, 6, 7, 13)):
                s.line((a, q, z + low), (b, q, z + top), lace).line((q, a, z + low), (q, b, z + top), lace)
    return s


def cabinet(name, deep, sheet="icons/obj/concert_tall.dmi", feet=1, foot=0):
    """A case with its picture on the front, a plain back with a grille, and feet. foot: rows of the picture that are its shadow."""
    pic = Picture.of(sheet, name)
    high = pic.h - foot
    s = Solid(pic.w, deep, high, pic.x, 16 - deep // 2).slab(pic, 0, 0, deep, 0, (0, high))

    def shell(x, y, z):
        if not s.has(x, y, z):
            return None
        top = not s.has(x, y, z + 1)
        back = y == deep - 1 and 4 < x < pic.w - 5 and z % 3 == 1 and 5 < z < high - 5
        return (66, 67, 79) if top else (28, 28, 35) if back or z < feet else CASE

    return s.box(0, 1, 0, pic.w, deep, high, shell)


def speaker_tower():
    return cabinet("tower", 22, foot=1)


def amp_rack():
    return cabinet("amp_rack_on", 22, feet=2)


def subwoofer():
    return cabinet("sub", 22, "icons/obj/concert.dmi", foot=1)


def flight_case():
    s = cabinet("flight_case", 18, "icons/obj/concert.dmi", foot=1, feet=2)
    for z in range(2, s.h):
        for y in range(1, s.d):
            for x in range(s.w):
                if s.has(x, y, z):
                    edge = (x in (0, s.w - 1)) + (y == s.d - 1) + (z in (2, s.h - 1))
                    s.set(x, y, z, (206, 210, 218) if edge == 3 else (142, 146, 158) if edge == 2 else (58, 70, 96) if z == s.h - 1 else (48, 58, 80))
    return s


def open_case(gear):
    """The same case with its lid standing up behind, and what create_concert.py shows in its foam."""
    blue, side, steel, corner = (58, 70, 96), (48, 58, 80), (142, 146, 158), (206, 210, 218)
    foam, low = (74, 76, 90), (50, 52, 62)
    s = Solid(28, 22, 28, 2, 4)

    def shell(x, y, z, last, base, top):
        edge = (x in (0, 27)) + (y in (0, last)) + (z in (base, top - 1))
        return corner if edge == 3 else steel if edge == 2 else side

    s.box(0, 0, 2, 28, 18, 13, lambda x, y, z: shell(x, y, z, 17, 2, 13))
    for z in range(10, 13):
        for y in range(2, 16):
            for x in range(2, 26):
                s.set(x, y, z, None)
    s.box(2, 2, 9, 26, 16, 10, foam)
    s.box(0, 18, 12, 28, 22, 28, lambda x, y, z: corner if (x in (0, 27)) and z == 27 else steel if x in (0, 27) or z == 27 else side)
    s.box(2, 18, 14, 26, 19, 26, low)
    for x in (5, 19):
        s.box(x, 0, 6, x + 4, 1, 10, (150, 154, 164)).box(x + 1, 0, 7, x + 2, 1, 8, INK)
    for x in (3, 22):
        for y in (3, 13):
            s.box(x, y, 0, x + 3, y + 2, 2, INK)
    if gear == "cables":
        for x, tie in CABLES:
            s.drum(x - 0.5, 9, 3.8, 5.5, 10, 13, lambda a, b, z, out: None if out < 0.4 else (72, 74, 86) if z == 12 else (40, 41, 50))
            s.box(x - 1, 3, 10, x + 1, 7, 14, tie)
        for x in MICS:
            s.box(x - 2, 17, 16, x, 18, 21, (92, 95, 106)).box(x - 2, 17, 21, x, 18, 24, (214, 218, 226))
    else:
        for x, gel in GELS:
            s.box(x - 2, 17, 16, x + 4, 18, 24, INK).box(x - 1, 17, 17, x + 3, 18, 23, gel)
        for x in (5, 14, 23):
            s.drum(x, 9, 3.6, 5, 10, 13, lambda a, b, z, out: (150, 164, 190) if out < 0.6 else (110, 113, 126) if out < 0.85 else (30, 31, 38))
    return s


def desk(name):
    """A mixing desk: a sloping top with its controls on it, on two legs."""
    pic = Picture.of("icons/obj/concert_wide.dmi", name)
    low = pic.h - 6 - (13 if name.startswith("light") else 0)  # rows of the picture over its panel are screens
    s = Solid(62, 20, 36, pic.x, 6)
    for x in (4, 52):
        s.box(x, 3, 0, x + 4, 17, 7, INK)
    for y in range(20):
        s.box(0, y, 6, 62, y + 1, 10 + y // 4, (28, 28, 34))
        for x in range(62):
            row = pic.h - 7 - round(y * (low - 1) / 19)
            s.set(x, y, 9 + y // 4, pic.at(min(x, pic.w - 1), max(0, row)))
    if name.startswith("light"):
        for x0 in (3, 29):
            for z in range(14, 30):
                for x in range(x0, x0 + 24):
                    s.set(x, 18, z, pic.at(min(x, pic.w - 1), max(0, 29 - z)))
                    s.set(x, 19, z, CASE)
    return s


def monitor():
    """A wedge on the floor whose speakers tip up at whoever stands in front of it."""
    front = Picture.of("icons/obj/concert.dmi", "wedge")
    s = Solid(26, 16, 14, 3, 6)
    for z in range(14):
        s.box(0, z, z, 26, 16, z + 1, CASE)
        for x in range(26):
            s.set(x, z, z, front.at(x, min(front.h - 1, 13 - z)))
    return s.box(9, 15, 4, 17, 16, 9, (28, 28, 35))


def house_light():
    """A shade on its cord, over people's heads: a storey is 64 high."""
    shade = (112, 124, 104)
    s = Solid(18, 18, 63, 7, 7).box(8, 8, 50, 9, 9, 63, INK).drum(9, 9, 2, 2, 49, 51, STEEL)
    for i in range(6):
        s.drum(9, 9, 3 + i, 3 + i, 48 - i, 49 - i, shade)
    return s.drum(9, 9, 7, 7, 42, 43, (232, 236, 214)).drum(9, 9, 3, 3, 40, 43, (255, 240, 190))


THINGS = {
    "house_light": house_light,
    "drum_kit": drum_kit, "stage_keyboard": stage_keyboard, "dj_decks": dj_decks, "line_array": line_array, "mirror_ball": mirror_ball, "truss_leg": truss_leg,
    "tower": speaker_tower, "amp_rack": amp_rack, "sub": subwoofer, "flight_case": flight_case,
    "flight_case_cables": lambda: open_case("cables"), "flight_case_lamps": lambda: open_case("lamps"),
    "sound_desk": lambda: desk("sound_desk_on"), "light_desk": lambda: desk("light_desk_on"), "wedge": monitor,
}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="only compare with the sheets")
    args = parser.parse_args()
    left = dict(THINGS)
    for sheet, (size, foot, names) in SHEETS.items():
        drawn = dmi_bytes(size, {name: left.pop(name)().views(size, foot) for name in names or list(left)})
        if not args.check:
            sheet.write_bytes(drawn)
        elif not same_dmi(sheet, drawn):
            sys.exit(f"{sheet.name} is out of date: run tests/sprites/create_concert_solids.py")


if __name__ == "__main__":
    main()

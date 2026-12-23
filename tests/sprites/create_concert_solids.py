#!/usr/bin/env python3
"""Draw the big stage gear from every side for the 2.5D view: drum kit, keyboard, DJ decks, hanging speakers, truss tower.

The models are built and drawn as create_solid_models.py explains, in two sheets: concert_tilt.dmi, and for what
reaches farther than a tile concert_tilt_wide.dmi. Each stands where its flat picture does, pixel offset included.

  python3 tests/sprites/create_concert_solids.py            write both in icons/obj/
  python3 tests/sprites/create_concert_solids.py --check    compare with them
"""
import argparse
import sys

from create_concert import CABLES, GELS, MICS
from create_solid_models import CASE, DARK, INK, ROOT, STEEL, Picture, Solid, dmi_bytes

#: the size of a picture in each sheet, how far up it the middle of the tile's floor is, and what is in it (None: all the rest)
SHEETS = {
    ROOT / "icons/obj/concert_tilt_wide.dmi": ((104, 96), 32, ("drum_kit", "stage_keyboard", "dj_decks", "sound_desk", "light_desk")),
    ROOT / "icons/obj/concert_tilt.dmi": ((48, 112), 16, None),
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
    pic = Picture.of("icons/obj/concert_tall.dmi", "line_array")
    s = Solid(26, 24, 59, 3, 4, 16).box(4, 10, 53, 6, 12, 59, STEEL).box(19, 10, 53, 21, 12, 59, STEEL).box(2, 5, 50, 24, 17, 53, STEEL)
    boxes = ((4, 12, 6, 0), (12, 20, 6, 0), (20, 28, 5, 0), (28, 36, 4, 1), (36, 45, 2, 1), (45, 54, 0, 2))  # each lower box tips further out
    for i, (first, last, front, inset) in enumerate(boxes):
        top = 54 - first
        low = top - (last - first) + 1
        s.box(inset, front, low, 26 - inset, front + 15 - i, top, lambda x, y, z: (58, 58, 68) if z == top - 1 else CASE)
        for z in range(low, top):
            row = min(pic.h - 1, first + top - z)
            for x in range(26):
                if pic.solid(x, row) and s.has(x, front, z):
                    s.set(x, front, z, pic.at(x, row))
    return s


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
    "drum_kit": drum_kit, "stage_keyboard": stage_keyboard, "dj_decks": dj_decks, "line_array": line_array, "truss_leg": truss_leg,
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
        elif not sheet.is_file() or sheet.read_bytes() != drawn:
            sys.exit(f"{sheet.name} is out of date: run tests/sprites/create_concert_solids.py")


if __name__ == "__main__":
    main()

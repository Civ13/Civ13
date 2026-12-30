#!/usr/bin/env python3
"""Dresses the soldiers of the Frontier mode in the game's own clothes, dyed in the colours of their side, and builds its two droids.

The Frontier's troops wear charcoal under rust-red armour, with amber visors. The militia, who are friends, wear moss green
over sand under brimmed hats, and their droids have green lights. The raiders wear brown leather and gas masks, and their droids
are patched up in ochre. The player's squad wears slate blue with pale blue visors, and a band on each upper arm says what
each of them does. The droids are built from solids
(solid_figures.py) with their joints where a person's are. So the game moves all of them on the same limbs as people
(code/modules/1713/titanfall/frontier_looks.dm). States:

  <name>         all four ways, for a body that stands still
  <name>-body    the same without what is on the head
  <name>-head    only that, which goes with the head
  <name>-dead    lying on the ground

  python3 tests/sprites/create_frontier_soldiers.py            writes icons/mob/frontier/soldiers.dmi
  python3 tests/sprites/create_frontier_soldiers.py --check    compares it with what it draws
"""
from __future__ import annotations

import argparse
import functools
import sys

import numpy as np
from PIL import Image

from solid_figures import DIRS, FLOOR, Figure, Sheet, read_icon, write_or_check

ICONS = "icons/mob/"
FILE = "icons/mob/frontier/soldiers.dmi"
BODY = ("torso", "groin", "r_leg", "l_leg", "r_foot", "l_foot", "r_arm", "l_arm", "r_hand", "l_hand", "head")

# Four tones of one material, dark to light.
COAL = ((29, 31, 36), (42, 45, 52), (56, 60, 68), (72, 77, 86))
RUST = ((72, 36, 27), (106, 53, 38), (138, 72, 50), (166, 94, 66))
SLATE = ((38, 46, 58), (54, 66, 82), (73, 88, 106), (96, 113, 132))
STEEL = ((50, 58, 68), (76, 87, 99), (103, 116, 129), (134, 147, 159))
MOSS = ((42, 48, 42), (58, 67, 56), (78, 89, 72), (101, 113, 92))
ORANGE = ((128, 64, 24), (172, 90, 34), (208, 116, 46), (228, 146, 76))
PALE = ((120, 124, 128), (158, 162, 166), (194, 198, 200), (222, 225, 226))
BROWN = ((38, 27, 21), (56, 40, 30), (76, 56, 42), (96, 72, 54))
SAND = ((86, 76, 56), (114, 102, 76), (142, 128, 98), (168, 154, 122))
OCHRE = ((84, 60, 28), (116, 86, 40), (148, 112, 54), (176, 138, 74))
GREY = ((92, 92, 94), (122, 122, 124), (150, 150, 152), (176, 176, 178))
AMBER, CYAN = (255, 190, 92), (124, 222, 240)
BANDS = {"breacher": (222, 158, 58), "sniper": (120, 178, 96), "slicer": (98, 196, 218), "heavy": (196, 78, 66)}

BOOTS, GLOVES = ("feet", "swat", COAL), ("hands", "swat", COAL)

# name: (what is worn from the skin out, what is on the head, its visor's colour)
SOLDIERS = {
    "grunt": ((("uniform", "combat", COAL), BOOTS, GLOVES, ("suit", "kevlarvest", RUST), ("belt", "swatbelt", COAL)),
              (("mask", "balaclava", COAL), ("head", "ft1_helmet", COAL)), AMBER),
    "officer": ((("uniform", "swat_new", COAL), BOOTS, GLOVES, ("suit", "leathercoat_c", COAL), ("belt", "swatbelt", RUST)),
                (("human_face", "hair_c_s", BROWN), ("ears", "radio_headset", COAL), ("head", "beret_red", RUST)), None),
    "grunt-militia": ((("uniform", "swat_new", SAND), BOOTS, ("hands", "swat", BROWN), ("suit", "mediumvest", MOSS), ("belt", "swatbelt", BROWN)),
                      (("mask", "headscarfgrey", SAND), ("head", "og107_boonie", MOSS)), None),
    "officer-militia": ((("uniform", "swat_new", SAND), BOOTS, ("hands", "swat", BROWN), ("suit", "us_jacket", MOSS), ("belt", "swatbelt", BROWN)),
                        (("human_face", "hair_c_s", COAL), ("ears", "radio_headset", COAL), ("head", "fieldcap1", MOSS)), None),
    "grunt-raider": ((("uniform", "combat", GREY), ("feet", "workboots", BROWN), ("hands", "gray", BROWN), ("suit", "bomberjacket", BROWN), ("belt", "utility", OCHRE)),
                     (("mask", "military_gasmask", COAL), ("head", "leather_skullcap_helmet", OCHRE)), None),
    "engineer": ((("uniform", "combat", ORANGE), ("feet", "workboots", BROWN), ("hands", "gray", GREY), ("suit", "blackvest", PALE), ("belt", "utility", BROWN)),
                 (("human_face", "hair_c_s", GREY), ("head", "hardhat_white", PALE)), None),
    "breacher": ((("uniform", "swat_new", COAL), BOOTS, GLOVES, ("suit", "kevlarvest", SLATE), ("belt", "swatbelt", COAL)),
                 (("mask", "balaclava", COAL), ("head", "ft1_helmet", STEEL)), CYAN),
    "sniper": ((("uniform", "swat_new", MOSS), BOOTS, GLOVES, ("suit", "pcarrier_black", SLATE), ("belt", "swatbelt", COAL)),
               (("mask", "balaclava", COAL), ("eyes", "univisor_c", None), ("mask", "headscarfgrey", MOSS)), CYAN),
    "slicer": ((("uniform", "swat_new", COAL), BOOTS, GLOVES, ("suit", "mediumvest", SLATE), ("belt", "utility", COAL), ("back", "portable_radio", STEEL)),
               (("mask", "balaclava", COAL), ("eyes", "univisor_c", None), ("head", "cvc_helmet", SLATE)), CYAN),
    "heavy": ((("uniform", "swat_new", COAL), BOOTS, GLOVES, ("suit", "a6b45", SLATE), ("belt", "swatbelt", COAL)),
              (("mask", "balaclava", COAL), ("eyes", "univisor_c", None), ("head", "swat_new", STEEL)), CYAN),
}


@functools.lru_cache(None)
def sheet(name):
    return read_icon(f"{ICONS}{name}.dmi")


def cell(name, state, way):
    cells = sheet(name)[state]
    return cells[way if len(cells) >= 4 else 0]


def dyed(picture, tones, visor):
    """The picture in four tones of one colour, by how bright each pixel was. Bright glass becomes the visor's colour."""
    a = np.asarray(picture).astype(float)
    on = a[..., 3] > 0
    if not on.any():
        return picture
    glass = on & (a[..., 1] > 170) & (a[..., 2] > 130) & (a[..., 0] < 130)
    out = a.copy()
    if tones:
        bright = a[..., :3] @ (0.30, 0.59, 0.11)
        cloth = on & ~glass
        low, high = np.percentile(bright[cloth], (4, 97))
        which = np.clip(np.round((bright - low) / max(1, high - low) * 3), 0, 3).astype(int)
        out[..., :3] = np.array(tones, float)[which]
    if visor:
        shade = np.clip(a[..., 1:3].max(-1) / 255, 0.7, 1)[..., None]
        out[..., :3] = np.where(glass[..., None], np.array(visor) * shade, out[..., :3])
    out[..., 3] = np.where(on, 255, 0)
    out[~on] = 0
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def naked(way):
    out = Image.new("RGBA", (32, 32))
    for part in BODY:
        out.alpha_composite(cell("human_races/r_human", part + "_m", way))
    a = np.array(out)
    eyes = (a[..., 1].astype(int) > a[..., 0].astype(int) + 40) & (a[..., 3] > 0)
    a[eyes, :3] = BROWN[1]
    return Image.fromarray(a, "RGBA")


def band(picture, colour, way):
    """A band of the squad's colour round each upper arm."""
    masks = read_icon("icons/effects/dance_masks.dmi")
    a = np.array(picture)
    for side in "rl":
        arm = np.asarray(masks[side + "_upper"][way])[..., 3] > 0
        rows = np.flatnonzero(arm.any(1))
        for row, tone in ((rows[0] + 3, 1.0), (rows[0] + 4, 0.78)):
            cols = np.flatnonzero(arm[row] & (a[row, :, 3] > 0))
            for col in cols:
                a[row, col, :3] = [int(v * tone * (0.72 if col in (cols[0], cols[-1]) else 1)) for v in colour]
    return Image.fromarray(a, "RGBA")


def pictures(name):
    """-> {what is added to the name: its pictures}"""
    worn, topped, visor = SOLDIERS[name]
    bodies, heads, whole = [], [], []
    for way in range(4):
        body = naked(way)
        for file, state, tones in worn:
            body.alpha_composite(dyed(cell(file, state, way), tones, None))
            if file == "suit" and name in BANDS:
                body = band(body, BANDS[name], way)
        head = Image.new("RGBA", (32, 32))
        for file, state, tones in topped:
            head.alpha_composite(dyed(cell(file, state, way), tones, visor))
        both = body.copy()
        both.alpha_composite(head)
        bodies.append(body), heads.append(head), whole.append(both)
    fallen = Image.new("RGBA", (32, 32))
    fallen.alpha_composite(whole[0].rotate(-90), (0, 6))
    return {"": whole, "-body": bodies, "-head": heads, "-dead": [fallen]}


# ---------------------------------------------------------------- droids
IRON, DARK, SHELL = (84, 90, 98), (44, 47, 54), (186, 190, 192)
RUSTY, RED, GREEN = (150, 78, 54), (255, 120, 84), (136, 232, 132)


def limbs(f, thick, joint, thigh, shin, arm, wide, bulk=0.0):
    """Legs and arms with their joints at a person's: hips 11 up, knees 6, shoulders 19.5, elbows 15.5, fists 12. bulk is how much thicker its plates are."""
    for side in (-1, 1):
        r = side * (2.9 + bulk * 0.3)
        f.block(FLOOR, (-2.2 - bulk, r - 1.9 - bulk / 2, 0), (3.2 + bulk, r + 1.9 + bulk / 2, 2), DARK, top=(0.7, 0.9), shift=(-0.6, 0))
        f.rod((0, r, 1), (0, r, 6), thick, joint)
        f.block(FLOOR, (-1.7 - bulk, r - 1.7 - bulk / 2, 2), (2.0 + bulk, r + 1.7 + bulk / 2, 5.6), shin, top=(1, 1))
        f.ball((0.4, r, 6.2), 1.6 + bulk / 2, joint, rings=3, sides=8)
        f.rod((0, r, 6), (0, r, 11), thick, joint)
        f.block(FLOOR, (-1.6 - bulk, r - 1.7 - bulk / 2, 7), (1.9 + bulk, r + 1.7 + bulk / 2, 11), thigh, top=(1, 0.9))
        r = side * wide
        f.rod((0, r, 19), (0, r, 12), thick, joint)
        f.block(FLOOR, (-1.5 - bulk, r - 1.4 - bulk / 2, 12.4), (1.6 + bulk, r + 1.4 + bulk / 2, 15.4), arm, top=(1, 1))
        f.block(FLOOR, (-1.3 - bulk / 2, r - 1.3 - bulk / 2, 10.4), (1.4 + bulk / 2, r + 1.3 + bulk / 2, 12.4), DARK)


def spectre(eye, shell, shoulder):
    """Lean, with a round lamp for a face between two cheek plates, a wasp waist and an aerial."""
    f = Figure()
    limbs(f, 1.2, DARK, shell, shell, shell, 6.6)
    f.block(FLOOR, (-2.2, -3.6, 10), (2.2, 3.6, 12.4), DARK)
    f.rod((0, 0, 12), (0, 0, 15), 1.9, IRON)
    f.block(FLOOR, (-2.6, -3.2, 14.6), (2.8, 3.2, 20.6), shell, top=(1.15, 1.55))
    f.block(FLOOR, (2.6, -1.4, 15.4), (3.6, 1.4, 19), DARK)
    f.block(FLOOR, (-4.4, -2.4, 15.4), (-2.4, 2.4, 20), DARK)
    for side in (-1, 1):
        f.block(FLOOR, (-2.2, side * 6.5 - 1.8, 17), (2.2, side * 6.5 + 1.8, 20.6), shoulder, top=(0.8, 0.8))
    f.rod((0, 0, 20), (0, 0, 22.4), 1.4, IRON)
    f.cylinder(FLOOR.move(-0.4, 0, 25.6), 3.7, -2.6, 2.4, DARK, way="a", sides=10)
    f.block(FLOOR, (1, -2, 24), (3.2, 2, 27), eye, glow=True)
    for side in (-1, 1):
        f.block(FLOOR, (-2.4, side * 3.6 - 0.9, 23.2), (2.4, side * 3.6 + 0.9, 28.6), shell, top=(0.8, 1))
    f.block(FLOOR, (-2.4, -2.6, 28.4), (2, 2.6, 29.6), shell)
    f.rod((-1.8, 3.4, 28), (-1.8, 3.4, 31.4), 0.5, DARK, sides=6)
    return f


def stalker(plate, frame, cell, eyes):
    """Broad and stooped, its head sunk between two round shoulders, with a glowing cell on its back."""
    f = Figure()
    limbs(f, 1.7, DARK, frame, plate, frame, 7.2, 0.9)
    f.block(FLOOR, (-2.8, -4.4, 9.6), (2.8, 4.4, 12.4), DARK)
    f.block(FLOOR, (-3.4, -4.6, 12), (3.4, 4.6, 21.4), frame, top=(1.1, 1.25), shift=(0.6, 0))
    f.block(FLOOR, (3.2, -2.8, 13.6), (4.8, 2.8, 19), plate, top=(0.8, 0.9))
    for side in (-1, 1):
        f.ball((0, side * 7, 18.8), (2.9, 2.5, 3), plate, rings=4, sides=8)
    f.block(FLOOR, (-6.6, -3.4, 13), (-3.2, 3.4, 21.6), DARK)
    f.cylinder(FLOOR.move(-5.6, 0, 0), 2.1, 14.2, 20.4, cell, glow=True, sides=8)
    f.block(FLOOR, (-1.4, -3.2, 21), (4.2, 3.2, 26.4), DARK, top=(0.8, 0.8), shift=(-0.4, 0))
    f.block(FLOOR, (-1.8, -3.5, 25.6), (4.4, 3.5, 27.4), plate, top=(0.7, 0.75), shift=(-0.6, 0))
    for r in (-1.7, 1.7):
        f.block(FLOOR, (3.4, r - 0.8, 23), (4.7, r + 0.8, 24.6), eyes, glow=True)
    return f


MOSSY, LEAF, TAN, CLAY = (92, 108, 78), (120, 136, 100), (150, 114, 58), (96, 74, 56)
DROIDS = {
    "spectre": lambda: spectre(AMBER, SHELL, RUSTY), "spectre-militia": lambda: spectre(GREEN, LEAF, SHELL), "spectre-hacked": lambda: spectre(GREEN, SHELL, RUSTY),
    "stalker": lambda: stalker(RUSTY, IRON, AMBER, RED), "stalker-militia": lambda: stalker(MOSSY, IRON, GREEN, GREEN), "stalker-raider": lambda: stalker(TAN, CLAY, AMBER, RED),
}


def droid_pictures(name):
    """-> the same as pictures(). Nothing of a droid sticks out over its head, so it goes without -head."""
    whole = []
    for turned in DIRS[4]:
        cell = Image.new("RGBA", (32, 32))
        cell.paste(DROIDS[name]().view(turned, (31, 32), 1, 0.04), (0, 0))  # a person's middle is half a pixel left of the tile's
        whole.append(cell)
    fallen = Image.new("RGBA", (32, 32))
    fallen.alpha_composite(whole[0].rotate(-90), (0, 6))
    return {"": whole, "-dead": [fallen]}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="only compare the icon with what this draws")
    args = parser.parse_args()
    icon = Sheet(32, 32)
    for name in SOLDIERS:
        for more, cells in pictures(name).items():
            icon.add(name + more, cells, len(cells))
    for name in DROIDS:
        for more, cells in droid_pictures(name).items():
            icon.add(name + more, cells, len(cells))
    return write_or_check({FILE: icon.bytes()}, args.check)


if __name__ == "__main__":
    sys.exit(1 if main() else 0)

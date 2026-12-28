"""Build icons/effects/dance_masks.dmi: which pixels of a standing person belong to which moving part.

The limb rig (core/core/modules/limbs/limb_rig.dm) draws a whole dressed
person once, then shows it through these masks, one piece per part. The masks come
from the limbs in icons/mob/human_races/r_human.dmi, grown outwards a few pixels so
loose sleeves, boots and trousers go with the limb they cover.

    python3 tests/sprites/create_dance_masks.py
"""
from pathlib import Path
import re

from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'icons/mob/human_races/r_human.dmi'
OUT = ROOT / 'icons/effects/dance_masks.dmi'
LIMBS = ('head', 'torso', 'groin', 'r_arm', 'l_arm', 'r_hand', 'l_hand', 'r_leg', 'l_leg', 'r_foot', 'l_foot')
PARTS = ('torso', 'lower', 'lower_wide', 'head', 'r_upper', 'r_fore', 'l_upper', 'l_fore', 'r_thigh', 'r_shin', 'l_thigh', 'l_shin', 'fill', 'solid', 'shadow')
GROW = 3          # how far a limb reaches past its skin
SHOULDER = 13     # arm rows down to here also stay on the torso, so a raised arm leaves no notch
ELBOW = 16
WAIST = 20
WIDE = 18         # a crinoline covers the hands from this row down
HANDS_END = 21    # sleeves and gloves stop here; what hangs lower beside a hand is skirt
KNEE = 26
CAP = 2           # rows a forearm and a shin reach past their joint, rounded off, so a bent limb stays whole
NECK = 2          # rows of collar that go with the head, so a lifted chin shows no gap
HIP_TOP = 19      # a thigh starts this high under the trunk, so a raised leg stays joined to it
SEAT = 1          # side on, how far the thigh and the arm reach past their skin at the back
FILL_SHIFT = 4    # limb_rig.dm draws the trunk behind the near arm from this many pixels ahead


def limb_pixels():
    sheet = Image.open(SOURCE)
    text = sheet.info['Description']
    sheet = sheet.convert('RGBA')
    cols = sheet.width // 32
    found, index = {}, 0
    for name, dirs, frames in re.findall(r'state = "([^"]*)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        for limb in LIMBS:
            if name == limb + '_m':
                for d in range(4):
                    k = index + d
                    tile = sheet.crop(((k % cols) * 32, (k // cols) * 32, (k % cols) * 32 + 32, (k // cols) * 32 + 32))
                    found[limb, d] = {(x, y) for y in range(32) for x in range(32) if tile.getpixel((x, y))[3]}
        index += int(dirs) * int(frames)
    return found


def owners(limbs, d):
    """Every pixel's limb: its own skin's, else the nearest arm or leg within GROW, else the trunk."""
    owner = {}
    order = LIMBS if d < 2 else ('head', 'torso', 'groin', 'l_leg', 'r_leg', 'l_foot', 'r_foot', 'l_arm', 'r_arm', 'l_hand', 'r_hand')
    for limb in order:
        for p in limbs[limb, d]:
            owner[p] = limb
    if d >= 2:
        # Side on, the near arm lies over the trunk: east shows the right arm, west the left.
        near = 'r' if d == 2 else 'l'
        for limb in (near + '_arm', near + '_hand'):
            for p in limbs[limb, d]:
                owner[p] = limb
    full = {}
    for y in range(32):
        for x in range(32):
            if (x, y) in owner:
                full[x, y] = owner[x, y]
                continue
            best = min(owner, key=lambda p: (p[0] - x) ** 2 + (p[1] - y) ** 2)
            far = (best[0] - x) ** 2 + (best[1] - y) ** 2 > GROW ** 2
            limb = owner[best]
            if limb.endswith(('_arm', '_hand')) and y >= WIDE and (abs(best[0] - 15) >= abs(x - 15) or best[1] < y):
                limb = 'torso'  # between the hand and the body, or under the hand: coat or skirt, not sleeve
            if d >= 2 and limb.endswith(('_leg', '_arm', '_hand')) and y < KNEE and (best[0] - x) * (1 if d == 2 else -1) > SEAT:
                limb = 'torso'  # a pack, behind the thigh or the hand: it leans with the back
            full[x, y] = 'torso' if far and limb != 'head' else limb
    return full


def capped(limbs, limb, d, x, rows):
    """Whether column x is in the rounded end of a limb, this many rows past its joint."""
    if not 1 <= rows <= CAP:
        return False
    columns = [px for px, _ in limbs[limb, d]]
    return bool(columns) and min(columns) + rows - 1 <= x <= max(columns) - rows + 1


def part_masks(full, limbs, d):
    masks = {part: set() for part in PARTS}
    for (x, y), limb in full.items():
        p = (x, y)
        masks['solid'].add(p)
        if ((x - 15.5) / 8) ** 2 + ((y - 29.5) / 2.2) ** 2 <= 1:
            masks['shadow'].add(p)
        side = limb[0]
        if y >= WIDE:
            masks['lower_wide'].add(p)
        if limb == 'head':
            masks['head'].add(p)
        elif limb.endswith(('_arm', '_hand')):
            # The upper arm's end is sleeve only: a scrap of the hand on it looks like a second hand at the elbow.
            if y <= ELBOW or limb.endswith('_arm') and capped(limbs, side + '_arm', d, x, y - ELBOW):
                masks[side + '_upper'].add(p)
            if ELBOW - 1 <= y <= HANDS_END or capped(limbs, side + '_arm', d, x, ELBOW - 1 - y):
                masks[side + '_fore'].add(p)
            if y <= SHOULDER or y > HANDS_END:
                masks['torso'].add(p)
        elif limb.endswith(('_leg', '_foot')):
            if y <= KNEE:
                masks[side + '_thigh'].add(p)
            if y >= KNEE - 1 or capped(limbs, side + '_leg', d, x, KNEE - 1 - y):
                masks[side + '_shin'].add(p)
            masks['lower'].add(p)
        else:
            masks['torso'].add(p)
            if y >= WAIST:
                masks['lower'].add(p)
        if limb == 'torso' and abs(x - 15) <= 2 and any((x, y - up) in limbs['head', d] for up in range(1, NECK + 1)):
            masks['head'].add(p)
        if limb in ('torso', 'groin') and HIP_TOP <= y < KNEE:
            for leg in ('r', 'l'):
                if capped(limbs, leg + '_leg', d, x, 1):
                    masks[leg + '_thigh'].add(p)
    return masks


def side_view(masks, d, limbs):
    """Side on, one arm and one leg are drawn for both: the far ones are copies of the near ones.
    'fill' is the trunk the near arm covers, drawn from the pixels in front of it."""
    if d < 2:
        return masks
    near = 'r' if d == 2 else 'l'
    far = 'l' if near == 'r' else 'r'
    for joint in ('_upper', '_fore'):
        masks['fill'] |= masks[near + joint]
        masks[far + joint] = set(masks[near + joint])
    for joint in ('_thigh', '_shin'):
        both = masks['r' + joint] | masks['l' + joint]
        masks['r' + joint], masks['l' + joint] = both, set(both)
    masks['torso'] -= masks['fill']
    # Only the trunk behind the arm, and a pixel of cloth at its back, and never from the arm itself.
    ahead = FILL_SHIFT if d == 2 else -FILL_SHIFT
    trunk = limbs['torso', d] | limbs['groin', d]
    arm = limbs[near + '_arm', d] | limbs[near + '_hand', d]
    step = 1 if d == 2 else -1
    masks['fill'] = {(x, y) for x, y in masks['fill']
                     if ((x, y) in trunk or (x + step, y) in trunk) and (x + ahead, y) in trunk and (x + ahead, y) not in arm}
    return masks


def main():
    limbs = limb_pixels()
    sheet = Image.new('RGBA', (32 * 8, 32 * 8))
    lines = ['# BEGIN DMI', 'version = 4.0', '\twidth = 32', '\theight = 32']
    by_dir = [side_view(part_masks(owners(limbs, d), limbs, d), d, limbs) for d in range(4)]
    index = 0
    for part in PARTS:
        lines += [f'state = "{part}"', '\tdirs = 4', '\tframes = 1']
        for d in range(4):
            tile = Image.new('RGBA', (32, 32))
            for p in by_dir[d][part]:
                tile.putpixel(p, (255, 255, 255, 255))
            sheet.paste(tile, ((index % 8) * 32, (index // 8) * 32))
            index += 1
    lines += ['# END DMI', '']
    info = PngImagePlugin.PngInfo()
    info.add_text('Description', '\n'.join(lines), zip=True)
    sheet.save(OUT, format='PNG', pnginfo=info)


if __name__ == '__main__':
    main()

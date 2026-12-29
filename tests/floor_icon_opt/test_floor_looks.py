"""Floors that share a look key must be drawn alike.

refresh_deferred_floor_icons() draws a floor once per key and copies the overlays
to every other floor with that key. This models the edge rules of
/turf/floor/update_icon() beside the key's rules (look_meeting()) and compares
them over every kind of neighbourhood; the source checks keep the model honest.
"""
import random
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
NONE, GROUND, WATER, NAMED = 1, 2, 3, 4
SIDES = {'n': 's', 's': 'n', 'e': 'w', 'w': 'e'}
CORNERS = ('ne', 'nw', 'se', 'sw')


class Flooring:
    count = 0

    def __init__(self, name, tier, liquid=False, smooth=False):
        Flooring.count += 1
        self.number, self.name, self.tier, self.liquid, self.smooth = Flooring.count, name, tier, liquid, smooth


def drawn(own, near):
    """What update_icon() lays on a floor: (what, which flooring, where)."""
    out = []
    if own.smooth:
        border = {d for d in SIDES if not near[d] or near[d].name != own.name}
        out += [('edge', d) for d in border]
        out += [('corner', c) for c in CORNERS
                if not border & set(c) and (not near[c] or near[c].name != own.name)]
        return sorted(out)
    over = {}
    for d in SIDES:
        other = near[d]
        if not other or other.tier == 0 or (own.tier == 2 and other.tier == 3):
            over[d] = own
        elif (own.tier == 3 and other.tier == 2) or other.tier > own.tier:
            over[d] = other
    for flooring in set(over.values()):
        border = {d for d in over if over[d] is flooring}
        out += [('edge', flooring.number, d) for d in border]
        for c in CORNERS:
            if set(c) <= border:
                out.append(('outer', flooring.number, c))
            other = near[c]
            inner = (not other or other.tier == 0) if flooring is own else (other and other.name == flooring.name)
            if not border & set(c) and inner:
                out.append(('corner', flooring.number, c))
    return sorted(out, key=str)


def joins(own, near):
    """TRUE where water meets across a corner: those floors are never copied."""
    def bank(f, water):
        return f and not f.liquid and not f.smooth and not (water.tier == 2 and f.tier == 3) and f.tier > water.tier
    if own.smooth:
        return False
    for c in CORNERS:
        v, h, diagonal = near[c[0]], near[c[1]], near[c]
        if own.liquid:
            if diagonal and diagonal.liquid and bank(v, own) and bank(h, own):
                return True
        elif v and h and v.liquid and h.liquid and not (diagonal and diagonal.liquid) and bank(own, v) and bank(own, h):
            return True
    return False


def meeting(own, other):
    if own.smooth:
        return GROUND if other.name == own.name else NONE
    if not other.tier and not other.liquid:
        return NONE
    if own.tier == 2 and other.tier == 3 and not other.liquid:
        return NAMED
    if other.tier > own.tier or (own.tier == 3 and other.tier == 2) or (other.liquid and (not own.liquid or not other.tier)):
        return NAMED + other.number
    return WATER if other.liquid else GROUND


def key(own, near):
    code = {d: meeting(own, near[d]) if near[d] else NONE for d in near}
    parts = [own.number] + [code[d] for d in SIDES]
    for c in CORNERS:
        value = code[c]
        if near[c]:
            if value >= NAMED and near[c].tier:
                value = WATER if near[c].liquid else GROUND
            if any(code[d] > NAMED and near[d].name == near[c].name for d in SIDES):
                value = (near[c].name, value)
        parts.append(value)
    return tuple(parts)


class FloorLookTests(unittest.TestCase):
    def test_one_key_is_one_drawing(self):
        kinds = [None, Flooring('cave', 0), Flooring('rock', 0), Flooring('pool', 0, liquid=True),
                 Flooring('deep', 1, liquid=True), Flooring('shallow', 2, liquid=True), Flooring('ice', 2),
                 Flooring('sand', 3), Flooring('sand', 3), Flooring('sand', 4), Flooring('dirt', 4),
                 Flooring('grass', 5), Flooring('grass', 6), Flooring('rug', 0, smooth=True),
                 Flooring('rug', 0, smooth=True), Flooring('mat', 0, smooth=True)]
        rng = random.Random(13)
        looks, joined, shared = {}, {}, 0
        for _ in range(150000):
            some = rng.sample(kinds, 3)
            own = rng.choice([k for k in some if k] or [kinds[1]])
            near = {d: rng.choice(some) for d in (*SIDES, *CORNERS)}
            k = key(own, near)
            pinch = joins(own, near)
            self.assertEqual(joined.setdefault(k, pinch), pinch, (own.name, near))
            if pinch:
                continue
            look = drawn(own, near)
            if k in looks:
                shared += 1
            self.assertEqual(looks.setdefault(k, look), look, (own.name, {d: f and f.name for d, f in near.items()}))
        self.assertGreater(shared, 10000)

    def test_source_follows_the_model(self):
        flooring = (ROOT / 'code/game/turfs/flooring/flooring.dm').read_text(encoding='utf-8')
        for line in ('. = N.name == name ? FLOOR_LOOK_GROUND : FLOOR_LOOK_NONE',
                     'else if (!N.tier && !N.liquid)',
                     'else if (tier == 2 && N.tier == 3 && !N.liquid)',
                     'else if (N.tier > tier || (tier == 3 && N.tier == 2) || (N.liquid && (!liquid || !N.tier)))'):
            self.assertIn(line, flooring)
        floor = (ROOT / 'code/game/turfs/floor.dm').read_text(encoding='utf-8')
        for c in CORNERS:
            self.assertIn(f'if ({c} >= FLOOR_LOOK_NAMED && k_{c}.tier)', floor)
            for d in SIDES:
                self.assertIn(f'({d} > FLOOR_LOOK_NAMED && k_{d}.name == k_{c}.name)', floor)
        self.assertIn('if (look_key && water_joins_drawn == joins_before)', floor)


if __name__ == '__main__':
    unittest.main()

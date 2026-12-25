"""Ploughed fields keep their furrowed sprite through floor icon updates and
world loads. Projects the production turf/flooring definitions and the floor
icon_state selection order; stdlib only, no BYOND runtime."""
import re
import struct
import unittest
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FLOORING = ROOT / 'code/game/turfs/flooring'
FLOOR_ICON = (ROOT / 'code/game/turfs/floor_icon.dm').read_text(encoding='utf-8')
PREMADE = (FLOORING / 'flooring_premade.dm').read_text(encoding='utf-8')
PLOUGHED = {
    '/turf/floor/dirt/ploughed': 'dirt_ploughed',
    '/turf/floor/dirt/ploughed/fertile': 'dirt_ploughed',
    '/turf/floor/dirt/ploughed/medium_fertile': 'dirt_ploughed',
    '/turf/floor/dirt/ploughed/infertile': 'dirt_ploughed',
    '/turf/floor/dirt/ploughed/flooded': 'flood_dirt_ploughed',
}


def type_vars(paths):
    """Type path -> {var: raw value} for top-level type blocks."""
    types = {}
    for path in paths:
        current = None
        for line in path.read_text(encoding='utf-8').splitlines():
            match = re.match(r'^(/[\w/]+)\s*$', line)
            if match:
                current = types.setdefault(match.group(1), {})
                continue
            if line and not line[0].isspace():
                current = None
                continue
            match = current is not None and re.match(r'^\t(\w+)\s*=\s*(.+?)\s*(//.*)?$', line)
            if match:
                current.setdefault(match.group(1), match.group(2).strip('"'))
    return types


TYPES = type_vars(sorted(FLOORING.glob('*.dm')) + [ROOT / 'code/game/turfs/floor.dm'])


def inherited(path, name):
    while path:
        if name in TYPES.get(path, {}):
            value = TYPES[path][name]
            return None if value == 'null' else value
        path = path.rsplit('/', 1)[0]
    return None


def selected_icon_state(path):
    """The icon_state /turf/floor/update_icon() picks for a fresh turf (no
    set_update_icon, no flooring_override yet)."""
    if inherited(path, 'set_update_icon'):
        return inherited(path, 'set_update_icon')
    override = inherited(path, 'overrided_icon_state')
    if override:
        return override
    flooring = inherited(path, 'initial_flooring')
    if not flooring:
        return inherited(path, 'icon_state')
    base = inherited(flooring, 'icon_base')
    return base + '0' if inherited(flooring, 'has_base_range') not in (None, '0') else base


def dmi_states(path):
    data = path.read_bytes()
    offset = 8
    while offset < len(data):
        length, kind = struct.unpack('>I4s', data[offset:offset + 8])
        chunk = data[offset + 8:offset + 8 + length]
        if kind == b'zTXt' and chunk.startswith(b'Description\0'):
            text = zlib.decompress(chunk[len(b'Description\0') + 1:]).decode('utf-8')
            return set(re.findall(r'^state = "([^"]*)"', text, re.M))
        offset += 12 + length
    return set()


class PloughedFieldIcon(unittest.TestCase):
    def test_floor_icon_prefers_type_override_over_shared_flooring_base(self):
        for proc in ('/turf/floor/New()', '/turf/floor/update_icon(var/update_neighbors)'):
            text = FLOOR_ICON.split(proc, 1)[1]
            order = [text.index(token) for token in (
                'set_update_icon', 'flooring_override', 'overrided_icon_state', 'flooring.icon_base')]
            self.assertEqual(order, sorted(order), proc)

    def test_every_ploughed_turf_resolves_to_its_furrowed_sprite(self):
        states = dmi_states(ROOT / 'icons/turf/floors.dmi')
        for path, expected in PLOUGHED.items():
            with self.subTest(path=path):
                self.assertEqual(inherited(path, 'icon_state'), expected)
                self.assertEqual(selected_icon_state(path), expected)
                self.assertIn(expected, states)

    def test_shared_dirt_flooring_base_would_hide_the_furrows(self):
        # Negative control: the decl's base state is plain dirt, so the type
        # override is what keeps the sprite.
        flooring = inherited('/turf/floor/dirt/ploughed', 'initial_flooring')
        self.assertEqual(inherited(flooring, 'icon_base'), 'dirt')

    def test_load_restores_furrows_over_a_saved_plain_dirt_state(self):
        hook = PREMADE.split('/turf/floor/dirt/ploughed/after_load()', 1)[1]
        hook = hook.split('\n/', 1)[0]
        self.assertIn('..()', hook)
        self.assertRegex(hook, r'icon_state = overrided_icon_state')


SOURCE = Path(__file__).resolve().parents[2] / 'code/game/turfs/floor_icon.dm'
EXPECTED_FLIP = {
    'NORTH': 'SOUTH', 'SOUTH': 'NORTH', 'EAST': 'EAST', 'WEST': 'WEST',
    'NORTHEAST': 'SOUTHEAST', 'SOUTHEAST': 'NORTHEAST',
    'NORTHWEST': 'SOUTHWEST', 'SOUTHWEST': 'NORTHWEST',
}
EXPECTED_REVERSE = {
    'NORTH': 'SOUTH', 'SOUTH': 'NORTH', 'EAST': 'WEST', 'WEST': 'EAST',
    'NORTHEAST': 'SOUTHWEST', 'SOUTHEAST': 'NORTHWEST',
    'NORTHWEST': 'SOUTHEAST', 'SOUTHWEST': 'NORTHEAST',
}
EXPECTED_SITES = [
    'NORTH', 'SOUTH', 'EAST', 'WEST',
    'NORTHEAST', 'NORTHWEST', 'SOUTHEAST', 'SOUTHWEST',
    'NORTHEAST', 'NORTHWEST', 'SOUTHEAST', 'SOUTHWEST',
]


def project_direction_selection(source):
    """Extract every natural-edge render_dir selection and verify both modes."""
    if 'ns_flip' in source or 'cardinal_TFs' in source:
        raise ValueError('legacy string-keyed direction map returned')
    natural = source.split('if (unique_TFs)', 1)[1].split('else // Non-SMOOTH_ONLY', 1)[0]
    pattern = re.compile(
        r'^\t+var/render_dir = (?:use_reverse \? ([A-Z]+) : ([A-Z]+)|([A-Z]+))$',
        re.M,
    )
    matches = list(pattern.finditer(natural))
    if len(matches) != len(EXPECTED_SITES):
        raise ValueError(f'expected {len(EXPECTED_SITES)} direction sites, found {len(matches)}')
    resolved = []
    for direction, match in zip(EXPECTED_SITES, matches):
        rev, flip, same = match.groups()
        if same is not None:
            rev = flip = same
        if rev != EXPECTED_REVERSE[direction] or flip != EXPECTED_FLIP[direction]:
            raise ValueError(f'direction selection changed for {direction}: {(rev, flip)}')
        resolved.append((direction, rev, flip))
    return resolved


class FloorEdgeDirectionSelection(unittest.TestCase):
    def test_inlined_directions_preserve_both_reverse_and_flip_contracts(self):
        current = SOURCE.read_text(encoding='utf-8')
        resolved = project_direction_selection(current)
        self.assertEqual(len(resolved), 12)
        for direction, rev, flip in resolved:
            self.assertEqual(rev, EXPECTED_REVERSE[direction])
            self.assertEqual(flip, EXPECTED_FLIP[direction])

    def test_negative_controls_reject_wrong_dir_missing_site_and_legacy_map(self):
        source = SOURCE.read_text(encoding='utf-8')
        variants = (
            source.replace('use_reverse ? SOUTHWEST : SOUTHEAST', 'use_reverse ? NORTHWEST : SOUTHEAST', 1),
            source.replace('use_reverse ? WEST : EAST', 'use_reverse ? EAST : WEST', 1),
            source.replace('var/render_dir = SOUTH', 'var/render_dir = NORTH', 1),
            source.replace('var/render_dir = SOUTH\n', '', 1),
            source + '\n// ns_flip\n',
        )
        for variant in variants:
            with self.subTest(variant=variants.index(variant)), self.assertRaises(ValueError):
                project_direction_selection(variant)


if __name__ == '__main__':
    unittest.main()

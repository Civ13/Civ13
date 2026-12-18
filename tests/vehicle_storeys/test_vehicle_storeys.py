"""Vehicles and hulls are stopped only by what stands on their own storey.

A storey is not a z-level: two storeys of one tile are two tiles in z-level
terms, and the rock of a dug-out working below the sea is filed on the same
turf as the water above it (storey_world_queries.dm). Every "is something in
the way" loop over a turf therefore read the cellars' contents as obstacles.

Reported: a ship was told "limestone ... in the way" over water whose workings
underneath had been dug out, and a mooring post at the far side of a lane
stopped her. Both are the same fault, so each obstacle loop that a vehicle or
hull steps by is checked here for the storey filter.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def source(relative):
    return (ROOT / relative).read_text(encoding='utf-8', errors='replace')


def body_of(text, header):
    """The proc body that starts at header, up to the next top-level decl."""
    start = text.index(header)
    rest = text[start + len(header):]
    stop = re.search(r'\n/(?:obj|datum|atom|mob|proc|turf)/', rest)
    return rest[:stop.start()] if stop else rest


class StoreyFilteredObstacles(unittest.TestCase):
    def assert_storey_filtered(self, relative, header, loop_target):
        body = body_of(source(relative), header)
        self.assertIn('storey_contents(%s' % loop_target, body,
                      '%s must read only its own storey of the turf' % header)
        self.assertIsNone(
            re.search(r'for \(var/atom/movable/\w+ in (\w+)\)\s*\n(?!.*storey_contents)', body),
            '%s keeps a raw loop over the whole turf' % header)

    def test_hull_tile_refusal_reads_only_her_storey(self):
        self.assert_storey_filtered(
            'code/modules/craft/built_body.dm',
            '/datum/craft_body/built/proc/tile_refusal(', 'D, craft')

    def test_airship_tile_refusal_reads_only_her_storey(self):
        self.assert_storey_filtered(
            'code/modules/naval/air_hull.dm',
            '/datum/craft_body/built/air/tile_refusal(', 'D, craft')

    def test_carriage_cell_refusal_reads_only_its_storey(self):
        body = body_of(source('code/game/objects/structures/carriage.dm'),
                       '/obj/structure/vehicle/carriage/proc/cell_refusal(')
        self.assertIn('for (var/obj/O in storey_contents(T, src))', body)
        # The mob scan must be filtered too: with the object scan narrowed, a
        # human in the cellar would otherwise be missed by it and struck by
        # run_into from the mob scan.
        self.assertIn('for (var/mob/living/L in storey_contents(T, src))', body)
        self.assertNotIn('for (var/mob/living/L in T)', body)

    def test_vehicle_offset_can_cover_reads_only_its_storey(self):
        body = body_of(source('code/modules/craft/vehicle_offset.dm'),
                       '/datum/vehicle_offset/proc/can_cover(')
        self.assertIn('storey_contents(T, owner)', body)


class WaterIsWater(unittest.TestCase):
    """A sea hull takes any salt water, so the water test must not misfire."""

    def test_tile_refusal_accepts_beach_water_first(self):
        body = body_of(source('code/modules/craft/built_body.dm'),
                       '/datum/craft_body/built/proc/tile_refusal(')
        self.assertIn('if (!istype(D, /turf/floor/beach/water)', body)


if __name__ == '__main__':
    unittest.main()

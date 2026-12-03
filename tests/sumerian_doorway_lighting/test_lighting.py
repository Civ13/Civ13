"""Exercise the real Sumerian construction menu's Doorway transition."""
import re
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/save_movement'))
import source_adapter

CONSTRUCTION = '/obj/covers/clay_wall/sumerian/incomplete/attackby'


class Turf(SimpleNamespace):
    pass


class SumerianDoorwayLighting(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        covers = source_adapter.read('code/game/objects/covers_types/covers_buildable.dm')
        construction = source_adapter.extract(covers, CONSTRUCTION)
        option = re.search(r'(?m)^([\t]+)else if \(choice == "Doorway"\)\n((?:\1\t[^\n]*\n)+)', construction)
        if option is None:
            raise AssertionError('The Sumerian clay construction menu must have a Doorway branch')
        body = '\n'.join(line[len(option[1]):] for line in option[2].splitlines())
        turf = source_adapter.read('code/modules/lighting/lighting_turf.dm')
        fields = source_adapter.FIELDS
        try:
            source_adapter.FIELDS += ('has_opaque_atom',)
            cls.recalculate = staticmethod(source_adapter.project(
                turf, '/turf/proc/recalc_atom_opacity', 'src, opacity, contents',
                {'typed_iter': lambda objects, _kind: objects}, method=True,
            ))
        finally:
            source_adapter.FIELDS = fields
        cls.reconsider = staticmethod(source_adapter.project(
            turf, '/turf/proc/reconsider_lights', 'src, affecting_lights',
            {'sun_wall_geometry_changed': lambda _turf: None}
        ))
        cls.transition_source = '/fixture/transition()\n' + body + '\n'

    def finish(self, *, extra_blocker=False):
        wall = SimpleNamespace(opacity=True, density=True, icon_state='sumerian-wall')
        incomplete = SimpleNamespace(icon_state='sumerian-wall_inc2')
        site = wall.loc = Turf(opacity=False, contents=[wall, SimpleNamespace(opacity=extra_blocker)])
        site.recalc_atom_opacity = lambda: self.recalculate(site, site.opacity, site.contents)
        source_updates = []
        site.affecting_lights = [SimpleNamespace(vis_update=lambda: source_updates.append(site.has_opaque_atom))]
        site.reconsider_lights = lambda: self.reconsider(site, site.affecting_lights)
        site.recalc_atom_opacity()
        self.assertTrue(site.has_opaque_atom)
        invalidations = []
        transition = source_adapter.project(
            self.transition_source, '/fixture/transition', 'S, icon_state',
            {'isturf': lambda item: isinstance(item, Turf),
             'los_invalidate': lambda atom, possible_opacity: invalidations.append(
                 (atom, possible_opacity, site.has_opaque_atom))},
        )
        transition(wall, incomplete.icon_state)
        self.assertEqual((wall.density, wall.opacity, wall.icon_state), (False, False, 'sumerian-door'))
        return wall, site, source_updates, invalidations

    def test_open_doorway_clears_the_blocker_before_refreshing_light_and_los(self):
        doorway, site, light_updates, invalidations = self.finish()
        self.assertFalse(site.has_opaque_atom)
        self.assertEqual(light_updates, [False])
        self.assertEqual(invalidations, [(doorway, True, False)])

    def test_another_opaque_object_remains_a_light_blocker(self):
        doorway, site, light_updates, invalidations = self.finish(extra_blocker=True)
        self.assertTrue(site.has_opaque_atom)
        self.assertEqual(light_updates, [True])
        self.assertEqual(invalidations, [(doorway, True, True)])


if __name__ == '__main__':
    unittest.main()

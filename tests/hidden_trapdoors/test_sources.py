"""Source checks for trapdoors hidden under rugs and furniture (trapdoor_covers.dm)."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


class HiddenTrapdoorSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\game\\objects\\structures\\trapdoor_covers.dm"', read('civ13.dme'))

    def test_trapdoor_hooks(self):
        text = read('code/game/objects/structures/trapdoors.dm')
        self.assertIn('trapdoor_cover_open_refusal(src, user)', text)
        self.assertIn('trapdoor_cover_shed_rug(src)', text)
        self.assertIn('trapdoor_cover_crossed(src, AM)', text)

    def test_castle_trapdoor_hooks(self):
        text = read('code/modules/1713/siege/castle_traps.dm')
        self.assertIn('trapdoor_cover_shed_rug(src)', text)
        self.assertIn('trapdoor_cover_crossed(src, AM)', text)

    def test_rugs_refresh(self):
        self.assertIn('trapdoor_cover_refresh_near(T, src)', read('code/modules/1713/woven_art.dm'))
        self.assertIn('trapdoor_cover_refresh_near(get_turf(src), src)', read('code/modules/1713/extra_floors.dm'))

    def test_heavy_furniture_holds_against_cords(self):
        self.assertIn('trapdoor_heavy_cover(D)', read('code/modules/1713/mechanisms.dm'))

    def test_hidden_from_rooms_and_agents(self):
        self.assertIn('!D.cover_hidden', read('code/modules/1713/room_descriptions.dm'))
        self.assertIn('door.cover_hidden', read('code/modules/1713/room_descriptions_storeys.dm'))
        self.assertIn('trapdoor_cover_hidden_from(AM, M)', read('code/modules/agent_control/agent_characters.dm'))

    def test_runtime_state_is_not_saved(self):
        text = read('code/game/objects/structures/trapdoor_covers.dm')
        for name in ('cover_hidden', 'cover_knower_image', 'cover_image_clients'):
            self.assertIn('var/tmp/' + name, text.replace('var/tmp/image/', 'var/tmp/').replace('var/tmp/list/', 'var/tmp/'))


if __name__ == '__main__':
    unittest.main()

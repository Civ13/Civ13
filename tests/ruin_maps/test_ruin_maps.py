"""Treasure maps to buried sites (docs/buried-sites.md), checked offline: the
group switch, how scarce maps are, the dig, and that nothing of the retired
ruin worlds is left in the game or the host. The sites themselves are checked
by tests/buried_sites.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
CODE = ROOT / 'code' / 'modules' / 'persistence'


def proc(text, header):
    start = text.index(header)
    following = re.search(r'\n(?=/|#undef)', text[start + 1:])
    return text[start:start + 1 + following.start()] if following else text[start:]


class GameSourceTests(unittest.TestCase):

    @classmethod
    def setUpClass(cls):
        cls.maps = (CODE / 'ruin_maps.dm').read_text()
        cls.mine_world = (CODE / 'mine_world.dm').read_text()

    def test_everything_waits_for_the_ruins_switch(self):
        self.assertIn('return shard_group && shard_group.enabled && shard_group.ruins', self.maps)
        self.assertIn('!ruins_enabled()', proc(self.maps, '/proc/ruin_map_issue('))
        self.assertIn('!ruins_enabled()', proc(self.maps, '/proc/ruin_map_dig_refusal('))
        group = (CODE / 'shard_group.dm').read_text()
        self.assertIn('ruins = settings["ruins"] == TRUE || settings["ruins"] == 1', group)
        self.assertIn('var/ruins = FALSE', group)

    def test_maps_are_scarce_and_never_issued_in_a_mine_or_slot(self):
        issue = proc(self.maps, '/proc/ruin_map_issue(')
        self.assertIn('counted && map.ruin_map_issued >= RUIN_MAP_DAILY', issue)
        self.assertIn('shard_group.kind == "EXPEDITION"', issue)
        self.assertIn('istype(map, /obj/map_metadata/nomads/mine)', issue)
        digging = (ROOT / 'code' / 'game' / 'turfs' / 'floor_attackby.dm').read_text()
        self.assertIn('ruin_map_found_in_rock(src, H)', digging)
        self.assertEqual(3, digging.count('ruin_map_found_in_earth('))
        self.assertIn('ruin_map_found_fishing(H)', (ROOT / 'code/modules/1713/fishing_grounds.dm').read_text())
        self.assertIn('land;mark_x;mark_y;mark_z;dug;buried', self.maps, 'a map keeps its X through a save')

    def test_the_dig_checks_again_after_the_wait_and_uses_the_map_up(self):
        dig = proc(self.maps, '/proc/ruin_map_dig(')
        self.assertLess(dig.index('do_after('), dig.rindex('ruin_map_dig_refusal(M, H)'))
        self.assertLess(dig.rindex('ruin_map_dig_refusal(M, H)'), dig.index('ruin_map_open_site(M, H)'))
        self.assertIn('qdel(M)', proc(self.maps, '/proc/ruin_map_open_site('))

    def test_no_ruin_world_is_left(self):
        for folder, kinds in (('code', '*.dm'), ('scripts', '*.py'), ('tools', '*.py')):
            for path in (ROOT / folder).rglob(kinds):
                text = path.read_text(encoding='utf-8', errors='replace')
                self.assertNotRegex(text, r'ruin_(survey|expedition|deep|stair|world|flavor|tier)\b|build_ruin', str(path))

    def test_a_built_things_own_holder_is_never_spilled(self):
        spill = proc(self.mine_world, '/proc/mine_world_spill_add(')
        self.assertIn('istype(M, /obj/item/weapon/storage/internal) && !istype(M.loc, /turf)', spill)
        self.assertLess(spill.index('storage/internal'), spill.index('region_travel_worn_entry(M)'))


if __name__ == '__main__':
    unittest.main()

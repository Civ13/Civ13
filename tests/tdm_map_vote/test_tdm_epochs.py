"""TDM servers vote only between team battle epochs (code/processes/mapswap.dm); no BYOND runtime."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/processes/mapswap.dm').read_text(encoding='utf-8')
TDM_EPOCHS = ['Pre-Firearms (3000 B.C-1650 A.D.)', 'Early Fire Arms (1650-1930)', 'World War II (1931-1948)',
              'Modern Fire Arms (1949-2021)', 'Fiction']


def proc_body(signature):
    start = SOURCE.index(signature + '\n')
    following = re.search(r'^/[^/]', SOURCE[start + len(signature) + 1:], re.M)
    return SOURCE[start:start + len(signature) + 1 + (following.start() if following else len(SOURCE))]


def map_lists():
    """Each epoch's map list in /proc/mapswap_epoch_maps(), as (epoch, [map ids])."""
    body = proc_body('/proc/mapswap_epoch_maps(epoch)')
    found = []
    for case in re.finditer(r'^\t\tif \("([^"]+)"\)\n(.*?)^\t\t\t\)', body, re.M | re.S):
        found.append((case.group(1), re.findall(r'^\t+(MAP_\w+) = \d+', case.group(2), re.M)))
    return found


class TdmEpochTest(unittest.TestCase):
    def test_tdm_epochs_are_team_battles_only(self):
        body = proc_body('/proc/tdm_epochs()')
        self.assertEqual(re.findall(r'^\t\t"([^"]+)" = \d+', body, re.M), TDM_EPOCHS)
        for banned in ('PvE', 'Battle Royale', 'HRP', 'Chad', 'Civilization 13'):
            self.assertNotIn(banned, body)

    def test_tdm_server_and_battle_world_use_the_list(self):
        body = proc_body('/process/epochswap/fire()')
        self.assertIn('if (config.allowedgamemodes == "TDM" || tdm_battle_active())\n\t\t\tepochs = tdm_epochs()', body)
        tdm_branch = body[body.index('epochs = tdm_epochs()'):body.index('else if (config.allowedgamemodes == "RP")')]
        self.assertNotIn('epochs = list(', tdm_branch)

    def test_map_vote_falls_back_inside_the_tdm_list(self):
        body = proc_body('/process/mapswap/fire()')
        self.assertIn('if ((config.allowedgamemodes == "TDM" || tdm_battle_active()) && !(epoch in tdm_epochs()))\n'
                      '\t\t\tepoch = pick(tdm_epochs())', body)
        self.assertLess(body.index('epoch = pick(tdm_epochs())'), body.index('mapswap_epoch_maps(epoch)'))

    def test_every_tdm_epoch_has_a_map_list(self):
        lists = dict(map_lists())
        for epoch in TDM_EPOCHS:
            self.assertTrue(lists.get(epoch), epoch)

    def test_no_map_is_listed_twice_in_an_epoch(self):
        for epoch, maps in map_lists():
            self.assertEqual(len(maps), len(set(maps)), epoch)


class FixedBattleMapTest(unittest.TestCase):
    def test_fixed_map_skips_both_votes(self):
        fixed = proc_body('/proc/tdm_fixed_battle_map()')
        self.assertIn('config.battle_fixed_map', fixed)
        self.assertIn('in tdm_battle_map_choices()', fixed, 'only a map the battle could be voted onto')
        epoch = SOURCE[SOURCE.index('/process/epochswap/fire()'):SOURCE.index('/proc/tdm_fixed_battle_map()')]
        self.assertLess(epoch.index('tdm_fixed_battle_map()'), epoch.index('vote.initiate_vote("epoch"'))
        swap = proc_body('/process/mapswap/fire()')
        self.assertLess(swap.index('tdm_fixed_battle_map()'), swap.index('vote.initiate_vote("map"'))
        self.assertIn('uppertext(map.ID) != fixed', swap)

    def test_barracks_refuses_a_vote_and_config_reads_it(self):
        barracks = (ROOT / 'code/modules/tdm_barracks/barracks_map_vote.dm').read_text(encoding='utf-8')
        self.assertIn('tdm_fixed_battle_map()', barracks)
        config = (ROOT / 'code/datums/configuration.dm').read_text(encoding='utf-8')
        self.assertIn('if ("battle_fixed_map")', config)
        battle = (ROOT / 'code/modules/tdm_barracks/battle.dm').read_text(encoding='utf-8')
        update = battle[battle.index('/datum/tdm_battle/proc/update_between_rounds()'):]
        self.assertLess(update.index('building["map"] = fixed'), update.index('battle_mapswap.py --update'))


if __name__ == '__main__':
    unittest.main()

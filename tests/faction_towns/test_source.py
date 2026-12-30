"""Faction towns: source contract checks.

    python3 tests/faction_towns/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/faction_towns/probe.dm
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class FactionTownsSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = read('code/game/mob/groups/faction_towns.dm')

    def proc(self, name):
        return self.text.split('proc/%s(' % name, 1)[1].split('\n/', 1)[0]

    def test_verb_granted_with_the_faction_verbs(self):
        self.assertEqual(read('code/game/mob/groups/factions.dm').count('verbs += /mob/living/human/proc/faction_towns_menu'), 2)

    def test_towns_follow_a_renamed_faction(self):
        rename = read('code/game/mob/groups/faction_recruitment.dm').split('proc/recruitment_rename_faction(', 1)[1].split('\n/', 1)[0]
        self.assertLess(rename.index('S["towns"], old_name, new_name'), rename.index('faction_towns_changed()'))

    def test_a_mark_is_a_name_and_not_a_claim(self):
        # Nothing refuses a mark for lying over another faction's, and no rule elsewhere reads one.
        self.assertNotIn('faction_towns_at(', self.proc('add_faction_town_place'))
        readers = {path.relative_to(ROOT).as_posix() for path in (ROOT / 'code').rglob('*.dm')
                   if re.search(r'faction_town(s_at|_name_at)\(', path.read_text(encoding='utf-8', errors='replace'))}
        # agent_discord_place.dm only tells the town's name to whoever stands in it.
        self.assertEqual(readers, {'code/game/mob/groups/faction_towns.dm', 'code/modules/provinces/province_town_start.dm', 'code/modules/agent_control/agent_discord_place.dm'})

    def test_marking_is_rechecked_after_the_prompts(self):
        self.assertIn('can_manage_towns(src, faction)', self.proc('faction_town_recheck'))
        mark = self.proc('faction_town_mark')
        self.assertLess(mark.rindex('player_input('), mark.index('faction_town_recheck(faction)'))
        self.assertLess(mark.index('faction_town_recheck(faction)'), mark.index('add_faction_town_place('))
        expand = self.proc('faction_town_expand')
        self.assertLess(expand.index('pick_option('), expand.index('faction_town_recheck(faction)'))
        self.assertLess(expand.index('faction_town_recheck(faction)'), expand.index('expand_faction_town_area('))
        change = self.proc('faction_town_change')
        self.assertLess(change.rindex('player_input('), change.index('faction_town_recheck(faction)'))
        self.assertLess(change.index('faction_town_recheck(faction)'), change.index('remove_faction_town_place('))

    def test_steps_read_the_index(self):
        self.assertIn('faction_town_step()', read('code/modules/1713/room_descriptions.dm'))
        self.assertIn('faction_town_index[faction_town_cell(', self.proc('faction_towns_at'))
        self.assertNotIn('town_state()', self.proc('faction_towns_at'))
        self.assertIn('var/global/list/faction_town_index = null', self.text)


if __name__ == '__main__':
    unittest.main()

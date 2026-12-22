"""Offline checks for player houses in factions (faction_houses.dm)."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run  # noqa: E402

ROOT = run.ROOT


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


HOUSES = read(run.HOUSES)
ROSTER = read('code/game/mob/groups/faction_roster.dm')
FACTIONS = read('code/game/mob/groups/factions.dm')
GIVE = read('code/game/mob/living/carbon/give.dm')


class FactionHousesSource(unittest.TestCase):
    def test_included_and_controls_apply(self):
        dme = read('civ13.dme')
        self.assertIn('#include "code\\game\\mob\\groups\\faction_houses.dm"', dme)
        for control in run.CONTROLS:
            target, old, _new = run.CONTROLS[control]
            self.assertEqual(read(target).count(old), 1, control)

    def test_nothing_sleeps_and_no_eager_globals(self):
        for banned in ('sleep(', 'spawn(', 'WWinput(', 'input(', 'var/global/', 'var/list/global'):
            self.assertNotIn(banned, HOUSES)

    def test_roster_keys_are_houses(self):
        for signature in ('/obj/map_metadata/proc/faction_on_roster(', '/obj/map_metadata/proc/faction_full_for(',
                          '/obj/map_metadata/proc/faction_roster_add(', '/obj/map_metadata/proc/faction_roster_remove('):
            self.assertIn('account = faction_house_of_key(account)', run.recruitment.proc_text(ROSTER, signature))
        normalize = run.recruitment.proc_text(ROSTER, '/obj/map_metadata/proc/faction_roster_normalize(')
        self.assertLess(normalize.index('faction_house_normalize()'), normalize.index('!persistence_owner_valid(account)'))
        touch = run.recruitment.proc_text(ROSTER, '/obj/map_metadata/proc/faction_roster_touch(')
        self.assertLess(touch.index('faction_house_follow(H, pledge)'), touch.index('faction_roster_add(H.civilization, house)'))
        self.assertIn('faction_house_rename(old_name, new_name)', ROSTER)

    def test_house_moves_together(self):
        leaving = run.recruitment.proc_text(FACTIONS, '/mob/living/human/proc/faction_leaving_proc()')
        self.assertIn('faction_house_move(faction_house_key(src), "none", src, TRUE)', leaving)
        self.assertIn('faction_house_set_perm(index, TRUE)', GIVE)
        self.assertIn('faction_house_set_perm(index, FALSE)', GIVE)
        for path, call in (('code/game/mob/groups/faction_creation.dm', 'faction_house_move(faction_house_key(owner), newname, owner, FALSE)'),
                           ('code/game/mob/groups/colony_charter.dm', 'faction_house_move(faction_house_key(founder), name, founder, FALSE)'),
                           ('code/game/mob/groups/faction_start.dm', 'faction_house_move(faction_house_of_key(client.ckey), faction, H, FALSE)')):
            self.assertIn(call, read(path))

    def test_house_name_never_uses_the_key(self):
        name = run.recruitment.proc_text(HOUSES, '/proc/faction_house_name(')
        self.assertNotIn('ckey', name)
        self.assertNotIn('[house]', name)

    def test_native_probe_covers_the_house_rules(self):
        probe = read('tests/faction_houses/probe.dm')
        for label in ('kin follows the house pledge', 'house holds one roster place', 'lone member keeps its place',
                      'leaving moves the whole house', 'house cooldown blocks every character', 'joining moves the whole house',
                      'captive kin blocks joining', 'permission reaches the whole house', 'old house loses the seat',
                      'a house keeps the roster it played last', 'slot rows merge into the house row'):
            self.assertIn(label, probe)


if __name__ == '__main__':
    unittest.main()

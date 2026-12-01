"""Source guards for magic access (magic_access.dm): every Discord-verified player may take part in magic."""
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
ACCESS = (ROOT / 'code/modules/divine/magic_access.dm').read_text()
PATRON = (ROOT / 'code/modules/admin/verbs/divine_patron.dm').read_text()
COVENANT = (ROOT / 'code/modules/divine/covenant.dm').read_text()
JOURNAL = (ROOT / 'code/modules/divine/journal.dm').read_text()
STATS = (ROOT / 'code/game/mob/living/carbon/human/human_stats.dm').read_text()
ADMIN_VERBS = (ROOT / 'code/modules/admin/admin_verbs.dm').read_text()
sys.path.insert(0, str(ROOT / 'scripts/shard-group'))


def body(text, path):
    return text.split(path, 1)[1].split('\n/', 1)[0]


class MagicAccess(unittest.TestCase):
    def test_built_without_a_separate_whitelist(self):
        dme = (ROOT / 'civ13.dme').read_text()
        self.assertIn('#include "code\\modules\\divine\\magic_access.dm"', dme)
        self.assertNotIn('magic_whitelist', dme)
        self.assertNotIn('magic_whitelist', ADMIN_VERBS)
        self.assertFalse((ROOT / 'code/modules/divine/magic_whitelist.dm').exists())
        self.assertFalse((ROOT / 'code/modules/admin/verbs/magic_whitelist.dm').exists())
        self.assertFalse((ROOT / 'tools/opendream-client/native/MagicWhitelist.cs').exists())
        import shard_group
        self.assertNotIn('magic-whitelist', shard_group.GROUP_ACTIONS)
        self.assertEqual(('admins.txt',), shard_group.FRONT_FILES)

    def test_discord_verification_is_the_gate(self):
        self.assertIn('map && map.persistence', body(ACCESS, '/proc/magic_access_applies()'))
        self.assertIn('account_verified(key)', body(ACCESS, '/proc/magic_key_allowed('))
        allowed = body(ACCESS, '/mob/living/human/proc/magic_allowed()')
        self.assertIn('magic_access_applies()', allowed)
        self.assertLess(allowed.index('divine_is_own_god()'), allowed.index('magic_key_allowed(magic_key())'))

    def test_every_way_in_checks_access(self):
        self.assertIn('magic_allowed()', body(COVENANT, '/mob/living/human/proc/divine_refresh_verbs()'))
        problem = body(COVENANT, '/mob/living/human/proc/divine_problem(')
        self.assertLess(problem.index('magic_allowed()'), problem.index('divine_spells_allowed()'))
        self.assertIn('magic_allowed()', body(JOURNAL, '/mob/living/human/proc/can_read_divine_journal()'))
        self.assertIn('statname == "magic" && !magic_allowed()', body(STATS, '/mob/living/human/proc/setStat('))
        self.assertIn('statname == "magic" && multiplier > 0 && !magic_allowed()', body(STATS, '/mob/living/human/proc/adaptStat('))
        initiate = PATRON.split('if ("Initiate a follower")', 1)[1].split('if ("Teach an invocation"', 1)[0]
        self.assertIn('magic_access_admit(H)', initiate)
        teach = PATRON.split('if ("Teach an invocation", "Take back an invocation")', 1)[1].split('if ("Release a follower")', 1)[0]
        self.assertIn('magic_access_admit(H)', teach)

    def test_staff_cannot_grant_access(self):
        # Staff no longer keep a list: an unverified player is refused, never added.
        admit = body(PATRON, '/client/proc/magic_access_admit(')
        self.assertIn('H.magic_allowed()', admit)
        self.assertIn('return FALSE', admit)
        self.assertNotIn('alert(', admit)

    def test_players_never_see_the_gate(self):
        # Hidden mechanic: the refusal a follower sees stays in the fiction.
        problem = body(COVENANT, '/mob/living/human/proc/divine_problem(')
        self.assertIn('return "No answer comes."', problem)
        self.assertNotIn('Discord', problem.split('magic_allowed()', 1)[1].split('\n', 2)[1])


if __name__ == '__main__':
    unittest.main()

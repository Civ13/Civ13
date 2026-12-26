"""Source contracts for preferences shared across a shard group's regions. Never launches BYOND."""
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import run  # noqa: E402

SAVING = 'code/modules/client/preferencesSQLite/preferences_saving&loading&del.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class SharedPrefsSourceTests(unittest.TestCase):
    def test_every_reader_goes_through_stored_charprefs(self):
        for path in ('code/modules/client/preferencesSQLite/preferences.dm', SAVING):
            source = read(path)
            self.assertNotIn('splittext(file2text("SQL/charprefs.txt")', source)
            self.assertNotIn('splittext(file2text(F), "|||\\n")\n\t\tif (preferences_exist', source)
        self.assertIn('charprefs = stored_charprefs()', read(SAVING))
        self.assertIn('var/list/charprefs = stored_charprefs()', read('code/modules/client/preferencesSQLite/preferences.dm'))

    def test_save_writes_the_shared_file_in_a_group(self):
        source = read(SAVING)
        save = source[source.index('/datum/preferences/proc/save_preferences('):]
        self.assertLess(save.index('return write_shared_prefs(client_ckey,'), save.index('var/F = file("SQL/charprefs.txt")'))

    def test_cached_prefs_reload_on_reconnect(self):
        source = read('code/modules/client/client_procs.dm')
        block = source[source.index('var/cached_prefs = !!prefs'):source.index('prefs.last_ip = public_address()')]
        self.assertIn('prefs.client = src', block)
        self.assertIn('if (cached_prefs && shared_prefs_path(ckey))\n\t\tprefs.load_preferences()', block)

    def test_runtime_state_survives_a_reload(self):
        source = read(SAVING)
        self.assertIn('"last_ip", "muted"', source)
        self.assertIn('if ((isnum(vars[varname]) || istext(vars[varname])) && !forbidden_pref_save_varnames.Find(varname))', source)

    def test_gateway_writes_choices_but_not_fresh_preferences(self):
        self.assertNotIn('shard_group.kind != "GATEWAY"', read(SAVING))
        self.assertIn('if (!shared_prefs_gateway())\n\t\t\t\tsave_preferences(charprefs)', read('code/modules/client/preferencesSQLite/preferences.dm'))

    def test_toggles_off_by_default_are_saved_when_on(self):
        save = read(SAVING)[read(SAVING).index('/datum/preferences/proc/save_preferences('):]
        self.assertLess(save.index('toggles_on = toggles_turned_on()'), save.index('var/list/vars_to_save'))
        self.assertIn('"preferences_disabled", "toggles_on"', save)

    def test_fixture_counts_its_checks(self):
        probe = read('tests/shared_prefs/probe.dm')
        self.assertEqual(probe.count('shared_prefs_probe_check("'), run.EXPECTED_CHECKS)


if __name__ == '__main__':
    unittest.main()

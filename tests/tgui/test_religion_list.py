"""Read-only Religion List contracts; no DM/native execution."""
from pathlib import Path
import re
import unittest
import reader_base

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/game/mob/groups/religions.dm').read_text(errors='replace')
VERB = SOURCE.split('/mob/proc/religion_list()', 1)[1].split('/mob/proc/show_religion_list()', 1)[0]
OPEN = SOURCE.split('/mob/proc/show_religion_list()', 1)[1].split('/datum/topic_state/reader/religion_list/reader_allowed', 1)[0]
RULE = reader_base.rule(SOURCE, 'religion_list')
UPDATE = reader_base.UPDATE


class ReligionListContract(unittest.TestCase):
    def test_verb_identity_and_mode_gate_precede_data_or_window_delivery(self):
        for marker in ('set name = "Check Religion List"', 'set category = "Faction"', 'set src = usr', 'usr != src'):
            self.assertIn(marker, VERB)
        self.assertLess(VERB.index('usr != src'), VERB.index('show_religion_list()'))
        self.assertIn('if (!nano_viewer_present(src) || !map || !map.civilizations)', OPEN)
        self.assertLess(OPEN.index('!map.civilizations'), OPEN.index('for (var/rel in R)'))

    def test_transmits_only_public_names_traditions_and_member_counts_largest_first(self):
        self.assertIn('var/list/R = faith_registry()', OPEN)
        self.assertIn('for (var/rel in R)', OPEN)
        self.assertIn('"name" = html_encode("[rel]")', OPEN)
        self.assertIn('"tradition" = F["style"]', OPEN)
        self.assertIn('"members" = members', OPEN)
        self.assertIn('"grade" = max(-1, faith_house_grade(rel))', OPEN)
        self.assertIn('faith_members_here(rel)', OPEN)
        self.assertIn('if (other["members"] < members)', OPEN)
        for private in ('"head"', '"head_name"', '"id"', '"founded"', 'points'):
            self.assertNotIn(private, OPEN)
        self.assertNotIn('custom_religions', OPEN)
        self.assertNotRegex(OPEN, r'map\.\w+\s*(?:\+=|-=|=(?!=))')

    def test_state_projection_preserves_observer_and_dead_owner_access_and_rejects_stale_owners(self):
        # The shared guard binds the window to its owner; this window adds the mode rule.
        self.assertEqual(RULE, 'map && map.civilizations')
        self.assertIn('var/datum/topic_state/reader/religion_list/reader_state = new(user, user)', OPEN)
        allowed = reader_base.allowed
        for kind in ('human', 'observer', 'dead owner'):
            owner = object()
            self.assertTrue(allowed(owner, owner, owner, owner), kind)
            self.assertFalse(allowed(owner, object(), owner, owner), kind)
            self.assertFalse(allowed(owner, owner, owner, owner, connected=False), kind)
            self.assertFalse(allowed(owner, owner, owner, owner, rule=False), kind)
        self.assertFalse(allowed(None, None, None, None))
        self.assertNotRegex(RULE, r'ishuman|isliving|stat|shared_nano_interaction|religious_leader|civilization ==')

    def test_close_is_noninterfering_and_state_and_snapshot_are_bound_to_this_mob(self):
        for marker in ('ui.use_on_close_logic(FALSE)', 'ui.open()', '_state = reader_state', 'var/mob/user = src', 'var/ui_key = "religion_list"'):
            self.assertIn(marker, OPEN)
        self.assertLess(OPEN.index('ui.use_on_close_logic(FALSE)'), OPEN.index('ui.open()'))
        self.assertNotIn('set_using_object', OPEN)
        self.assertNotIn('unset_using_object', OPEN)
        self.assertNotIn('artillery_window', OPEN)

    def test_manager_refresh_checks_owner_and_only_sends_status_without_querying_points(self):
        for marker in ('!user || !src_object || !state', 'close()', 'push_data(null, TRUE)'):
            self.assertIn(marker, UPDATE)
        self.assertLess(UPDATE.index('close()'), UPDATE.index('push_data(null, TRUE)'))
        self.assertIn('new /datum/nanoui/tgui/snapshot(user, src, ui_key,', OPEN)
        self.assertNotIn('faith_registry', UPDATE)
        self.assertNotIn('show_religion_list()', UPDATE)
        self.assertNotIn('set_auto_update', OPEN + UPDATE)
        self.assertNotIn('spawn(', OPEN + UPDATE)

    def test_both_renderers_are_read_only_and_frontend_checks_follow_source_dependencies(self):
        transport = (ROOT / 'code/modules/nano/tgui.dm').read_text()
        self.assertIn('/datum/nanoui/tgui/Topic', transport)
        self.assertNotIn('religion_list.tmpl', transport.split('/datum/nanoui/tgui/Topic', 1)[0])
        legacy = (ROOT / 'code/modules/nano/_nanoui.dm').read_text()
        self.assertIn('/datum/nanoui/Topic', legacy)
        legacy = legacy.split('/datum/nanoui/Topic', 1)[1]
        for marker in ('status != STATUS_INTERACTIVE', 'src_object.Topic'):
            self.assertIn(marker, legacy)
        self.assertLess(legacy.index('status != STATUS_INTERACTIVE'), legacy.index('src_object.Topic'))
        self.assertFalse((ROOT / 'UI/templates').exists())
        workflow = (ROOT / '.github/workflows/tgui.yml').read_text()
        self.assertIn("'code/game/mob/groups/religions.dm'", workflow)
        self.assertIn("'UI/js/libraries/doT.js'", workflow)


if __name__ == '__main__':
    unittest.main()

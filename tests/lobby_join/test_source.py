"""Offline preservation checks. These do not execute BYOND or prove client behavior."""
from pathlib import Path
import hashlib
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
# From master 70f058c37f plus the nomad respawn wait (dd28de8b6e) and the
# lobby_returns hook (07ef1f1e8f). The admission proc stays byte-for-byte
# equivalent, and the four role builders keep their original filter bodies.
BASE_JOIN_SHA = '6e0316a603bbaee00ca0f50f76bd318dd6a19260ad79d35caf8717a920b80392'
MENU_FILTER_SHAS = {
    ('code/game/mob/new_player/new_player.dm', 'LateChoices()'): '399bb0a8290c5e56f9d433f8ea7a706ed6aa532857232647dec5310bb62c5d84',
    ('code/game/objects/map_metadata/campaign_old.dm', 'LateChoicesCampaign(factjob)'): 'd84a451751cb503cabdc2ab88cf25a9aaa256a55fd7c60379b759b619faafb49',
    ('code/game/objects/map_metadata/campaign_new.dm', 'LateChoicesCampaignNew(factjob)'): '5ddc1019edaa41193f35f9860917929ff181eb15ee28ce9991e35609fb8316a9',
    ('code/game/objects/map_metadata/rotstadt.dm', 'LateChoicesRotstadt()'): '4f96b7a86c6ff1181f955136d7496047821f6de2b21e51bcc9f1e31849c41d9f',
}


def procedure(source, name):
    start = source.index(name)
    next_type = re.search(r"^/(?!/)", source[start + len(name):], re.M)
    end = start + len(name) + next_type.start() if next_type else len(source)
    return source[start:end].rstrip()


def digest(value):
    return hashlib.sha256("\n".join(line.rstrip() for line in value.splitlines()).encode()).hexdigest()


class LobbyJoinSource(unittest.TestCase):
    def test_join_accessible_from_invisible_lobby(self):
        source = (ROOT / "code/game/mob/new_player/new_player.dm").read_text()
        verb = procedure(source, "/client/verb/Join()")
        # BYOND defaults verb invisibility to its source object's invisibility.
        # The lobby remains invisible; only the Join command is exposed.
        lobby = source[:source.index("\n/mob/new_player/")]
        self.assertRegex(lobby, r"(?m)^\s*invisibility = 101\s*$")
        def accessible(body):
            return re.findall(r"(?m)^\s*set invisibility = (\d+)\s*$", body) == ["0"]
        self.assertTrue(accessible(verb))
        self.assertFalse(accessible(verb.replace("\tset invisibility = 0\n", "")))
        self.assertFalse(accessible(verb.replace("set invisibility = 0", "set invisibility = 101")))
        self.assertNotRegex(verb, r"(?m)^\s*(?:src\.)?(?:invisibility|see_invisible)\s*=")

    def test_native_file_menu_invokes_the_same_verb(self):
        skin = (ROOT / "interface/skin.dmf").read_text()
        menu = skin[skin.index('menu "menu"'):]
        match = re.search(r'\telem "join-round"\n(.*?)(?=\telem |\Z)', menu, re.S)
        self.assertIsNotNone(match)
        item = match.group(1)
        self.assertIn('name = "&Join round"', item)
        self.assertIn('category = "&File"', item)
        self.assertEqual(re.findall(r'^\s*command = "(.*)"$', item, re.M), ['Join'])
        self.assertNotIn('byond://', item)

    def test_canonical_admission_and_job_body_preserved(self):
        source = (ROOT / "code/game/mob/new_player/new_player.dm").read_text()
        body = procedure(source, "/mob/new_player/proc/process_lobby_join(")
        self.assertEqual(digest(body), BASE_JOIN_SHA)

    def test_trait_validation_covers_waits_readiness_and_creation(self):
        source = (ROOT / "code/game/mob/new_player/new_player.dm").read_text()
        self.assertNotIn("check_trait_points(", source)
        guard = 'get_trait_selection_error(client.prefs.traits)'
        topic = procedure(source, "/mob/new_player/Topic(")
        self.assertIn('if (ready && ' + guard + ')\n\t\t\t\tready = FALSE', topic)
        admission = procedure(source, "/mob/new_player/proc/lobby_join_admission_current(")
        self.assertIn('&& !' + guard, admission)
        for name in ('lobby_join_input', 'lobby_join_confirmation'):
            wait = procedure(source, '/mob/new_player/proc/' + name + '(')
            self.assertGreaterEqual(wait.count('!lobby_join_admission_current()'), 2)
        late = procedure(source, '/mob/new_player/proc/AttemptLateSpawn(')
        self.assertLess(late.index('allow_new_character(src)'), late.index(guard))
        self.assertLess(late.index(guard), late.index('spawn_late_character('))
        creation = procedure(source, '/mob/new_player/proc/create_character(')
        self.assertLess(creation.index('fresh_character_admitted()'), creation.index('get_trait_selection_error(setup.traits)'))
        self.assertLess(creation.index('get_trait_selection_error(setup.traits)'), creation.index('delayed_spawning_as_job.total_positions'))
        self.assertLess(creation.index('setup.be_random_body'), creation.index('mind.transfer_to('))
        self.assertEqual(creation.count('qdel(new_character)'), 4)
        self.assertIn('character_slot_name_conflict(', creation)
        self.assertEqual(creation.count('spawning = FALSE'), 3)
        self.assertIn('var/copied_preferences = setup.copy_to(new_character)', creation)
        self.assertIn('if (!copied_preferences)', creation)
        randomizer = (ROOT / 'code/game/mob/new_player/preferences_setup.dm').read_text()
        self.assertIn('return copy_to(H,1)', randomizer)
        ticker = procedure((ROOT / 'code/game/gameticker.dm').read_text(),
                          '/datum/controller/gameticker/proc/create_characters()')
        self.assertIn('if (player.create_character())\n\t\t\t\t\tqdel(player)', ticker)
        self.assertIn('player.ready = FALSE', ticker)

    def test_menu_filters_preserved(self):
        for (path, name), expected in MENU_FILTER_SHAS.items():
            with self.subTest(menu=name):
                source = (ROOT / path).read_text()
                body = procedure(source, "/mob/new_player/proc/" + name)
                filter_parts = []
                collecting = False
                for line in body.splitlines():
                    if 'for (var/datum/job/job in job_master.faction_organized_occupations)' in line:
                        collecting = True
                    if collecting and line.strip().startswith(('considered_sides |=', 'join_jobs[job.title] =')):
                        collecting = False
                        filter_parts.append('ROLE AVAILABLE')
                    if collecting and line.strip():
                        filter_parts.append(line)
                self.assertEqual(digest("\n".join(filter_parts)), expected)
                self.assertIn('show_latechoices_window(join_jobs', body)
                self.assertNotIn('SelectedJob=', body)
                self.assertNotIn('show_browse(', body)
                if name == 'LateChoices()':
                    self.assertRegex(body, r'if \(job_is_available\)\n\t\t\tjoin_jobs\[job.title\] = job')
                    self.assertIn('join_jobs |= "Company Member"', body)
                    self.assertIn('if (lobby_join_validation)\n\t\treturn show_latechoices_window(join_jobs)', body)
                else:
                    self.assertEqual(body.count('join_jobs[job.title] = job'), filter_parts.count('ROLE AVAILABLE'))

    def test_typed_and_button_share_request_owner(self):
        source = (ROOT / "code/game/mob/new_player/new_player.dm").read_text()
        topic = procedure(source, "/mob/new_player/Topic(")
        verb = procedure(source, "/client/verb/Join()")
        native = procedure(source, "/mob/new_player/proc/native_join_round()")
        self.assertIn("return handle_lobby_join(href_list)", topic)
        self.assertNotIn('href_list["SelectedJob"]', topic)
        self.assertNotIn('LateChoices()', topic)
        self.assertIn("N.native_join_round()", verb)
        self.assertIn("usr.client != src || mob != usr", verb)
        self.assertIn("!istype(mob, /mob/new_player)", verb)
        self.assertNotIn('/mob/new_player/verb/Join()', source)
        self.assertIn("handle_lobby_join(join_request, TRUE)", native)
        self.assertNotIn("AttemptLateSpawn", verb)
        self.assertNotIn("Topic(", verb)
        owner = procedure(source, "/mob/new_player/proc/handle_lobby_join(")
        self.assertIn("lobby_join_active || src != usr", owner)
        self.assertLess(owner.index('href_list["SelectedJob"]'), owner.index('process_lobby_join(href_list)'))
        self.assertEqual(owner.count("clear_lobby_join()"), 2)
        for field in ("lobby_join_active", "lobby_join_client", "lobby_join_native", "lobby_join_selected"):
            self.assertIn('"' + field + '"', procedure(source, "/mob/new_player/persistence_runtime_var("))

    def test_role_picker_reenters_admission_after_wait(self):
        source = (ROOT / "code/game/mob/new_player/late_choices_helpers.dm").read_text()
        body = procedure(source, "/mob/new_player/proc/show_latechoices_window(")
        before, after = body.split('var/selected_job = pick_option(', 1)
        self.assertIn('if (lobby_join_validation)', before)
        self.assertIn('!lobby_join_active || !lobby_join_admission_current()', before)
        self.assertIn('!(selected_job in join_jobs)', before)
        self.assertIn('return process_lobby_join(list("SelectedJob" = selected_job))', before)
        self.assertIn('!selected_job || !(selected_job in join_jobs) || !lobby_join_admission_current()', after)
        self.assertIn('join_mode != lobby_join_mode()', after)
        self.assertIn('join_request[join_mode] = 1', after)
        self.assertIn('return process_lobby_join(join_request)', after)
        self.assertNotIn("AttemptLateSpawn", body)
        self.assertNotIn('show_browse(', body)

    def test_campaign_faction_picker_returns_original_ids(self):
        source = (ROOT / "code/game/mob/new_player/new_player.dm").read_text()
        body = procedure(source, "/mob/new_player/proc/lobby_join_input(")
        self.assertIn('picker_option(capitalize(faction), value = faction)', body)
        self.assertIn('result = pick_option(src, message, title, rows, default_value)', body)
        self.assertIn('else\n\t\tresult = WWinput(', body)

    def test_topic_requires_owning_usr(self):
        source = (ROOT / "code/game/mob/new_player/new_player.dm").read_text()
        topic = procedure(source, "/mob/new_player/Topic(")
        self.assertLess(topic.index("if (usr != src)\n\t\treturn FALSE"), topic.index("if (lobby_join_active)"))


if __name__ == "__main__":
    unittest.main()

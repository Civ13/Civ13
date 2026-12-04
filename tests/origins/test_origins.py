"""Peoples of the Nomads lands: the origin table stays consistent with the
languages, name generators and colour tables it points at. Offline only."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ORIGINS = (ROOT / 'code/game/mob/living/carbon/human/origins.dm').read_text()
SPAWN = (ROOT / 'code/game/mob/living/carbon/human/nomads_spawn.dm').read_text()
CLIMATES = {'tundra', 'taiga', 'temperate', 'semiarid', 'sea', 'desert', 'savanna', 'jungle'}


def dm_list(text):
    return re.findall(r'"([^"]+)"', text)


def origins():
    found = {}
    for block in re.split(r'\n(?=/datum/origin/)', ORIGINS)[1:]:
        block = block.split('\nvar/global')[0]
        fields = dict(re.findall(r'^\t(\w+) = (.+)$', block, re.M))
        found[fields['id'].strip('"')] = fields
    return found


def tables():
    body = ORIGINS[ORIGINS.index('/proc/land_origin_tables()'):ORIGINS.index('/proc/land_has_origins')]
    named = {}
    for name, rows in re.findall(r'var/list/(\w+) = list\((.*?)\)\n', body, re.S):
        named[name] = dict(re.findall(r'"(\w+)" = "(\w+)"', rows))
    lands = dict(re.findall(r'(MAP_\w+) = (\w+)', body[body.index('tables = list('):]))
    return named, lands


class OriginTable(unittest.TestCase):
    def test_every_people_points_at_real_data(self):
        languages = set(re.findall(r'^\s*name\s*=\s*"([^"]+)"', (ROOT / 'code/game/mob/language/earth.dm').read_text(), re.M))
        species = (ROOT / 'code/game/mob/living/carbon/human/species/species.dm').read_text()
        colours = (ROOT / 'code/_helpers/global_lists.dm').read_text()
        hair = set(dm_list(colours[colours.index('var/list/hair_colors'):colours.index('var/list/eye_colors')])[::2])
        eyes = set(dm_list(colours[colours.index('var/list/eye_colors'):colours.index('var/global/list/global_mutations')])[::2])
        people = origins()
        self.assertGreaterEqual(len(people), 20)
        names = [f['name'] for f in people.values()]
        self.assertEqual(len(names), len(set(names)))
        for oid, f in people.items():
            self.assertIn(f['language'].strip('"'), languages, oid)
            self.assertIn('/datum/species/proc/get_random_%s_name(' % f['name_style'].strip('"'), species, oid)
            # A people never sets looks: no look may mark someone as one people.
            self.assertFalse({'hair', 'eyes', 'skin'} & set(f), oid)
        looks = ORIGINS[ORIGINS.index('/proc/birthplace_looks('):ORIGINS.index('/proc/land_has_origins')]
        named = dict(re.findall(r'var/list/(\w+) = list\(([^)]*)\)', looks))
        rows = re.findall(r'"(\w+)" = list\((\w+), (\w+), list\((-?\d+), (-?\d+)\)\)', looks)
        self.assertEqual({r[0] for r in rows}, CLIMATES | {'default'})
        for climate, eye_list, hair_list, light, dark in rows:
            self.assertTrue(set(dm_list(named[eye_list])) <= eyes, climate)
            self.assertTrue(set(dm_list(named[hair_list])) <= hair, climate)
            # Wide ranges: every climate spans at least 60 tones.
            self.assertTrue(0 >= int(light) > int(dark) >= -185, climate)
            self.assertGreaterEqual(int(light) - int(dark), 60, climate)

    def test_every_land_covers_every_climate(self):
        people = origins()
        named, lands = tables()
        for land in ('MAP_NOMADS_GAIA', 'MAP_NOMADS_EUROPE', 'MAP_NOMADS_AFRICA', 'MAP_NOMADS_ASIA',
                     'MAP_NOMADS_AMERICAS_NORTH', 'MAP_NOMADS_AMERICAS_SOUTH', 'MAP_NOMADS_JUNGLE',
                     'MAP_NOMADS_DESERT'):
            self.assertIn(land, lands)
        for land, table_name in lands.items():
            table = named[table_name]
            self.assertIn('default', table, land)
            self.assertTrue(set(table) - {'default'} <= CLIMATES, land)
            for origin_id in table.values():
                self.assertIn(origin_id, people, land)

    def test_the_americas_have_their_own_peoples(self):
        named, lands = tables()
        gaia = set(named[lands['MAP_NOMADS_GAIA']].values())
        for land in ('MAP_NOMADS_AMERICAS_NORTH', 'MAP_NOMADS_AMERICAS_SOUTH'):
            self.assertFalse(set(named[lands[land]].values()) & gaia, land)

    def test_spawn_uses_the_table_and_records_the_origin(self):
        self.assertIn('else if (map && land_has_origins(map.ID))\n\t\tchoose_origin(mob_area ? mob_area.climate : null)', SPAWN)
        for retired in ('MAP_NOMADS_EUROPE', 'MAP_NOMADS_AFRICA', 'MAP_NOMADS_ASIA', 'MAP_NOMADS_GAIA'):
            self.assertNotIn(retired, SPAWN)
        apply = ORIGINS[ORIGINS.index('/mob/living/human/proc/apply_origin'):]
        self.assertLess(apply.index('origin_id = O.id'), apply.index('if (keep_setup)'))
        self.assertLess(apply.index('if (keep_setup)'), apply.index('update_character_appearance'))
        self.assertIn('var/list/looks = birthplace_looks(climate)', apply)
        self.assertNotIn('O.skin', ORIGINS)
        choose = ORIGINS[ORIGINS.index('/mob/living/human/proc/choose_origin'):ORIGINS.index('/mob/living/human/proc/apply_origin')]
        # Nobody without a keyboard is asked anything, and a second call is a no-op.
        self.assertIn('if (QDELETED(map) || origin_id || persistence_restored)\n\t\treturn FALSE', choose)
        self.assertLess(choose.index('if (player_choosing)'), choose.index('pick_option'))
        self.assertEqual(choose.count('if (QDELETED(src) || origin_id || persistence_restored || QDELETED(birth_map) || map != birth_map)'), 2)
        self.assertIn('picker_option(people, "Mother tongue: [option.language]", value = option)', choose)
        self.assertIn('if (chooser && client == chooser && chooser.mob == src && istype(picked, /datum/origin))', choose)

    def test_new_persistent_bodies_cannot_use_unverified_saved_appearance(self):
        lobby = (ROOT / 'code/game/mob/new_player/new_player.dm').read_text()
        create = lobby.split('/mob/new_player/proc/create_character(', 1)[1].split('/mob/new_player/Move()', 1)[0]
        policy = ORIGINS.split('/proc/can_keep_spawn_appearance(', 1)[1].split('/mob/living/human/proc/randomize_birthplace_styles', 1)[0]
        self.assertIn('!persistence_round_active() || !!account_discord_id(C)', policy)
        verify = create.index('if (persistence_round_active() && !can_keep_spawn_appearance(client))')
        randomize = create.index('new_character.randomize_persistence_spawn_appearance(birthplace?.climate)', verify)
        self.assertLess(create.index('setup.copy_to(new_character)'), verify)
        self.assertLess(randomize, create.index('new_character.dna.ready_dna(new_character)'))
        self.assertLess(randomize, create.index('attach_fresh_character(new_character)'))
        styles = ORIGINS.split('/mob/living/human/proc/randomize_birthplace_styles(', 1)[1].split('/mob/living/human/proc/randomize_persistence_spawn_appearance(', 1)[0]
        self.assertIn('random_hair_style(gender, body_type)', styles)
        self.assertIn('random_facial_hair_style(gender, body_type)', styles)

    def test_keep_setup_requires_live_verification_before_and_after_prompt(self):
        choose = ORIGINS.split('/mob/living/human/proc/choose_origin(', 1)[1].split('/proc/can_keep_spawn_appearance(', 1)[0]
        gate = choose.index('if (O && chooser && client == chooser && chooser.mob == src && can_keep_spawn_appearance(chooser))')
        picker = choose.index('var/answer = pick_option', gate)
        recheck = choose.index('var/choice_valid = chooser && client == chooser && chooser.mob == src && chooser.prefs == setup && can_keep_spawn_appearance(chooser)', picker)
        keep = choose.index('keep_setup = (choice_valid && answer == "keep")', recheck)
        self.assertLess(choose.index('var/picked = pick_option'), gate)  # Choosing a people is not gated.
        self.assertIn('persistent ? list(keep, take) : list(take, keep)', choose[gate:picker])
        self.assertIn('(!persistent && setup_random) ? "take" : "keep"', choose[picker:keep])
        apply = 'apply_origin(O, land_display_name(birth_map), keep_setup, climate, refresh_body && !take_regional_name)'
        self.assertLess(keep, choose.index(apply))
        self.assertIn('take_regional_name = (choice_valid && answer == "take")', choose[keep:])
        self.assertIn('if (!keep_name && species && hascall(species, name_proc))', ORIGINS)

    def test_nomads_choices_validate_before_applying_race_and_language(self):
        branch = SPAWN.split('if (map && (map.is_fantrace))', 1)[1].split('else if (choices == "Biome Appropriate")', 1)[0]
        # Both the five lists and the typed skin tone yield to the client.
        prompts = list(re.finditer(r'(?:pick_nomad_spawn_option|player_input)\(', branch))
        guard = 'if (!nomad_spawn_selection_live(chooser, was_connected, birth_map))'
        self.assertEqual(len(prompts), 6)
        for match, next_match in zip(prompts, prompts[1:] + [None]):
            between = branch[match.end():next_match.start() if next_match else branch.index('apply_nomad_spawn_race(choice_race)')]
            self.assertIn(guard, between)
        self.assertIn('"num", null, FALSE)', branch)
        self.assertLess(branch.index('apply_nomad_spawn_race(choice_race)'), branch.index('add_language(sec_lang,TRUE)'))
        picker = SPAWN.split('/mob/living/human/proc/pick_nomad_spawn_option(', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (!client)\n\t\treturn WWinput(src, message, "Character Customization", "Randomize", choices)', picker)
        self.assertIn('return pick_option(src, message, "Character Customization", rows, "Randomize")', picker)

    def test_inuktitut_survives_the_hearing_capitalisation(self):
        earth = (ROOT / 'code/game/mob/language/earth.dm').read_text()
        self.assertIn('name = "Inuktitut"', earth)
        self.assertNotIn('name = "inuktitut"', earth)

    def test_south_america_has_andean_and_forest_peoples(self):
        named, lands = tables()
        south = named[lands['MAP_NOMADS_AMERICAS_SOUTH']]
        self.assertEqual(south['jungle'], 'tupi')
        self.assertEqual(south['default'], 'inca')
        self.assertEqual(set(south.values()), {'inca', 'tupi', 'caribs'})
        earth = (ROOT / 'code/game/mob/language/earth.dm').read_text(encoding='latin-1')
        written = (ROOT / 'code/modules/paperwork/written_languages.dm').read_text()
        keys = re.findall(r'^\s*key = "(\w+)"', earth, re.M)
        for language in ('quechua', 'tupi'):
            self.assertIn('/datum/language/%s\n' % language, earth)
            self.assertIn('"civ13:%s:v1" = /datum/language/%s' % (language, language), written)
            for gender in ('male', 'female'):
                # In code, not config/names: fixtures stage an exact pinned set of name files.
                row = re.search(r'^/proc/first_names_%s_%s_table\(\)\n\treturn list\((.+)\)$' % (gender, language), ORIGINS, re.M)
                names = dm_list(row.group(1))
                self.assertGreaterEqual(len(names), 20)
                self.assertTrue(all(n.isascii() and n.isalpha() for n in names), language)
        for key in ('qu', 'tp'):
            self.assertEqual(keys.count(key), 1, key)


class PeoplesAreNeverATarget(unittest.TestCase):
    """No game rule may read a character's people, and nobody can see it on sight."""

    # The only files allowed to read a character's people. Each one either
    # keeps the record (save, travel, admin, agents) or gives a birth default
    # (mother tongue, starting clothes). Adding a file here needs a reason
    # that is not a game rule: no stat, price, law, door, job or spawn check.
    READERS = {
        'code/game/mob/living/carbon/human/origins.dm',
        'code/game/mob/living/carbon/human/peoples.dm',
        'code/game/mob/living/carbon/human/peoples_split.dm',
        'code/game/mob/living/carbon/human/peoples_names.dm',
        'code/game/mob/living/carbon/human/peoples_blend.dm',
        'code/modules/admin/verbs/peoples_admin.dm',
        'code/game/mob/language/proficiency.dm',
        'code/modules/1713/jobs/spawn_outfits.dm',
        'code/modules/admin/verbs/origin_languages.dm',
        'code/modules/agent_control/agent_characters.dm',
        'code/modules/persistence/region_travel_tongues.dm',
        'code/modules/research_tree/death_legacy.dm',
    }
    READ = re.compile(r'\borigin_id\b|\bget_origin\(|\borigin_summary\(|\borigin_land\b|\bpeople_raised\b|\bpeople_welcomed\b|\braised_among\(')

    def test_only_record_keepers_read_a_people(self):
        readers = set()
        for path in (ROOT / 'code').rglob('*.dm'):
            for line in path.read_text(encoding='latin-1').splitlines():
                code = line.split('//')[0]
                if self.READ.search(code):
                    readers.add(path.relative_to(ROOT).as_posix())
                    break
        self.assertEqual(readers - self.READERS, set())

    def test_examine_never_names_a_people(self):
        examine = (ROOT / 'code/game/mob/living/carbon/human/examine.dm').read_text(encoding='latin-1')
        self.assertIsNone(re.search(r'\borigins?\b|\bpeoples?\b|origin_summary|get_origin', examine, re.I))


class AdminAndAgentTools(unittest.TestCase):
    ADMIN = (ROOT / 'code/modules/admin/verbs/origin_languages.dm').read_text()

    def test_admin_verbs_are_registered_and_guarded(self):
        registry = (ROOT / 'code/modules/admin/admin_verbs.dm').read_text(encoding='latin-1')
        dme = (ROOT / 'civ13.dme').read_text()
        self.assertIn('code\\modules\\admin\\verbs\\origin_languages.dm', dme)
        for verb in ('cmd_admin_check_languages', 'cmd_admin_set_origin', 'cmd_admin_set_language_score'):
            self.assertIn('/client/proc/%s,' % verb, registry)
            body = self.ADMIN[self.ADMIN.index('/client/proc/%s(' % verb):]
            body = body[:body.index('\n/client', 1)] if '\n/client' in body[1:] else body
            self.assertIn('if (!check_rights(R_ADMIN))\n\t\treturn', body)
        for verb in ('cmd_admin_set_origin', 'cmd_admin_set_language_score'):
            body = self.ADMIN[self.ADMIN.index('/client/proc/%s(' % verb):]
            self.assertIn('log_admin(', body)

    def test_a_score_change_never_leaves_a_character_mute(self):
        body = self.ADMIN[self.ADMIN.index('/mob/living/human/proc/admin_set_language_score'):self.ADMIN.index('/client/proc/cmd_admin_check_languages')]
        self.assertLess(body.index('if (!others)\n\t\t\t\treturn FALSE'), body.index('remove_language(L.name)'))
        self.assertIn('score = max(0, min(100, round(score)))', body)
        self.assertIn('if (!default_language || !knows_language(default_language))', body)

    def test_set_origin_keeps_name_and_looks(self):
        body = self.ADMIN[self.ADMIN.index('/mob/living/human/proc/admin_set_origin'):self.ADMIN.index('/mob/living/human/proc/admin_set_language_score')]
        self.assertNotIn('update_character_appearance', body)
        self.assertNotIn('real_name', body)
        self.assertIn('origin_id = O.id', body)

    def test_agents_can_ask_for_a_people_and_read_their_languages(self):
        chars = (ROOT / 'code/modules/agent_control/agent_characters.dm').read_text(encoding='latin-1')
        spawn = chars[chars.index('/datum/agent_control/proc/act_character_spawn'):chars.index('/datum/agent_control/proc/act_character_list')]
        self.assertLess(spawn.index('agent_fail("bad_origin"'), spawn.index('M = new path(T)'))
        self.assertIn('born.origin_wish = origin_wish', spawn)
        self.assertIn('out["languages"] = H.language_rows()', chars)
        choose = ORIGINS[ORIGINS.index('/mob/living/human/proc/choose_origin'):ORIGINS.index('/mob/living/human/proc/apply_origin')]
        # Only a people of this land, and the wish is used once.
        self.assertIn('if (wished && (wished.name in peoples))', choose)
        self.assertIn('var/list/peoples = community.len ? community_people_choices(community) : land_peoples(birth_map.ID)', choose)
        self.assertIn('/mob/living/human/var/tmp/origin_wish', ORIGINS)
        catalog = (ROOT / 'tools/agent-control/catalog.py').read_text()
        self.assertIn('"origin": {"type": "string"', catalog)


if __name__ == '__main__':
    unittest.main()

"""Admin-only atlas section: listed types stay out of every public atlas output.

Source contracts only; no compiler or DM runtime is started.
"""
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))

from atlas.admin_only import (SOURCE, admin_only_types, check_magic, check_public, covers,  # noqa: E402
                              hidden_reactions, hidden_reagent_ids, leaks, without_mentions)


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class AdminOnlyAtlasTests(unittest.TestCase):
    def setUp(self):
        self.hidden = admin_only_types({SOURCE: read(SOURCE)})

    def test_list_is_deliberate_and_noted(self):
        self.assertIn('/obj/item/weapon/book/divine', self.hidden)
        for path, note in self.hidden.items():
            self.assertTrue(note.strip(), path + ' needs a staff note')
        self.assertIn('#include "code\\game\\mob\\crafting_atlas_admin.dm"', read('civ13.dme'))

    def magic_files(self):
        return {str(path.relative_to(ROOT)).replace('\\', '/'): path.read_text(encoding='utf-8', errors='replace')
                for path in sorted((ROOT / 'code/modules/magic').glob('*.dm'))}

    def test_shipped_game_atlas_mentions_no_listed_type(self):
        text = read('UI/crafting-atlas.json')
        self.assertEqual(leaks(self.hidden, text), [])
        files = self.magic_files()
        # Magic is not on Nomads: no magic thing, reagent or Wizard Boy reaction is public.
        check_magic(files, text, 'the shipped game atlas')
        ids = hidden_reagent_ids(files, self.hidden)
        self.assertIn('toad_mixture', ids)
        check_public(self.hidden, text, 'the shipped game atlas', ids)
        self.assertEqual(len(hidden_reactions(files, self.hidden)), 8)
        self.assertNotIn('code/modules/magic/', text)
        catalog = json.loads(text)
        for key, entry in catalog['resources'].items():
            self.assertFalse(covers(self.hidden, key) or covers(self.hidden, entry.get('type') or ''), key)

    def test_leak_check_covers_subtypes_but_not_name_prefixes(self):
        hidden = {'/obj/item/weapon/book/divine': 'note'}
        self.assertEqual(leaks(hidden, '"/obj/item/weapon/book/divine/copy"'), ['/obj/item/weapon/book/divine'])
        self.assertEqual(leaks(hidden, '"/obj/item/weapon/book/divine"'), ['/obj/item/weapon/book/divine'])
        self.assertEqual(leaks(hidden, '"/obj/item/weapon/book/divinely_bound"'), [])
        with self.assertRaises(SystemExit):
            check_public(hidden, '{"id":"/obj/item/weapon/book/divine"}', 'a test output')

    def test_spawn_sites_of_listed_types_leave_the_public_site_index(self):
        hidden = {'/obj/item/cursedtreasure': 'note'}
        rows = [dict(text='var/obj/item/cursedtreasure/T = new/obj/item/cursedtreasure(loc)'),
                dict(text='new/obj/item/cursedtreasure_map(loc)'), dict(text='new/obj/item/stack/money(loc)'),
                dict(text='reagents.add_reagent("toad_mixture", 5)')]
        self.assertEqual(without_mentions(hidden, rows, ['toad_mixture']), rows[1:3])
        self.assertEqual(without_mentions(hidden, [dict(file='code/modules/magic/magic_jobs.dm', text='new /obj/item/clothing/shoes/laceup(H)')]), [])
        text = read('scripts/build-crafting-atlas.py')
        self.assertIn("data['issues']=without_mentions(admin_only,data['issues'],admin_reagents)", text)
        self.assertIn("data['sources']={k:(without_mentions(admin_only,v,admin_reagents) if isinstance(v,list) else v) for k,v in data['sources'].items()}", text)
        self.assertLess(text.index("data['production_sites']=without_mentions(admin_only,data['production_sites'],admin_reagents)"),
                        text.index("check_admin_only(json.dumps(data),'the published web atlas')"))

    def test_unlisted_magic_type_fails_the_build(self):
        files = {'code/modules/magic/x.dm': '/obj/item/new_charm\n\tname = "charm"\n'}
        with self.assertRaises(SystemExit):
            check_magic(files, '{"/obj/item/new_charm":{}}', 'a test output')
        check_magic(files, '{"/obj/item/new_charmed_rock":{}}', 'a test output')
        brew = {'code/modules/magic/y.dm': '/datum/reagent/moon_brew\n\tname = "Moon Brew"\n\tid = "moon_brew"\n'}
        with self.assertRaises(SystemExit):
            check_magic(brew, '{"moon_brew":{"name":"moon brew"}}', 'a test output')
        check_magic(brew, '{"moon_brewery":{}}', 'a test output')
        with self.assertRaises(SystemExit):
            check_public({'/datum/reagent/x': ''}, '{"id":"secret_brew"}', 'a test output', ['secret_brew'])

    def test_unreadable_or_missing_list_fails_the_build(self):
        with self.assertRaises(SystemExit):
            admin_only_types({})
        with self.assertRaises(SystemExit):
            admin_only_types({SOURCE: 'var/global/list/crafting_atlas_admin_only = crafting_atlas_admin_only_table()\n/proc/crafting_atlas_admin_only_table()\n\treturn list(\n\t/obj/item/x)\n'})

    def test_builder_checks_both_public_outputs_before_writing(self):
        text = read('scripts/build-crafting-atlas.py')
        self.assertIn("if not covers(admin_only,k)", text)
        self.assertIn("records=[r for r in records if (r['file'],r['line']) not in admin_reactions]\nrecords=consolidate_variants(records)", text)
        for where in ("'the game atlas'", "'the published web atlas'"):
            self.assertIn(where, text)
        # Each check runs before the file it guards is written.
        self.assertIn("check_public(admin_only,text,where,admin_reagents)\n    check_magic(files,text,where)", text)
        self.assertLess(text.index("check_admin_only(game_text,'the game atlas')\n    if options.game_catalog:"),
                        text.index('Generated '))
        self.assertLess(text.index("check_admin_only(json.dumps(data),'the published web atlas')"),
                        text.index("(OUT/'crafting-data.json').write_text"))

    def test_game_shows_the_section_to_admins_only(self):
        admin = read(SOURCE)
        self.assertRegex(admin, r'/proc/crafting_atlas_admin_reader\(mob/viewer\)\n\treturn viewer && viewer\.client && check_rights\(R_ADMIN, FALSE, viewer\)')
        self.assertRegex(admin, r'crafting_atlas_admin_type\(mob/viewer, resource_id\)\n\tif \(!istext\(resource_id\) \|\| !crafting_atlas_admin_reader\(viewer\)\)\n\t\treturn null')
        self.assertIn('if (!crafting_atlas_admin_reader(viewer))\n\t\treturn rows', admin)
        # An entry covers its subtypes; the nearest listed ancestor's note applies.
        self.assertIn('if (!typepath || !crafting_atlas_admin_root(typepath))\n\t\treturn null', admin)
        self.assertIn('for (var/typepath in typesof(listed))', admin)
        tgui = read('code/game/mob/crafting_atlas_tgui.dm')
        self.assertIn('if (crafting_atlas_admin_reader(viewer))\n\t\tdata["admin_entries"] = admin_entries(reference, viewer, words)', tgui)
        self.assertIn('reference.resource_exists(resource_id) || crafting_atlas_admin_type(viewer, resource_id)', tgui)
        self.assertIn('if (admin_type)\n\t\t\treturn admin_resource_model(viewer, data, admin_type)', tgui)
        # The legacy HTML renderer and plain Topic links never admit listed types.
        legacy = read('code/game/mob/crafting_atlas.dm')
        self.assertNotIn('admin', legacy.lower())


if __name__ == '__main__':
    unittest.main()

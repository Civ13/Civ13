"""Design checks and part descriptions (code/modules/craft/design_checks.dm,
code/modules/naval/draught_checks.dm, draught_part_help.dm): every part a
vehicle editor offers is described, and every check names a kind. Stdlib only.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
NAVAL = ROOT / 'code/modules/naval'
SHIP = (NAVAL / 'ship_draught.dm').read_text(encoding='utf-8')
SUB = (NAVAL / 'sub_draught.dm').read_text(encoding='utf-8')
HELP = (NAVAL / 'draught_part_help.dm').read_text(encoding='utf-8')
CRAFT = ROOT / 'code/modules/craft'
CAR = (CRAFT / 'vehicle_draught.dm').read_text(encoding='utf-8')
CAR_HELP = (CRAFT / 'vehicle_draught_checks.dm').read_text(encoding='utf-8')
AIR = (NAVAL / 'air_draught.dm').read_text(encoding='utf-8')
AIR_HELP = (NAVAL / 'air_draught_checks.dm').read_text(encoding='utf-8')
SPACE = ROOT / 'code/modules/space'
STATION = (SPACE / 'station_plan.dm').read_text(encoding='utf-8')
STATION_HELP = (SPACE / 'station_plan_checks.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8', errors='replace')


def table_keys(source, name):
    block = source.split('/proc/%s()\n\tvar/static/list/table\n\tif (!table)\n\t\ttable = list(' % name if '/proc/%s()\n' % name in source else ('/proc/%s_table()\n\treturn list(' % name if '/proc/%s_table()\n' % name in source else 'var/global/list/%s = list(' % name), 1)[1].split('\n)\n', 1)[0]
    return re.findall(r'^\t"(\w+)" = ', block, re.M)


def book(kind, source=None):
    block = (source or HELP).split('/datum/design_part_book/%s/entries()' % kind, 1)[1]
    block = block.split('\n\t)\n', 1)[0]
    rows = {}
    for key, what, use, how in re.findall(r'^\t\t"(\w+)" = list\("what" = "([^"]+)", "use" = "([^"]+)", "how" = "([^"]+)"\)', block, re.M):
        rows[key] = (what, use, how)
    return rows


class PartDescriptions(unittest.TestCase):
    def test_design_sheet_actions_use_guarded_picker(self):
        source = SHIP
        pick = source.split('/obj/item/ship_draught/proc/draught_pick_action(', 1)[1].split('\n/', 1)[0]
        self.assertIn('findtext(summary, "<br>")', pick)
        self.assertIn('copytext(summary, 1, report_start)', pick)
        self.assertIn('strip_html_properly(heading)', pick)
        self.assertIn('picker_option("Read plan summary", "")', pick)
        self.assertIn('picker_option(label, "", rows.len ? null : src)', pick)
        before, after = pick.split('pick_option(H, plain_summary, name, rows)', 1)
        self.assertIn('var/expected_code = draught_code', before)
        self.assertIn('var/datum/admission = persistence_admission_identity', before)
        for guard in ('QDELETED(src)', '!in_reach(H)', 'H.client != connection',
                      'connection.mob != H', 'draught_code != expected_code',
                      'persistence_admission_changed(admission)'):
            self.assertIn(guard, after)
        self.assertLess(after.index('persistence_admission_changed(admission)'), after.index('to_chat(H, summary)'))
        source = (SPACE / 'spacecraft_plan.dm').read_text(encoding='utf-8')
        menu = source.split('/obj/item/ship_draught/proc/spacecraft_sheet_menu(', 1)[1].split('\n/', 1)[0]
        for action in ('draught_pick_action(H, D.summary_text()', 'open_spacecraft_designer(H)',
                       'draught_export(H, D.name)', 'draught_import(H)'):
            self.assertIn(action, menu)

    def test_every_ship_part_is_described(self):
        rows = book('ship')
        wanted = table_keys(SHIP, 'ship_draught_floors') + table_keys(SHIP, 'ship_draught_pieces') + ['u', 'x']
        self.assertGreaterEqual(len(wanted), 24)
        for key in wanted:
            with self.subTest(part=key):
                self.assertIn(key, rows)

    def test_every_submarine_part_is_described(self):
        rows = book('sub')
        wanted = table_keys(SUB, 'sub_draught_frames') + table_keys(SUB, 'sub_draught_fittings') + ['wb', 'wd', 'wn']
        for key in wanted:
            with self.subTest(part=key):
                self.assertIn(key, rows)

    def test_every_vehicle_sheet_part_is_described(self):
        rows = book('vehicle_sheet', CAR_HELP)
        wanted = ['x']
        for table in ('vehicle_draught_axes', 'vehicle_draught_frames', 'vehicle_draught_movers', 'vehicle_draught_parts', 'vehicle_draught_engines'):
            wanted += table_keys(CAR, table)
        self.assertGreaterEqual(len(wanted), 29)
        for key in wanted:
            with self.subTest(part=key):
                self.assertIn(key, rows)

    def test_every_airship_sheet_part_is_described(self):
        rows = book('air_sheet', AIR_HELP)
        wanted = ['x'] + table_keys(CAR, 'vehicle_draught_engines')
        for table in ('air_draught_decks', 'air_draught_cells', 'air_draught_parts'):
            block = AIR.split('/proc/%s()' % table, 1)[1].split('\treturn table', 1)[0]
            wanted += re.findall(r'^\t\t"(\w+)" = list\(', block, re.M)
        self.assertGreaterEqual(len(wanted), 23)
        for key in wanted:
            with self.subTest(part=key):
                self.assertIn(key, rows)

    def test_every_station_plan_part_is_described(self):
        rows = book('station_plan', STATION_HELP)
        block = STATION.split('/proc/station_plan_pieces()', 1)[1].split('\treturn table', 1)[0]
        wanted = ['x'] + re.findall(r'^\t\t"(\w+)" = list\(', block, re.M)
        self.assertGreaterEqual(len(wanted), 9)
        for key in wanted:
            with self.subTest(part=key):
                self.assertIn(key, rows)

    def test_every_seabase_plan_part_is_described(self):
        seabase = (SPACE / 'seabase_plan.dm').read_text(encoding='utf-8')
        seabase_help = (SPACE / 'seabase_plan_checks.dm').read_text(encoding='utf-8')
        rows = book('seabase_plan', seabase_help)
        block = seabase.split('/proc/seabase_plan_pieces()', 1)[1].split('\treturn table', 1)[0]
        wanted = ['x'] + re.findall(r'^\t\t"(\w+)" = list\(', block, re.M)
        self.assertGreaterEqual(len(wanted), 8)
        for key in wanted:
            with self.subTest(part=key):
                self.assertIn(key, rows)

    def test_descriptions_are_sentences_without_em_dashes(self):
        seabase_help = (SPACE / 'seabase_plan_checks.dm').read_text(encoding='utf-8')
        sources = {'vehicle_sheet': CAR_HELP, 'air_sheet': AIR_HELP, 'station_plan': STATION_HELP, 'seabase_plan': seabase_help}
        for kind in ('ship', 'sub', 'vehicle_sheet', 'air_sheet', 'station_plan', 'seabase_plan'):
            for key, texts in book(kind, sources.get(kind)).items():
                for text in texts:
                    with self.subTest(kind=kind, part=key):
                        self.assertNotIn('—', text)
                        self.assertTrue(text.endswith('.'), text)


class VehicleDesignerPictures(unittest.TestCase):
    def test_every_picture_exists_and_keys_are_case_safe(self):
        source = (CRAFT / 'vehicle_designer.dm').read_text(encoding='utf-8')
        block = source.split('var/global/list/vehicle_designer_sprites = vehicle_designer_sprites_table()\n/proc/vehicle_designer_sprites_table()\n\treturn list(', 1)[1].split('\n)', 1)[0]
        pairs = re.findall(r'"(\w+)" = \'([^\']+)\'', block)
        self.assertEqual(len(pairs), 23)
        self.assertEqual(len({k.lower() for k, _ in pairs}), len(pairs))
        for key, path in pairs:
            with self.subTest(picture=key):
                self.assertTrue((ROOT / path).is_file(), path)


class StationDesigner(unittest.TestCase):
    """The station designer window (code/modules/space/station_designer.dm)."""
    SOURCE = (SPACE / 'station_designer.dm').read_text(encoding='utf-8')

    def pictures(self):
        block = self.SOURCE.split('/proc/station_designer_sprites()', 1)[1].split('\treturn table', 1)[0]
        return re.findall(r'"(\w+)" = \'(icons/station_designer/(\w+)\.png)\'', block)

    def test_every_module_has_a_picture_cut_by_the_script(self):
        # scripts/build_station_designer_icons.py cuts them from the game's DMIs.
        pairs = self.pictures()
        names = [name for name, _path, _stem in pairs]
        self.assertEqual(len({name.lower() for name in names}), len(names))
        for name, path, stem in pairs:
            with self.subTest(picture=name):
                self.assertEqual(name, stem)
                data = (ROOT / path).read_bytes()
                self.assertEqual(data[:8], b'\x89PNG\r\n\x1a\n')
                self.assertEqual(data[16:24], b'\x00\x00\x00\x20\x00\x00\x00\x20')
        block = STATION.split('/proc/station_plan_pieces()', 1)[1].split('\treturn table', 1)[0]
        for key in re.findall(r'^\t\t"(\w)" = list\(', block, re.M):
            self.assertIn('mod_' + key, names)
        for name in ('hull', 'floor', 'hatch', 'keel_truss', 'keel_wing', 'keel_thruster'):
            self.assertIn(name, names)
        on_disk = sorted(path.stem for path in (ROOT / 'icons/station_designer').glob('*.png'))
        self.assertEqual(on_disk, sorted(names))
        script = (ROOT / 'scripts/build_station_designer_icons.py').read_text(encoding='utf-8')
        self.assertEqual(sorted(re.findall(r"^    '(\w+)': \{'layers'", script, re.M)), sorted(names))

    def test_the_window_replaces_the_stopgap_and_is_built(self):
        self.assertIn('#include "code\\modules\\space\\station_designer.dm"', DME)
        self.assertEqual(STATION.count('proc/open_station_designer'), 0)
        self.assertEqual(self.SOURCE.count('/obj/item/ship_draught/proc/open_station_designer(mob/living/human/H)'), 1)
        # No global initialiser: the world's global init proc is full.
        self.assertNotRegex(self.SOURCE, r'var/global/')

    def test_the_page_is_one_raw_string_with_one_block_of_data(self):
        shared = self.SOURCE.split('/proc/habitat_designer_page(', 1)[1].split('\n\n// Plain ES5', 1)[0]
        self.assertEqual(shared.count('@@DATA@@'), 1)
        page = self.SOURCE.split('/proc/station_designer_page()', 1)[1]
        self.assertIn('habitat_designer_page("Station plan"', page)
        self.assertEqual(page.count('@@DATA@@'), 0)
        self.assertEqual(len(re.findall(r'@\{"', self.SOURCE)), len(re.findall(r'"\}', self.SOURCE)))
        self.assertNotIn('\u2014', self.SOURCE)
        for name in ('stationPlan', 'stationStatus'):
            self.assertIn('function %s(' % name, page)
            self.assertIn('_DESIGNER_WINDOW, "%s"' % name, self.SOURCE)
        self.assertIn('habitat_designer_send_sprites(H, station_designer_sprites())', self.SOURCE)
        self.assertIn('"PREFIX" = "stad_"', self.SOURCE)

    def test_the_window_draws_each_docking_airlocks_berth(self):
        # The server sends the berths that lie on the grid; the window draws them.
        berths = self.SOURCE.split('/proc/station_designer_berths(', 1)[1].split('\n/proc/', 1)[0]
        self.assertIn('D.berth_slots()', berths)
        self.assertIn('D.in_grid(col, row)', berths)
        self.assertIn('"berths" = station_designer_berths(D)', self.SOURCE)
        page = self.SOURCE.split('/proc/station_designer_page()', 1)[1]
        for needed in ('A.berths', "P:'a docking port'", 'leave this slot empty for rockets', 'at least one docking airlock'):
            self.assertIn(needed, page)

    def test_what_the_window_sends_is_checked(self):
        topic = self.SOURCE.split('/datum/station_designer/Topic(', 1)[1].split('\n/proc/', 1)[0]
        for needed in ('H != drawer', 'station_designers()[H] != src', 'ship_designer_can_draw(H, sheet)', 'length(code) > DESIGN_CODE_STATION_MAX', 'station_plan_from_code(code)', 'station_plan_clean_name(href_list["name"])', 'sheet.take_station(D)', 'sheet.on_saved(H)'):
            self.assertIn(needed, topic)
        self.assertLess(topic.index('station_plan_from_code(code)'), topic.index('sheet.take_station(D)'))


class SeabaseDesigner(unittest.TestCase):
    """The underwater base designer window (code/modules/space/seabase_designer.dm)."""
    SOURCE = (SPACE / 'seabase_designer.dm').read_text(encoding='utf-8')
    PLAN = (SPACE / 'seabase_plan.dm').read_text(encoding='utf-8')

    def pictures(self):
        block = self.SOURCE.split('/proc/seabase_designer_sprites()', 1)[1].split('\treturn table', 1)[0]
        return re.findall(r'"(\w+)" = \'(icons/(\w+)_designer/(\w+)\.png)\'', block)

    def test_every_module_has_a_picture(self):
        # Shared modules use the station designer's pictures; the base's own
        # are cut by scripts/build_seabase_designer_icons.py.
        pairs = self.pictures()
        names = [name for name, _path, _folder, _stem in pairs]
        self.assertEqual(len({name.lower() for name in names}), len(names))
        own = []
        for name, path, folder, stem in pairs:
            with self.subTest(picture=name):
                self.assertEqual(name, stem)
                self.assertIn(folder, ('station', 'seabase'))
                data = (ROOT / path).read_bytes()
                self.assertEqual(data[:8], b'\x89PNG\r\n\x1a\n')
                self.assertEqual(data[16:24], b'\x00\x00\x00\x20\x00\x00\x00\x20')
                if folder == 'seabase':
                    own.append(name)
        block = self.PLAN.split('/proc/seabase_plan_pieces()', 1)[1].split('\treturn table', 1)[0]
        keys = re.findall(r'^\t\t"(\w)" = list\(', block, re.M)
        self.assertEqual(len(keys), 7)
        for key in keys:
            self.assertIn('mod_' + key, names)
        for name in ('hull', 'floor', 'hatch'):
            self.assertIn(name, names)
        on_disk = sorted(path.stem for path in (ROOT / 'icons/seabase_designer').glob('*.png'))
        self.assertEqual(on_disk, sorted(own))
        script = (ROOT / 'scripts/build_seabase_designer_icons.py').read_text(encoding='utf-8')
        self.assertEqual(sorted(re.findall(r"^    '(\w+)': \{'layers'", script, re.M)), sorted(own))

    def test_the_window_replaces_the_stopgap_and_is_built(self):
        self.assertIn('#include "code\\modules\\space\\seabase_designer.dm"', DME)
        self.assertEqual(self.PLAN.count('proc/open_seabase_designer'), 0)
        self.assertEqual(self.SOURCE.count('/obj/item/ship_draught/proc/open_seabase_designer(mob/living/human/H)'), 1)
        opener = self.SOURCE.split('/obj/item/ship_draught/proc/open_seabase_designer(', 1)[1].split('\n/proc/', 1)[0]
        for needed in ('ship_designer_can_draw(H, src)', 'draught_code && !seabase_plan_kind()', 'The sheet already holds another drawing.'):
            self.assertIn(needed, opener)
        # No global initialiser: the world's global init proc is full.
        self.assertNotRegex(self.SOURCE, r'var/global/')
        for define in re.findall(r'^#define (\w+)', self.SOURCE, re.M):
            self.assertIn('#undef %s\n' % define, self.SOURCE)

    def test_the_page_is_one_raw_string_with_one_block_of_data(self):
        page = self.SOURCE.split('/proc/seabase_designer_page()', 1)[1]
        self.assertIn('habitat_designer_page("Base plan"', page)
        self.assertEqual(len(re.findall(r'@\{"', page)), len(re.findall(r'"\}', page)))
        self.assertNotIn('—', self.SOURCE)
        for name in ('seabasePlan', 'seabaseStatus'):
            self.assertIn('function %s(' % name, page)
            self.assertIn('_DESIGNER_WINDOW, "%s"' % name, self.SOURCE)
        # In-game shares the station designer sprite cache; Discord Activity keeps sead_.
        self.assertIn('habitat_designer_send_sprites(H, seabase_designer_sprites())', self.SOURCE)
        self.assertIn('"PREFIX" = A ? "stad_" : "sead_"', self.SOURCE)

    def test_the_window_picks_the_hull_rating_and_marks_outer_hatches(self):
        data = self.SOURCE.split('/proc/seabase_designer_data(', 1)[1].split('\n/proc/', 1)[0]
        self.assertIn('for (var/zone = SEA_ZONE_SHELF, zone <= SEA_ZONE_ABYSS, zone++)', data)
        self.assertIn('sea_zone_name(zone)', data)
        locks = self.SOURCE.split('/proc/seabase_designer_locks(', 1)[1].split('\n/proc/', 1)[0]
        self.assertIn('D.outer_dir(at)', locks)
        self.assertIn('"locks" = seabase_designer_locks(D)', self.SOURCE)
        self.assertIn('"rating" = D.hull_rating', self.SOURCE)
        page = self.SOURCE.split('/proc/seabase_designer_page()', 1)[1]
        for needed in ("'C13SEABASE/1/'+nm+'/'+RATING+'/'", 'A.locks', 'function rate(z)', 'hull rating', "M:'a well to the sea'"):
            self.assertIn(needed, page)

    def test_what_the_window_sends_is_checked(self):
        topic = self.SOURCE.split('/datum/seabase_designer/Topic(', 1)[1].split('\n/proc/', 1)[0]
        for needed in ('H != drawer', 'seabase_designers()[H] != src', 'ship_designer_can_draw(H, sheet)', 'length(code) > DESIGN_CODE_SEABASE_MAX', 'seabase_plan_from_code(code)', 'seabase_plan_clean_name(href_list["name"])', 'sheet.take_seabase(D)', 'sheet.on_saved(H)', 'sheet.draught_code && !sheet.seabase_plan_kind()'):
            self.assertIn(needed, topic)
        self.assertLess(topic.index('seabase_plan_from_code(code)'), topic.index('sheet.take_seabase(D)'))


class SpacecraftDesigner(unittest.TestCase):
    """The spacecraft designer window (code/modules/space/spacecraft_designer.dm)."""
    SOURCE = (SPACE / 'spacecraft_designer.dm').read_text(encoding='utf-8')
    PLAN = (SPACE / 'spacecraft_plan.dm').read_text(encoding='utf-8')
    PLAN_HELP = (SPACE / 'spacecraft_plan_checks.dm').read_text(encoding='utf-8')

    def pictures(self):
        block = self.SOURCE.split('/proc/spacecraft_designer_sprites()', 1)[1].split('\treturn table', 1)[0]
        return re.findall(r'"(\w+)" = \'(icons/(\w+)_designer/(\w+)\.png)\'', block)

    def keys(self):
        block = self.PLAN.split('/proc/spacecraft_plan_pieces()', 1)[1].split('\treturn table', 1)[0]
        return re.findall(r'^\t\t"(\w)" = list\(', block, re.M)

    def test_every_module_has_a_picture(self):
        # Shared modules use the station designer's pictures; the bridge's own
        # is cut by scripts/build_spacecraft_designer_icons.py.
        pairs = self.pictures()
        names = [name for name, _path, _folder, _stem in pairs]
        self.assertEqual(len({name.lower() for name in names}), len(names))
        own = []
        for name, path, folder, stem in pairs:
            with self.subTest(picture=name):
                self.assertEqual(name, stem)
                self.assertIn(folder, ('station', 'spacecraft'))
                data = (ROOT / path).read_bytes()
                self.assertEqual(data[:8], b'\x89PNG\r\n\x1a\n')
                self.assertEqual(data[16:24], b'\x00\x00\x00\x20\x00\x00\x00\x20')
                if folder == 'spacecraft':
                    own.append(name)
        keys = self.keys()
        self.assertEqual(keys, ['H', 'Q', 'G', 'W', 'S', 'N', 'A'])
        for key in keys:
            self.assertIn('mod_' + key, names)
        for name in ('hull', 'floor', 'hatch'):
            self.assertIn(name, names)
        self.assertEqual(own, ['mod_H'])
        on_disk = sorted(path.stem for path in (ROOT / 'icons/spacecraft_designer').glob('*.png'))
        self.assertEqual(on_disk, sorted(own))
        script = (ROOT / 'scripts/build_spacecraft_designer_icons.py').read_text(encoding='utf-8')
        self.assertEqual(sorted(re.findall(r"^    '(\w+)': \{'layers'", script, re.M)), sorted(own))

    def test_every_module_is_described_and_named_in_the_palette(self):
        rows = book('spacecraft_plan', self.PLAN_HELP)
        page = self.SOURCE.split('/proc/spacecraft_designer_page()', 1)[1]
        has = page.split('var HAS={', 1)[1].split('};', 1)[0]
        for key in self.keys():
            with self.subTest(key=key):
                self.assertIn(key, rows)
                self.assertRegex(has, r"\b%s:'[^']+'" % key)
        self.assertIn('x', rows)
        self.assertIn('"HELP" = design_part_help_for("spacecraft_plan")', self.SOURCE)

    def test_the_window_replaces_the_stopgap_and_is_built(self):
        self.assertIn('#include "code\\modules\\space\\spacecraft_designer.dm"', DME)
        self.assertEqual(self.PLAN.count('proc/open_spacecraft_designer'), 0)
        self.assertEqual(self.SOURCE.count('/obj/item/ship_draught/proc/open_spacecraft_designer(mob/living/human/H)'), 1)
        opener = self.SOURCE.split('/obj/item/ship_draught/proc/open_spacecraft_designer(', 1)[1].split('\n/proc/', 1)[0]
        for needed in ('ship_designer_can_draw(H, src)', 'draught_code && !spacecraft_plan_kind()', 'The sheet already holds another drawing.', 'spacecraft_plan_examples()'):
            self.assertIn(needed, opener)
        self.assertNotIn('summary_text()', self.SOURCE)
        self.assertIn('#define SPACECRAFT_DESIGNER_WINDOW "spacecraft_designer"', self.SOURCE)
        kinds = (NAVAL / 'draught_kinds.dm').read_text(encoding='utf-8')
        self.assertIn('"open" = "open_spacecraft_designer", "window" = "spacecraft_designer"', kinds)
        # No global initialiser: the world's global init proc is full.
        self.assertNotRegex(self.SOURCE, r'var/global/')
        self.assertIn('/proc/spacecraft_designers()\n\tvar/static/list/open\n', self.SOURCE)
        for define in re.findall(r'^#define (\w+)', self.SOURCE, re.M):
            self.assertIn('#undef %s\n' % define, self.SOURCE)

    def test_the_page_is_one_raw_string_with_one_block_of_data(self):
        page = self.SOURCE.split('/proc/spacecraft_designer_page()', 1)[1]
        self.assertIn('habitat_designer_page("Spacecraft plan"', page)
        self.assertEqual(len(re.findall(r'@\{"', page)), len(re.findall(r'"\}', page)))
        self.assertNotIn('—', self.SOURCE)
        for name in ('craftPlan', 'craftStatus'):
            self.assertIn('function %s(' % name, page)
            self.assertIn('_DESIGNER_WINDOW, "%s"' % name, self.SOURCE)
        # In-game shares the station designer sprite cache; Discord Activity keeps crad_.
        self.assertIn('habitat_designer_send_sprites(H, spacecraft_designer_sprites())', self.SOURCE)
        self.assertIn('"PREFIX" = A ? "stad_" : "crad_"', self.SOURCE)

    def test_the_window_shows_decks_shafts_and_outer_hatches(self):
        data = self.SOURCE.split('/proc/spacecraft_designer_data(', 1)[1].split('\n/proc/', 1)[0]
        for needed in ('"SIDE" = SPACECRAFT_PLAN_SIDE', '"DECKS" = SPACECRAFT_MAX_DECKS', '"MAX" = SPACECRAFT_MAX_TOTAL_MODULES', '"DECKMAX" = SPACECRAFT_MAX_MODULES'):
            self.assertIn(needed, data)
        # The server reckons each airlock's outer hatch; the window only draws it.
        locks = self.SOURCE.split('/proc/spacecraft_designer_locks(', 1)[1].split('\n/proc/', 1)[0]
        self.assertIn('D.outer_dir(at)', locks)
        self.assertIn('spacecraft_plan_where(at)', locks)
        answer = self.SOURCE.split('/proc/spacecraft_designer_answer(', 1)[1].split('\n/proc/', 1)[0]
        for needed in ('"locks" = spacecraft_designer_locks(D)', '"decks" = length(D.used_decks())', '"bunks" = D.bunks()', '"steel" = D.steel()', '"kits" = D.kits_text()', '"bridge" = D.bridge_deck()', '"checks" = R.data()', 'D.check_design()'):
            self.assertIn(needed, answer)
        page = self.SOURCE.split('/proc/spacecraft_designer_page()', 1)[1]
        for needed in ("'C13CRAFT/1/'+nm+'/'", "t.push(d+','+c+','+r+','+k)", 'A.locks', 'function deck(d)', 'function decks()', 'function shaft(d,c,r)',
                       'no shaft', 'node below', 'node above', '<i>bridge</i>', 'Her helm builds her to plan from', 'steel for kits',
                       "' on deck '+d", 'if(+p[0]!=DECK)continue;'):
            self.assertIn(needed, page)

    def test_what_the_window_sends_is_checked(self):
        topic = self.SOURCE.split('/datum/spacecraft_designer/Topic(', 1)[1].split('\n/proc/', 1)[0]
        for needed in ('H != drawer', 'spacecraft_designers()[H] != src', 'ship_designer_can_draw(H, sheet)', 'length(code) > DESIGN_CODE_CRAFT_MAX', 'spacecraft_plan_from_code(code)', 'spacecraft_plan_clean_name(href_list["name"])', 'sheet.take_spacecraft(D)', 'sheet.on_saved(H)', 'sheet.draught_code && !sheet.spacecraft_plan_kind()',
                       'world.time < last_preview + SPACECRAFT_DESIGNER_PREVIEW_GAP', 'sheet.draught_import_in_window(H, SPACECRAFT_DESIGNER_WINDOW)', 'sheet.draught_export(H, D.name)'):
            self.assertIn(needed, topic)
        self.assertLess(topic.index('spacecraft_plan_from_code(code)'), topic.index('sheet.take_spacecraft(D)'))


class PlannerBugfixesAndConsolidation(unittest.TestCase):
    """Phase 0 bugfixes and Phase 1 transport/session/space consolidation."""

    def test_examine_and_attack_self_dispatch_via_draught_kind_row(self):
        examine = SHIP.split('/obj/item/ship_draught/examine(', 1)[1].split('\n/', 1)[0]
        attack = SHIP.split('/obj/item/ship_draught/attack_self(', 1)[1].split('\n/', 1)[0]
        self.assertIn('draught_kind_row()', examine)
        self.assertIn('draught_kind_row()', attack)
        # No hardcoded per-kind if-chains in examine() or attack_self(): CRAFT and SEABASE
        # are automatically supported via draught_kinds_list().
        self.assertNotIn('station_plan()', examine)
        self.assertNotIn('spacecraft_plan()', examine)
        self.assertNotIn('seabase_plan()', examine)
        kinds = (NAVAL / 'draught_kinds.dm').read_text(encoding='utf-8')
        for kind in ('CRAFT', 'SEABASE', 'STATION', 'HOUSE', 'TRAIN', 'AIR', 'CAR'):
            self.assertRegex(kinds, r'"%s" = list\(.*"menu" = "\w+"' % kind)
        # Space station menu entry requires ORBIT_MIN_AGE like spacecraft/rocket.
        self.assertIn('else if (choice == "Draw a space station on the sheet" && !draught_code && draught_age_available(H, ORBIT_MIN_AGE))', attack)

    def test_contraption_designer_uses_in_hand_for_sketches(self):
        src = (ROOT / 'code/modules/1713/contraption_designer.dm').read_text(encoding='utf-8')
        can_edit = src.split('/datum/contraption_designer/proc/can_edit(', 1)[1].split('\n/', 1)[0]
        self.assertIn('sheet.in_hand(H)', can_edit)
        self.assertIn('sheet.on_saved(H)', src)

    def test_sub_designer_escapes_status_and_quotes(self):
        src = (NAVAL / 'sub_designer.dm').read_text(encoding='utf-8')
        self.assertNotIn("status(t){document.getElementById('st').innerHTML=t;}", src)
        self.assertNotIn("subStatus(t){document.getElementById('st').innerHTML=t;}", src)
        self.assertIn("function status(t){document.getElementById('st').textContent=t;}", src)
        self.assertIn("function subStatus(t){status(t);}", src)
        self.assertIn('&quot;', src)
        self.assertIn('&#39;', src)
        self.assertIn('sheet.on_saved(H)', src)

    def test_rocket_designer_has_nuclear_thermal_art_and_label(self):
        src = (SPACE / 'rocket_designer.dm').read_text(encoding='utf-8')
        has = src.split('var HAS={', 1)[1].split('};', 1)[0]
        self.assertIn("N:'", has)
        art = src.split('function art(k){', 1)[1].split('\nfunction ', 1)[0]
        self.assertIn("case 'N':", art)
        self.assertIn('sheet.on_saved(H)', src)

    def test_shared_chunked_upload_wired_into_train_air_car(self):
        import shutil
        import subprocess
        kinds = (NAVAL / 'draught_kinds.dm').read_text(encoding='utf-8')
        for symbol in ('/proc/designer_upload_part_size()', '/proc/designer_upload_handle(', '/proc/designer_upload_script()', '/proc/designer_page_render('):
            self.assertIn(symbol, kinds)
        for path, topic, ack_fn in (
            ('code/modules/1713/train_designer.dm', 'train', 'trainAck'),
            ('code/modules/naval/air_designer.dm', 'air', 'airAck'),
            ('code/modules/craft/vehicle_designer.dm', 'car', 'carAck'),
        ):
            src = (ROOT / path).read_text(encoding='utf-8')
            with self.subTest(designer=path):
                self.assertIn('designer_upload_handle(', src)
                self.assertIn('designer_page_render(', src)
                self.assertIn('@@UPLOAD@@', src)
                self.assertIn('designerUploader(', src)
                self.assertIn('function %s(' % ack_fn, src)
                self.assertIn('"%s"' % ack_fn, src)
                self.assertIn("'%s'" % topic, src)
        if shutil.which('node'):
            script = kinds.split('/proc/designer_upload_script()\n\treturn @{"', 1)[1].split('"}', 1)[0]
            plan_page = (ROOT / 'tools/discord_activity/public/plan-page.js').read_text(encoding='utf-8')
            harness = r'''
const assert = require('node:assert/strict');
const posted = [];
const links = [];
global.window = {};
let up, big;
let doneCount = 0;
global.civ13 = {
  tell(m) {
    posted.push(m);
    assert.deepEqual(m, { op: 'check', mode: 'save', code: big, name: 'Big Train' });
    assert.ok(links.length >= 6);
    up.done();
    assert.equal(doneCount, 0);
  },
  call(fn, arg) { if (typeof global[fn] === 'function') global[fn](arg); },
  follow() {}
};
''' + plan_page + '\n' + script.replace("window.location='byond://?src='+ref+'&'+q;", "var u='byond://?src='+ref+'&'+q;links.push(u);assert.ok(u.length<2083,'URL too long: '+u.length);civ13.follow(u);") + r'''
up = designerUploader('0x1', 'train', 650, 12000, null, null, () => { doneCount++; });
global.trainAck = n => up.ack(n);
big = 'C13TRAIN/1/big/' + 'c:4:w:w:www:www:'.repeat(220);
assert.ok(big.length > 3000);
assert.equal(up.send('save', big, 'Big Train'), true);
process.on('beforeExit', () => { assert.equal(posted.length, 1); });
'''
            res = subprocess.run(['node', '-'], input=harness, text=True, capture_output=True, timeout=15)
            self.assertEqual(res.returncode, 0, res.stderr)

    def test_unified_lazy_designer_sessions(self):
        sessions = (CRAFT / 'designer_sessions.dm').read_text(encoding='utf-8')
        self.assertIn('train_designers()', sessions)
        self.assertIn('ship_designers()', sessions)
        self.assertIn('sub_designers()', sessions)
        self.assertIn('vehicle_designers()', sessions)
        self.assertIn('/proc/designer_session_open_for_sheet(', sessions)
        train = (ROOT / 'code/modules/1713/train_designer.dm').read_text(encoding='utf-8')
        self.assertIn('/proc/train_designers()', train)
        self.assertNotIn('var/tmp/datum/train_designer/train_designer_session', train)
        for path in (
            'code/modules/naval/ship_designer.dm',
            'code/modules/naval/sub_designer.dm',
            'code/modules/craft/vehicle_designer.dm',
            'code/modules/1713/train_designer.dm',
            'code/modules/space/station_designer.dm',
            'code/modules/space/spacecraft_designer.dm',
            'code/modules/space/seabase_designer.dm',
        ):
            src = (ROOT / path).read_text(encoding='utf-8')
            self.assertNotRegex(src, r'var/global/list/\w+_designers\b', path)


class Checks(unittest.TestCase):
    def test_check_parents_name_a_kind_and_skip_themselves(self):
        for path, kind in (('code/modules/naval/draught_checks.dm', 'ship'), ('code/modules/naval/draught_checks.dm', 'sub'), ('code/modules/craft/vehicle_checks.dm', 'vehicle'), ('code/modules/craft/vehicle_draught_checks.dm', 'vehicle_sheet')):
            source = (ROOT / path).read_text(encoding='utf-8')
            with self.subTest(kind=kind):
                self.assertRegex(source, r'/datum/design_check/%s\n\tkind = "%s"\n\tabstract_type = /datum/design_check/%s\n' % (kind, kind, kind))

    def test_levels_are_shared_defines_and_files_are_built(self):
        defines = (ROOT / 'code/__defines/design_checks.dm').read_text(encoding='utf-8')
        for name in ('DESIGN_NOTE', 'DESIGN_WARNING', 'DESIGN_ERROR'):
            self.assertIn('#define %s ' % name, defines)
        for path in ('code\\__defines\\design_checks.dm', 'code\\modules\\craft\\design_checks.dm', 'code\\modules\\craft\\vehicle_checks.dm', 'code\\modules\\naval\\draught_checks.dm', 'code\\modules\\naval\\draught_part_help.dm', 'code\\modules\\craft\\vehicle_draught.dm', 'code\\modules\\craft\\vehicle_draught_checks.dm', 'code\\modules\\craft\\vehicle_designer.dm'):
            self.assertIn('#include "%s"' % path, DME)


if __name__ == '__main__':
    unittest.main()

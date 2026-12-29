"""House plans (code/game/objects/house_plan.dm, house_plan_checks.dm,
house_designer.dm): every part the planner offers is described and costs what
its recipe says, the sheet reads the code and the window's page is sound.
The rules themselves are proved by the native probe (run.py). Stdlib only.
"""
import json
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OBJECTS = ROOT / 'code/game/objects'
PLAN = (OBJECTS / 'house_plan.dm').read_text(encoding='utf-8')
CHECKS = (OBJECTS / 'house_plan_checks.dm').read_text(encoding='utf-8')
DESIGNER = (OBJECTS / 'house_designer.dm').read_text(encoding='utf-8')
DEFINES = (ROOT / 'code/__defines/house_plans.dm').read_text(encoding='utf-8')
PEGS = (OBJECTS / 'house_plan_pegs.dm').read_text(encoding='utf-8')
MARKERS = (OBJECTS / 'build_markers.dm').read_text(encoding='utf-8')
WALL_MARKS = (OBJECTS / 'wall_marks.dm').read_text(encoding='utf-8')
MARKER_DEFINES = (ROOT / 'code/__defines/build_markers.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8', errors='replace')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8', errors='replace')

# What a builder crafts to get each roof: the plan names the roof it becomes.
ROOFING = {
    '/obj/roof/thatch': '/obj/item/weapon/roofbuilder/leaves',
    '/obj/roof/wood': '/obj/item/weapon/roofbuilder',
    '/obj/roof/clay': '/obj/item/weapon/clay/roofing',
    '/obj/roof/concrete': '/obj/item/weapon/roofbuilder/concrete',
    '/obj/roof/glass': '/obj/item/weapon/roofbuilder/glass',
}
# Built in steps by hand, not from one recipe line.
STAGED = {'/obj/covers/wood_wall/log', '/obj/covers/cement_wall'}


def table(name):
    block = PLAN.split('/proc/%s()' % name, 1)[1].split('\treturn table', 1)[0]
    rows = {}
    for key, body in re.findall(r'^\t\t"(\w)" = list\((.*)\),$', block, re.M):
        cost = re.search(r'"cost" = list\("([\w ]+)" = ([\d.]+)\)', body)
        rows[key] = {
            'name': re.search(r'"name" = "([^"]+)"', body).group(1),
            'type': re.search(r'"type" = ([\w/]+)', body).group(1),
            'cost': float(cost.group(2)) if cost else None,
        }
    return rows


def recipe_costs(path):
    return [float(cost) for cost in re.findall(r'^RECIPE: [^,]+,[^,]+,%s,([\d.]+),' % re.escape(path), RECIPES, re.M)]


class HousePlanTables(unittest.TestCase):
    def test_tables_are_read(self):
        self.assertEqual(len(table('house_plan_pieces')), 16)
        self.assertEqual(len(table('house_plan_floors')), 4)
        self.assertEqual(len(table('house_plan_roofs')), 5)
        self.assertEqual(len(table('house_plan_furniture')), 19)

    def test_every_part_is_described(self):
        book = CHECKS.split('/datum/design_part_book/house_plan/entries()', 1)[1]
        described = set(re.findall(r'^\t\t"(\w+)" = list\("what" = "[^"]+", "use" = "[^"]+", "how" = "[^"]+"\),$', book, re.M))
        wanted = set(table('house_plan_pieces'))
        wanted |= {'floor_' + key for key in table('house_plan_floors')}
        wanted |= {'roof_' + key for key in table('house_plan_roofs')}
        wanted |= {'furn_' + key for key in table('house_plan_furniture')}
        wanted |= {'x', 'note'}
        self.assertEqual(described, wanted)

    def test_parts_cost_what_their_recipes_say(self):
        rows = {**table('house_plan_pieces'), **{'f' + k: v for k, v in table('house_plan_floors').items()},
                **{'r' + k: v for k, v in table('house_plan_roofs').items()},
                **{'u' + k: v for k, v in table('house_plan_furniture').items()}}
        for key, row in rows.items():
            if row['type'] in STAGED:
                continue
            # The cellar's dug-out floor is dug, not built: it costs nothing.
            if row['type'] == 'null':
                self.assertEqual(key, 'fd')
                self.assertIsNone(row['cost'])
                continue
            costs = recipe_costs(ROOFING.get(row['type'], row['type']))
            self.assertTrue(costs, '%s has no recipe for %s' % (row['name'], row['type']))
            self.assertIn(row['cost'], costs, row['name'])

    def test_checks_name_real_parts(self):
        keys = set(re.findall(r'^\t\t"(\w+)" = list\("what"', CHECKS, re.M))
        for part in re.findall(r'R\.(?:error|warning|note)\(.*?, (?:\w+|null), "(\w+)", \w+(?: - 1)?\)$', CHECKS, re.M):
            self.assertIn(part, keys)
        self.assertEqual(CHECKS.count('\tkind = "house_plan"'), 2)


class BuildersPegs(unittest.TestCase):
    def dmi_states(self):
        import zlib
        data = (ROOT / 'icons/obj/build_markers.dmi').read_bytes()
        at = data.index(b'zTXtDescription\x00\x00') + len(b'zTXtDescription\x00\x00')
        length = int.from_bytes(data[at - len(b'zTXtDescription\x00\x00') - 4:at - len(b'zTXtDescription\x00\x00')], 'big')
        text = zlib.decompress(data[at:at + length - len(b'Description\x00\x00')]).decode('utf-8')
        return re.findall(r'^state = "(\w+)"', text, re.M)

    def test_included_and_defined(self):
        self.assertIn('#include "code\\game\\objects\\build_markers.dm"', DME)
        self.assertIn('#include "code\\game\\objects\\house_plan_pegs.dm"', DME)
        self.assertIn('#include "code\\__defines\\build_markers.dm"', DME)
        for define in ('BUILD_MARKER_PLAYER_MAX', 'BUILD_MARKER_SWEEP', 'BUILD_MARKER_BATCH'):
            self.assertEqual(len(re.findall(r'^#define %s \d+' % define, MARKER_DEFINES, re.M)), 1)
            self.assertNotIn('#define ' + define, MARKERS + PEGS)

    def test_every_kind_has_a_tag_and_a_rule(self):
        kinds = dict(re.findall(r'^\t\t"(\w+)" = list\("name" = "[^"]+", "state" = "(\w+)"\),$', MARKERS, re.M))
        self.assertEqual(set(kinds), {'wall', 'door', 'window', 'pillar', 'stairs', 'ladder', 'floor', 'roof', 'runway', 'rail', 'dig', 'shaft', 'loftfloor', 'loftstairs'})
        states = self.dmi_states()
        # The rule of a kind is in build_marker_built() or, for work on a loft storey, build_marker_built_on_storey().
        built = '\n'.join(part.split('\n/proc/', 1)[0] for part in MARKERS.split('/proc/build_marker_built')[1:])
        for kind, state in kinds.items():
            self.assertIn(state, states)
            self.assertRegex(built, r'if \((?:"\w+", )*"%s"' % kind)
        for state in ('peg', 'note', 'rail'):
            self.assertIn(state, states)

    def test_every_plan_piece_is_a_kind_of_peg(self):
        kinds = set(re.findall(r'^\t\t"(\w+)" = list\("name" = "[^"]+", "state"', MARKERS, re.M))
        pieces = PLAN.split('/proc/house_plan_pieces()', 1)[1].split('\n\treturn table', 1)[0]
        # A brace is pegged as brace_<key>, a kind made from the plan's own rows.
        self.assertTrue(set(re.findall(r'"kind" = "(\w+)"', pieces)) - {'brace'} <= kinds)
        self.assertIn('table["brace_[key]"] = list("name" = P["name"], "state" = "peg", "type" = P["type"])', MARKERS)
        self.assertIn('. += "brace_[key]=[row["name"]]', PEGS)
        self.assertIn('. += "floor=[', PEGS)
        self.assertIn('. += "roof=[', PEGS)

    def test_a_peg_saves_as_text_and_keeps_no_global(self):
        self.assertIn('map_storage_saved_vars = "icon_state;name;wants;set_id;set_name;note;owner;share_civ;storey"', MARKERS)
        self.assertNotIn('var/global', MARKERS + PEGS)
        for field in ('peg_set', 'peg_x', 'peg_y', 'peg_z'):
            self.assertEqual(len(re.findall(r'^\tvar/%s = ' % field, PEGS, re.M)), 1)

    def test_a_peg_passes_clicks_to_its_tile(self):
        click = MARKERS.split('/obj/effect/build_marker/Click(', 1)[1].split('\n/obj/', 1)[0]
        self.assertIn('modifiers["shift"] || modifiers["alt"]', click)
        self.assertIn('return T.Click(location, control, params)', click)
        self.assertIn('density = FALSE', MARKERS)

    def test_walls_are_marked_without_a_sheet(self):
        self.assertIn('#include "code\\game\\objects\\wall_marks.dm"', DME)
        click = (ROOT / 'code/_onclick/click.dm').read_text(encoding='utf-8')
        drag = (ROOT / 'code/_onclick/drag_drop.dm').read_text(encoding='utf-8')
        self.assertIn('if (wall_marking_click(', click)
        self.assertIn('if (wall_marking_drag(', drag)
        pieces = set(re.findall(r'"(\w)"', WALL_MARKS.split('/proc/wall_mark_pieces(', 1)[1].split('\n\n', 1)[0]))
        self.assertLessEqual(pieces, set(table('house_plan_pieces')))
        self.assertNotIn('var/global', WALL_MARKS)

    def test_a_mark_builds_nothing(self):
        for made in ('new /obj/covers', 'new /obj/structure', 'new row['):
            self.assertNotIn(made, WALL_MARKS)

    def test_the_sheet_offers_pegging(self):
        menu = PLAN.split('/obj/item/ship_draught/proc/house_sheet_menu(', 1)[1]
        for option in ('"Peg it out on the ground"', '"Peg out the storey I stand on"', '"Pull up the pegs and forget the site"'):
            self.assertIn(option, menu)


class HousePlanSheet(unittest.TestCase):
    def test_included_and_defined(self):
        for name in ('house_plan', 'house_plan_checks', 'house_designer'):
            self.assertIn('#include "code\\game\\objects\\%s.dm"' % name, DME)
        self.assertIn('#include "code\\__defines\\house_plans.dm"', DME)
        for define in ('HOUSE_PLAN_SIDE', 'HOUSE_PLAN_STOREYS', 'HOUSE_PLAN_NOTES_MAX', 'HOUSE_PLAN_NOTE_LENGTH', 'DESIGN_CODE_HOUSE_MAX'):
            self.assertEqual(len(re.findall(r'^#define %s \d+' % define, DEFINES, re.M)), 1)
            self.assertNotIn('#define ' + define, PLAN + CHECKS + DESIGNER)

    def test_the_sheet_reads_a_house_code(self):
        kinds = (ROOT / 'code/modules/naval/draught_kinds.dm').read_text(encoding='utf-8')
        self.assertIn('"HOUSE" = list("name" = "house", "title" = "House plan", "max" = DESIGN_CODE_HOUSE_MAX, "read" = /proc/house_plan_from_code, "take" = "take_house", "open" = "open_house_designer", "window" = "house_designer", "menu" = "house_sheet_menu")', kinds)
        sheet = (ROOT / 'code/modules/naval/ship_draught.dm').read_text(encoding='utf-8')
        self.assertIn('"Draw a house on the sheet"', sheet)
        self.assertIn('draught_kind_row()', sheet.split('/obj/item/ship_draught/examine(', 1)[1].split('\n/', 1)[0])
        self.assertIn('draught_kind_row()', sheet.split('/obj/item/ship_draught/attack_self(', 1)[1].split('\n/', 1)[0])
        codes = (ROOT / 'code/modules/paintings/design_codes.dm').read_text(encoding='utf-8')
        self.assertIn('if ("HOUSE")\n\t\t\treturn "a house plan"', codes)

    def test_cellar_dig_order_matches_mine_supported_rules(self):
        self.assertIn('/datum/house_plan/proc/mine_brace_wall(', PLAN)
        self.assertIn('/datum/house_plan/proc/cellar_point_covered(', PLAN)
        dig = PLAN.split('/datum/house_plan/proc/dig_order(', 1)[1].split('\n/', 1)[0]
        self.assertIn('site_walls = null, list/site_outside = null', dig)
        self.assertIn('mine_brace_wall(x, y, site_walls)', dig)
        self.assertIn('cellar_point_covered(x, y, propped, site_edges)', dig)

    def test_room_planner_sink_matches_house_plan_table(self):
        furn = table('house_plan_furniture')
        self.assertEqual(furn['i']['name'], 'sink')
        self.assertEqual(furn['l']['name'], 'barrel')
        js = (ROOT / 'tools/room-planner/house-plan.js').read_text(encoding='utf-8')
        self.assertIn("sink: 'i'", js)
        self.assertNotIn("sink: 'l'", js)
        self.assertIn('if (FURNITURE[i.kind].blocks) s.solid.add(k);', js)
        self.assertIn("if (USED.has(FURNITURE[i.kind].role) || i.kind === 'sink') s.used.push(k);", js)

    def test_file_local_defines_are_undefined(self):
        for source in (PLAN, DESIGNER, PEGS, MARKERS):
            for name in re.findall(r'^#define (\w+)', source, re.M):
                self.assertIn('#undef ' + name, source)


class HouseDesignerPage(unittest.TestCase):
    def setUp(self):
        self.page = DESIGNER.split('/proc/house_designer_page()\n\treturn @{"', 1)[1].split('"}\n\n#undef', 1)[0]

    def test_page_is_one_raw_string(self):
        self.assertEqual(self.page.count('@@DATA@@'), 1)
        self.assertNotIn('"}', self.page)
        self.assertTrue(self.page.rstrip().endswith('</html>'))

    def test_page_answers_the_server(self):
        for name in ('houseAck', 'housePlan', 'houseStatus', 'houseSaved'):
            self.assertIn('function %s(' % name, self.page)
            self.assertIn('HOUSE_DESIGNER_WINDOW, "%s"' % name, DESIGNER)
        for word in ('begin', 'part', 'end'):
            self.assertIn("house=%s" % word, self.page)
            self.assertIn('if ("%s")' % word, DESIGNER)

    def test_page_and_plan_write_the_same_code(self):
        self.assertIn("return 'C13HOUSE/1/'+nm+'/'+runs.join(';')+'/'+nt.join(';')+(lf.length?'/'+lf.join(','):'');", self.page)
        self.assertIn('. = "C13HOUSE/1/[replacetext(house_plan_clean_name(name), " ", "_")]/[jointext(runs, ";")]/[jointext(pinned, ";")]"', PLAN)

    def test_window_data_is_all_used(self):
        data = DESIGNER.split('/proc/house_designer_data(', 1)[1].split('\n\t)\n', 1)[0]
        for key in re.findall(r'^\t\t"(\w+)" = ', data, re.M):
            self.assertIn('DATA.' + key, self.page, key)


def page_data():
    """What the server gives the window of its parts, read from the tables."""
    def text(body, field):
        found = re.search(r'"%s" = "?([^",)]+)' % field, body)
        return found.group(1) if found else ''
    tiers = dict(re.findall(r'^#define (BUILDING_TIER_\w+) (\d+)', (ROOT / 'code/__defines/building_tiers.dm').read_text(encoding='utf-8'), re.M))
    number = lambda value: int(tiers.get(value, value or 0))
    def rows(name):
        block = PLAN.split('/proc/%s()' % name, 1)[1].split('\treturn table', 1)[0]
        return re.findall(r'^\t\t"(\w)" = list\((.*)\),$', block, re.M)
    marks = lambda body: ['blocks'] if '"solid" = TRUE' in body else []
    return {
        'REF': '', 'SIDE': 20, 'STOREYS': 6, 'PART': 900, 'MAX': 20000, 'NOTES': 10, 'NOTELEN': 80, 'START': ['house', [], [], []], 'FIRST': 1,
        'PIECES': [[key, text(body, 'name'), text(body, 'kind'), number(text(body, 'tier')), number(text(body, 'reach')), int('"masonry" = TRUE' in body),
                    number(text(body, 'distance')), number(text(body, 'plus')), number(text(body, 'brace_reach')), marks(body)] for key, body in rows('house_plan_pieces')],
        'FLOORS': [[key, text(body, 'name'), 0, int('"cellar" = TRUE' in body)] for key, body in rows('house_plan_floors')],
        'ROOFS': [[key, text(body, 'name')] for key, body in rows('house_plan_roofs')],
        'FURN': [[key, text(body, 'name'), marks(body)] for key, body in rows('house_plan_furniture')],
        'MARKS': [['blocks', 'blocks the way']],
    }


def empty_house(width, height, storeys):
    """Bare walls round width by height tiles of floor, roofed, with a door to the south."""
    return [[s, x, y, 'w', ('D' if s == 1 and y == height + 2 and x == (width + 3) // 2 else 'T') if x in (1, width + 2) or y in (1, height + 2) else '', 'w', '']
            for s in range(1, storeys + 1) for y in range(1, height + 3) for x in range(1, width + 3)]


@unittest.skipUnless(shutil.which('node'), 'node not installed')
class PlacePillars(unittest.TestCase):
    """The window's "Place pillars", run by pillars_check.js on bare houses and on every ready room without its supports."""

    def place(self, plans):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / 'data.json'
            path.write_text(json.dumps({'data': page_data(), 'plans': plans}), encoding='utf-8')
            run = subprocess.run(['node', str(ROOT / 'tests/house_plans/pillars_check.js'), str(OBJECTS / 'house_designer.dm'), str(path)],
                                 capture_output=True, text=True, timeout=120)
        self.assertEqual(run.returncode, 0, run.stderr[-2000:])
        result = json.loads(run.stdout)
        self.assertEqual(result['faults'], [])
        return result

    def test_bare_houses_take_the_fewest(self):
        # One storey: the least there can be. Two: no more than byond-devtools' own layouts, which stand the same on both.
        sizes = [(3, 2, 1, 0), (5, 5, 1, 1), (10, 8, 1, 2), (9, 9, 1, 1), (18, 9, 1, 3), (18, 18, 1, 9), (8, 7, 2, 6), (10, 10, 2, 8), (12, 11, 2, 12), (17, 11, 2, 18)]
        result = self.place([{'name': '%d by %d, %d' % (w, h, s), 'tiles': empty_house(w, h, s), 'most': most} for w, h, s, most in sizes])
        for (_, _, storeys, most), count in zip(sizes, result['pillars']):
            if storeys == 1:
                self.assertEqual(count, most)
        self.assertEqual(result['said'][0], 'Every roof is held up already.')
        self.assertEqual(result['said'][2], 'Placed 2 roof supports.')

    def test_picked_pillar_and_what_cannot_be_held(self):
        bare = [tile[:5] + ['', ''] for tile in empty_house(5, 5, 1)]
        result = self.place([{'name': 'stone', 'tiles': empty_house(9, 9, 1), 'piece': 'P'}, {'name': 'no roof', 'tiles': bare},
                             {'name': 'full', 'tiles': [tile[:6] + ['' if tile[4] else 't'] for tile in empty_house(5, 5, 1)], 'open': True}])
        self.assertIn('stone pillars', result['said'][0])
        self.assertEqual(result['said'][1:], ['Draw the roofing first: pillars go where a roof needs them.', '9 roof tiles still need holding up: see the checks.'])

    def test_every_ready_room_is_held_and_stays_open(self):
        rooms = json.loads((OBJECTS / 'room_plans.json').read_text(encoding='utf-8'))
        plans = []
        for kind, sizes in rooms['plans'].items():
            for size, drawings in sizes.items():
                for number, runs in enumerate(drawings):
                    tiles = []
                    for run in runs.split(';'):
                        s, x, y, count, keys = run.split(',')
                        floor, piece, roof, furniture = (keys + '-')[:4].replace('-', ' ')
                        for step in range(int(count)):
                            tiles.append([int(s), int(x) + step, int(y), floor.strip(), '' if piece == 'R' else piece.strip(), roof.strip(), furniture.strip()])
                    plans.append({'name': '%s %s %d' % (kind, size, number), 'tiles': tiles})
        self.assertGreater(len(plans), 100)
        self.place(plans)


if __name__ == '__main__':
    unittest.main()

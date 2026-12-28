"""Ship's draughts (code/modules/naval/ship_draught.dm) reckon a ship's cost
from the same hand recipes players build her with, and her burden and
ballast from the same figures her ledger uses afloat. Stdlib only.
"""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/modules/naval/ship_draught.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8', errors='replace')
SUB = (ROOT / 'code/modules/naval/sub_draught.dm').read_text(encoding='utf-8')
LOAD = (ROOT / 'code/modules/naval/hull_load.dm').read_text(encoding='utf-8')

# What the draught calls a material, as the recipe file names it.
MATERIALS = {'wood': ('/material/wood/soft/', '/material/wood/'), 'steel': ('/material/steel/',), 'iron': ('/material/iron/',), 'electronics': ('/material/electronics/',)}
# A floor or piece whose recipe makes something else first: the floor cover
# item lays the plank floor, and a plank wall is a wall frame and 4 planks.
RECIPE_PATH = {
    '/obj/covers/repairedfloor': '/obj/item/weapon/covers',
    '/obj/covers/wood_wall/adjustable': '/obj/structure/wallframe',
    '/obj/structure/multiz/ladder/up/placed': '/obj/item/weapon/hole_ladder',
    '/obj/structure/roof_support': '/obj/structure/roof_support',
}


# Hand recipes that take a machine frame too: 8 bars forge one, and a yard pays
# for it in the engine's own metal.
NEEDS = json.loads((ROOT / 'config/craft_needs.json').read_text(encoding='utf-8'))
FRAME_BARS = 8


def frame_bars(path):
    need = NEEDS.get(path)
    return FRAME_BARS * need['inputs'].get('/obj/item/machine_frame', 0) if isinstance(need, dict) else 0


def recipe_costs():
    out = {}
    for line in RECIPES.splitlines():
        if not line.startswith('RECIPE: '):
            continue
        fields = line[len('RECIPE: '):].split(',')
        if len(fields) == 13:
            out.setdefault(fields[2].strip(), []).append((fields[0].strip(), float(fields[3]) + frame_bars(fields[2].strip())))
    return out


def table(name, source=None):
    block = (source or SOURCE).split('/proc/%s()\n\tvar/static/list/table\n\tif (!table)\n\t\ttable = list(' % name if '/proc/%s()\n' % name in (source or SOURCE) else ('/proc/%s_table()\n\treturn list(' % name if '/proc/%s_table()\n' % name in (source or SOURCE) else 'var/global/list/%s = list(' % name), 1)[1].split('\n)\n', 1)[0]
    rows = {}
    for key, path, cost in re.findall(r'"(\w+)" = list\("name" = "[^"]+", "path" = (/[\w/]+), "cost" = list\(([^)]*)\)', block):
        rows[key] = (path, dict((m, int(n)) for m, n in re.findall(r'"(\w+)" = (\d+)', cost)))
    return rows


VEHICLE = (ROOT / 'code/modules/craft/vehicle_draught.dm').read_text(encoding='utf-8')
ENGINE_MAKER = (ROOT / 'code/modules/1713/machinery/engines/engines.dm').read_text(encoding='utf-8')


def engine_maker_rows():
    """Engine pieces: key -> (engine row, cc, steel), from ship_draught_pieces()."""
    return {key: (engine, int(cc), int(steel)) for key, steel, engine, cc in re.findall(
        r'"(\w+)" = list\("name" = "[^"]+", "path" = /[\w/]+, "cost" = list\("steel" = (\d+)\), [^\n]*"engine" = "(\w+)", "cc" = (\d+)', SOURCE)}


class DraughtSources(unittest.TestCase):
    def test_engines_cost_what_the_engine_maker_charges(self):
        made = engine_maker_rows()
        self.assertGreaterEqual(len(made), 9)
        for key, (engine, cc, steel) in made.items():
            with self.subTest(piece=key, engine=engine):
                row = re.search(r'"%s" = list\("name" = "[^"]+", "path" = (/[\w/]+), "steel" = (\d+), "min" = (\d+), "max" = (\d+)' % engine, VEHICLE)
                self.assertTrue(row, 'no vehicle_draught_engines row %s' % engine)
                path, per_litre, low, high = row.group(1), int(row.group(2)), int(row.group(3)), int(row.group(4))
                self.assertTrue(low <= cc <= high)
                self.assertEqual(steel, per_litre * cc // 1000)
                self.assertIn(path, SOURCE.split('"%s" = list(' % key, 1)[1].split('\n', 1)[0])
                # The engine maker offers it at that price (engines.dm).
                self.assertIn('(%d sheets per 1000 cc)" = %s' % (per_litre, path), ENGINE_MAKER)

    def test_costs_match_hand_recipes(self):
        recipes = recipe_costs()
        rows = {**table('ship_draught_floors'), **table('ship_draught_pieces')}
        self.assertGreaterEqual(len(rows), 14)
        made = engine_maker_rows()
        # Pieces only a round mode turns on ("mode", hull_gun.dm) have no hand recipe.
        mode_only = set(re.findall(r'"(\w+)" = list\("name" = "[^"]+", [^\n]*"mode" = "\w+"', SOURCE))
        self.assertIn('HG', mode_only)
        for key, (path, cost) in rows.items():
            if key in made or key in mode_only:
                continue
            with self.subTest(piece=key, path=path):
                rows_for = recipes.get(RECIPE_PATH.get(path, path))
                self.assertTrue(rows_for, 'no hand recipe for %s' % path)
                bought = {m: n for m, n in cost.items() if m != 'planks'}
                self.assertEqual(len(bought), 1)
                (name, number), = bought.items()
                self.assertIn((number), [amount for material, amount in rows_for if material in MATERIALS[name]], rows_for)

    def test_gated_pieces_wait_for_the_research_of_their_hand_recipe(self):
        # A piece's "node" is the node its hand recipe is under
        # (research_tree/research_node.dm); engines come from the engine
        # maker, which has its own gate.
        research = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8', errors='replace')
        mapped = dict(re.findall(r'^\t\t"(/[\w/]+)" = "(\w+)",', research, re.M))
        made = engine_maker_rows()
        rows = re.findall(r'"(\w+)" = list\("name" = "[^"]+", "path" = (/[\w/]+), [^\n]*"node" = "(\w+)"', SOURCE)
        self.assertGreaterEqual(len(rows), 27)
        for key, path, node in rows:
            if key in made:
                continue
            with self.subTest(piece=key, path=path):
                self.assertEqual(mapped.get(path), node)
        # Fuel tanks and a warship's fittings are all gated.
        gated = {key for key, _path, _node in rows}
        for key in ('FY', 'FM', 'FT', 'FX', 'SL', 'GT', 'SR', 'AP', 'DC', 'HY', 'SO', 'SM', 'DG', 'L'):
            self.assertIn(key, gated)

    def test_designer_has_a_picture_of_every_floor_and_piece(self):
        # scripts/build_ship_designer_icons.py cuts them from the game's DMIs.
        designer = (ROOT / 'code/modules/naval/ship_designer.dm').read_text(encoding='utf-8')
        sent = dict(re.findall(r'"shipd_(\w+)\.png" = \'icons/ship_designer/(\w+)\.png\'', designer))
        turning = set(re.findall(r'"(\w+)" = list\([^\n]*"turns" = TRUE', SOURCE))
        wanted = ['floor_%s' % key for key in table('ship_draught_floors')]
        for key in table('ship_draught_pieces'):
            wanted += ['piece_%s_%d' % (key, facing) for facing in (1, 2, 4, 8)] if key in turning else ['piece_%s' % key]
        self.assertEqual(sorted(sent), sorted(wanted))
        # Windows serves the browser cache without regard to case.
        self.assertEqual(len({name.lower() for name in sent}), len(sent))
        for name, source in sent.items():
            with self.subTest(picture=name):
                self.assertEqual(name, source)
                data = (ROOT / 'icons/ship_designer' / (source + '.png')).read_bytes()
                self.assertEqual(data[:8], b'\x89PNG\r\n\x1a\n')
                self.assertEqual((int.from_bytes(data[16:20], 'big'), int.from_bytes(data[20:24], 'big')), (32, 32))
        on_disk = sorted(path.stem for path in (ROOT / 'icons/ship_designer').glob('*.png'))
        self.assertEqual(on_disk, sorted(wanted))

    def test_submarine_designer_has_a_picture_of_every_fitting(self):
        # scripts/build_sub_designer_icons.py cuts them from the game's DMIs.
        designer = (ROOT / 'code/modules/naval/sub_designer.dm').read_text(encoding='utf-8')
        sent = dict(re.findall(r'"(\w)" = \'icons/sub_designer/fit_(\w)\.png\'', designer))
        self.assertEqual(sorted(sent), sorted(table('sub_draught_fittings', SUB)))
        self.assertEqual(len({key.lower() for key in sent}), len(sent))
        for key, source in sent.items():
            with self.subTest(fitting=key):
                self.assertEqual(key, source)
                data = (ROOT / 'icons/sub_designer' / ('fit_%s.png' % source)).read_bytes()
                self.assertEqual(data[:8], b'\x89PNG\r\n\x1a\n')
                self.assertEqual((int.from_bytes(data[16:20], 'big'), int.from_bytes(data[20:24], 'big')), (32, 32))
        on_disk = sorted(path.stem for path in (ROOT / 'icons/sub_designer').glob('*.png'))
        self.assertEqual(on_disk, sorted('fit_%s' % key for key in sent))

    def test_submarine_costs_match_hand_recipes(self):
        # Submarine sheets (sub_draught.dm) reckon the same way.
        recipes = recipe_costs()
        rows = table('sub_draught_fittings', SUB)
        self.assertGreaterEqual(len(rows), 6)
        for key, (path, cost) in rows.items():
            with self.subTest(fitting=key, path=path):
                (name, number), = cost.items()
                self.assertIn(number, [amount for material, amount in recipes.get(path, []) if material in MATERIALS[name]], path)

        def steel(path):
            return [amount for material, amount in recipes[path] if material == '/material/steel/'][0]

        section = int(re.search(r'#define SUB_DRAUGHT_SECTION_STEEL (\d+)', SUB).group(1))
        self.assertEqual(section, steel('/obj/structure/vehicleparts/frame/ship/steel/submarine/section'))
        fixed = int(re.search(r'sub_draught_fixed_cost = list\("steel" = (\d+)\)', SUB).group(1))
        self.assertEqual(fixed, steel('/obj/structure/vehicleparts/axis/ship/submarine/controls') + steel('/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank'))

    def test_plank_wall_takes_the_frame_boards(self):
        boards = re.search(r'#define WALLFRAME_PLANK_BOARDS (\d+)', (ROOT / 'code/modules/1713/structures.dm').read_text(encoding='utf-8')).group(1)
        self.assertEqual(table('ship_draught_pieces')['W'][1]['planks'], int(boards))

    def test_burden_and_ballast_follow_the_ledger(self):
        for mine, theirs in (('DRAUGHT_BURDEN_PER_TILE', 'HULL_BURDEN_PER_TILE'), ('DRAUGHT_BALLAST_PER_MAST', 'HULL_BALLAST_PER_MAST')):
            a = re.search(r'#define %s ([\d.]+)' % mine, SOURCE).group(1)
            b = re.search(r'#define %s ([\d.]+)' % theirs, LOAD).group(1)
            self.assertEqual(float(a), float(b), mine)


if __name__ == '__main__':
    unittest.main()

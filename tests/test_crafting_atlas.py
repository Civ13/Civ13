"""Current-source freshness and new-recipe negative control, no game startup."""
import json
import importlib.util
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]

class AtlasTests(unittest.TestCase):
    def test_pottery_guidance_uses_the_actual_inputs_and_distinct_stations(self):
        catalog = json.loads((ROOT / 'UI/crafting-atlas.json').read_text())
        routes = catalog['acquisition']
        clay = next(r for r in routes['/material/clay'] if r['name'] == 'Mold dirt and water into clay')
        self.assertEqual(clay['inputs'], ['/obj/item/weapon/barrier', 'water'])
        self.assertEqual(clay['step_reference']['id'], '/obj/item/weapon/barrier')
        self.assertIn('Help intent', routes['/obj/item/weapon/barrier'][0]['steps'][0])

        fire = '/obj/structure/oven/fireplace'
        upgraded_kiln = '/obj/structure/furnace/kiln/stone/campfire'
        stove = '/obj/structure/oven/woodstove'
        bowl = '/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl'
        tablet = '/obj/item/weapon/paper/clay_tablet'
        upgrade = next(r for r in routes[fire] if r['name'] == 'Upgrade campfire to stone kiln')
        self.assertEqual(upgrade['outputs'], [upgraded_kiln])
        self.assertIn(upgrade, routes[upgraded_kiln])
        self.assertIn('Help intent', upgrade['steps'][1])
        self.assertEqual(routes[bowl][0]['step_reference']['id'], stove)
        self.assertEqual(routes[tablet][0]['inputs'], [stove])
        self.assertTrue(routes[tablet][0]['guidance_only'])
        self.assertTrue(routes[bowl][0]['guidance_only'])
        self.assertNotIn(routes[bowl][0], routes[fire] + routes[upgraded_kiln])
        self.assertNotIn(routes[tablet][0], routes[fire] + routes[upgraded_kiln])

    def test_flax_sail_guidance_keeps_the_existing_woven_cloth_recipe(self):
        catalog = json.loads((ROOT / 'UI/crafting-atlas.json').read_text())
        sail = '/obj/item/sail'
        retted = '/material/rettedfabric'
        route = next(r for r in catalog['acquisition'][sail]
                     if r['name'] == 'Make a small sail from flax linen')
        self.assertTrue(route['guidance_only'])
        self.assertEqual(route['step_reference']['id'], retted)
        self.assertTrue(catalog['resources'][retted])
        sail_recipes = [r for r in catalog['recipes'] if r['kind'] == 'Material / global'
                        and any(o['id'] == sail for o in r['outputs'])]
        self.assertEqual(len(sail_recipes), 1)
        self.assertEqual([(i['id'], i['quantity']) for i in sail_recipes[0]['inputs']],
                         [('/material/cloth', '15')])

    def test_recipe_addition_and_stale_catalog(self):
        source=ROOT/'config/crafting/material_recipes_abashiri.txt'
        original=source.read_bytes()
        with tempfile.TemporaryDirectory() as folder:
            output=Path(folder)/'catalog.json'
            unused_output=Path(folder)/'unused-website'
            command=[sys.executable,str(ROOT/'scripts/build-crafting-atlas.py'),'--catalog-only','--output',str(unused_output)]
            subprocess.run(command+['--game-catalog',str(output)],check=True,capture_output=True)
            self.assertFalse(unused_output.exists(), 'Catalog-only builds must not create website output directories')
            before=json.loads(output.read_text())
            # Receiver proc names must not become fake material/entity pages.
            native = [r for r in before['recipes'] if r['kind'] == 'Native stack']
            self.assertEqual(len(native), 2)
            self.assertEqual({r['outputs'][0]['id'] for r in native}, {
                '/obj/item/weapon/material/kitchen/utensil/fork',
                '/obj/item/weapon/material/kitchen/utensil/spoon'})
            for recipe in native:
                self.assertEqual(recipe['inputs'][0]['id'], 'category:hard_material')
                self.assertEqual(recipe['inputs'][0]['name'], 'any hard material')
            category = before['resources']['category:hard_material']
            self.assertTrue(category['category'])
            self.assertEqual(category['type'], '')
            self.assertFalse(any('/proc/' in key or '/verb/' in key for key in before['resources']))

            bench=next(r for r in before['recipes'] if r['name']=='Workbench Pickaxe')
            self.assertEqual({x['id'] for x in bench['inputs']},{'/obj/item/weapon/material/part/pickaxe','/obj/item/weapon/material/handle'})
            self.assertEqual(bench['outputs'][0]['id'],'/obj/item/weapon/material/pickaxe')
            armor={r['name']:r for r in before['recipes'] if r['kind']=='Armor assembly'}
            self.assertEqual(set(armor),{'Armor carrier','Aramid panels','Standard aramid vest',
                                         'Dayfield body armor','Heavy Dayfield body armor','Resin body shield'})
            self.assertEqual([(x['id'],x['quantity']) for x in armor['Armor carrier']['inputs']],
                             [('/material/cloth','4'),('/material/leather','2')])
            self.assertEqual(armor['Aramid panels']['inputs'],[dict(id='/material/kevlar',name='kevlar',quantity='14')])
            self.assertEqual(armor['Standard aramid vest']['outputs'][0]['id'],
                             '/obj/item/clothing/accessory/armor/nomads/kevlarblack')
            self.assertIn('modern_armor',armor['Standard aramid vest']['conditions'])
            station='/obj/structure/component_workbench/armor,'
            for catalog in (ROOT/'config/crafting').glob('material_recipes_*.txt'):
                self.assertEqual(catalog.read_text().count(station),1,catalog.name)
            anvil=(ROOT/'code/game/objects/structures/blacksmithing/blacksmithing_recipes.dm').read_text()
            self.assertNotIn('"Standard Kevlar Vest" =',anvil)
            self.assertTrue(before['acquisition'])
            sand_item='/obj/item/stack/ore/glass'
            sand_turf='/turf/floor/beach/sand'
            self.assertEqual(before['resources'][sand_item]['name'],'sand')
            self.assertEqual(before['resources'][sand_item]['type'],sand_item)
            self.assertEqual(before['resources'][sand_turf]['type'],sand_turf)
            sand_route=next(r for r in before['acquisition'][sand_item] if r['name']=='Shovel sand')
            self.assertIn(sand_route,before['acquisition'][sand_turf])
            self.assertEqual(sand_route['outputs'],[sand_item])
            self.assertIn('non-harm',sand_route['conditions'])
            self.assertIn('Snow cover takes priority',sand_route['conditions'])
            for resource_id,routes in before['acquisition'].items():
                self.assertIn(resource_id,before['resources'])
                self.assertTrue(all(route.get('name') and route.get('file') and route.get('audit_commit') for route in routes))
            self.assertFalse(any(key.startswith('material:') for key in before['acquisition']))
            cut=next(route for route in before['acquisition']['/obj/item/stack/grass_cuttings'] if route['name']=='Cut grass fibres')
            sharp_flint='/obj/item/weapon/flint/sharpened'
            self.assertIn('sharpened flint',cut['tools'])
            self.assertEqual(cut['step_reference']['id'],sharp_flint)
            self.assertEqual({r['name'] for r in before['acquisition'][sharp_flint]},
                             {'Knap a sharp flake','Chip flint against a rock'})
            for routes in before['acquisition'].values():
                for route in routes:
                    if ref := route.get('step_reference'):
                        self.assertIn(ref['id'],before['resources'])
                        self.assertTrue(any(step.lower().count(ref['label'].lower()) == 1 for step in route['steps']),route['name'])
            twine=next(route for route in before['acquisition']['/obj/item/stack/crude_twine'] if route['name']=='Twist crude twine')
            self.assertIn('/obj/item/stack/grass_cuttings',twine['inputs'])
            self.assertTrue(twine['steps'])
            sifter=next(route for route in before['acquisition']['/obj/item/stack/ore/iron'] if route['name']=='Powered soil sifter')
            self.assertIn('150',sifter['conditions'])
            self.assertIn('/obj/item/stack/ore/coal',sifter['outputs'])
            crab=next(route for route in before['acquisition']['/mob/living/simple_animal/crab/small/dead'] if route['name']=='Shallow saltwater cage fishing')
            self.assertNotIn('/obj/item/weapon/reagent_containers/food/snacks/rawcrab',crab['outputs'])

            direct=next(r for r in before['recipes'] if r['name']=='Flintlock Pistol [iron]')
            self.assertEqual([(x['id'],x['quantity']) for x in direct['inputs']],[('/material/iron','20')])
            finish=next(r for r in before['recipes'] if r['name']=='Finish Flintlock pistol assembly')
            self.assertEqual({x['id'] for x in finish['inputs']},{'/obj/item/blackpowder_part/stock/pistol#barrel_attached','/obj/item/blackpowder_part/mechanism#flint_loaded'})
            self.assertEqual(finish['outputs'][0]['id'],direct['outputs'][0]['id'])
            attached=next(r for r in before['recipes'] if r['name']=='Attach pistol barrel')
            self.assertEqual({x['id'] for x in attached['inputs']},{'/obj/item/blackpowder_part/stock/pistol','/obj/item/blackpowder_part/barrel/pistol'})
            load=next(r for r in before['recipes'] if r['name']=='Load sharpened flint into mechanism')
            self.assertIn('/obj/item/weapon/flint/sharpened',{x['id'] for x in load['inputs']})
            self.assertEqual(before['resources']['/obj/item/blackpowder_part/stock/pistol#barrel_attached']['state'],'wood_frame_barrel_pistol')
            self.assertEqual(before['resources']['/material/wood/soft']['type'],'/obj/item/stack/material/woodplank')
            self.assertTrue(any(r['name']=='pistol butt' and r['inputs'][0]['id']=='/material/wood/soft' and r['inputs'][0]['quantity']=='1' for r in before['recipes']))
            # An anvil route is paid in one feedstock; ready parts such as a spring come on top.
            for r in before['recipes']:
                if r['kind']=='Anvil':
                    stock=[x['id'] for x in r['inputs'] if not x['id'].startswith('/obj/item/machine_part/')]
                    self.assertEqual(len(stock),1,r['name'])
            try:
                source.write_bytes(original+b'\nRECIPE: /obj/item/stack/material/wood,Atlas test sentinel,/obj/item/weapon/paper,2,10,0,0,test,0,0,0,9,wood\n')
                stale=subprocess.run(command+['--check-game-catalog',str(output)],capture_output=True,text=True)
                self.assertNotEqual(stale.returncode,0)
                self.assertIn('Stale game atlas',stale.stderr)
                subprocess.run(command+['--game-catalog',str(output)],check=True,capture_output=True)
                after=json.loads(output.read_text())
                self.assertEqual(len(after['recipes']),len(before['recipes'])+1)
                recipe=next(r for r in after['recipes'] if r['name']=='Atlas test sentinel')
                self.assertEqual(recipe['inputs'][0]['quantity'],'2')
                self.assertEqual(recipe['outputs'][0]['id'],'/obj/item/weapon/paper')
                self.assertIn('/obj/item/weapon/paper',after['resources'])
            finally:
                source.write_bytes(original)

    def test_unmapped_proc_receiver_fails_closed(self):
        source = ROOT/'code/game/objects/items/stacks/civ_recipes.dm'
        original = source.read_bytes()
        try:
            source.write_bytes(original.replace(b'/material/proc/generate_recipes_civs(',
                                               b'/material/proc/unmapped_receiver('))
            run = subprocess.run([sys.executable, str(ROOT/'scripts/build-crafting-atlas.py'),
                                  '--catalog-only'], capture_output=True, text=True)
            self.assertNotEqual(run.returncode, 0)
            self.assertIn('Dynamic stack receiver requires explicit input mapping', run.stderr)
        finally:
            source.write_bytes(original)

    def test_procedural_source_change_requires_review(self):
        source=ROOT/'code/modules/1713/gunsmithing/blackpowder_assembly.dm'
        original=source.read_bytes()
        try:
            source.write_bytes(original.replace(b'has_flint = TRUE',b'has_flint = FALSE'))
            run=subprocess.run([sys.executable,str(ROOT/'scripts/build-crafting-atlas.py'),'--catalog-only'],capture_output=True,text=True)
            self.assertNotEqual(run.returncode,0)
            self.assertIn('Procedural source changed: review atlas',run.stderr)
        finally:
            source.write_bytes(original)



spec = importlib.util.spec_from_file_location('atlas_coverage', ROOT/'scripts/atlas/coverage.py')
coverage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(coverage)


class CoverageTests(unittest.TestCase):
    def test_routes_producers_and_categories_are_distinct(self):
        data = dict(resources={'/obj/item/a': {}, '/turf/floor/b': {}, 'unknown': {},
                               'category:hard_material': {'category': True}},
                    recipes=[{'outputs': [{'id': '/obj/item/a'}]}],
                    acquisition={'/turf/floor/b': [{'name': 'Gather'}, {'name': 'Dig'}]})
        result = coverage.report(data)
        self.assertEqual(result['resources_without_producer_or_acquisition_annotation'], ['unknown'])
        self.assertEqual(result['acquisition_routes'], 2)
        self.assertEqual(result['resource_families'], {'obj/item': 1, 'symbolic': 2, 'turf/floor': 1})
        self.assertIn('not prove', result['limitation'])

    def test_reference_entries_are_counted_apart_from_recipe_gaps(self):
        data = dict(resources={'/obj/item/a': {'desc': 'A.', 'stats': [['Size', 'Small']]}, 'unknown': {},
                               '/obj/item/hat': {'entity': True, 'kind': 'Clothing', 'desc': 'A hat.'},
                               '/turf/floor/moss': {'entity': True, 'kind': 'Terrain', 'stats': [['Hazard', 'Slippery.']]},
                               'category:hard_material': {'category': True}},
                    recipes=[{'outputs': [{'id': '/obj/item/a'}]}], acquisition={})
        result = coverage.report(data)
        self.assertEqual(result['resources'], 3)
        self.assertEqual(result['resources_without_producer_or_acquisition_annotation'], ['unknown'])
        self.assertEqual(result['reference'] | {'note': ''}, {
            'pages': 4, 'reference_only_entries': 2, 'reference_only_by_kind': {'Clothing': 1, 'Terrain': 1},
            'pages_with_description': 2, 'pages_with_stats': 2, 'pages_with_habitat': 0, 'pages_with_hazard': 1,
            'pages_with_recipe_or_route': 1, 'examine_linkable_types': 3, 'note': ''})


if __name__ == '__main__':
    unittest.main()

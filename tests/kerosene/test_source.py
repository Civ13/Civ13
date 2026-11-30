"""Project the actual refinery batch against a bounded reagent-holder fixture."""
import importlib.util
import json
import re
from pathlib import Path
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
PATH = 'code/modules/1713/modern_items.dm'
SOURCE = (ROOT / PATH).read_text(encoding='utf-8')
DECL = '/obj/structure/refinery/proc/refine_petroleum_batch'

spec = importlib.util.spec_from_file_location('kerosene_projection', ROOT / 'tests/save_movement/source_adapter.py')
vm = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vm)
vm.FIELDS += ('volume', 'product', 'powered', 'active', 'barrel', 'powerneeded',
              'refine_scheduled', 'update_icon', 'factory_output_barrel',
              'refine_petroleum_batch', 'powersource', 'factory_output_unusable',
              'factory_has_feed', 'draw_cable_power', 'power_on')


class Holder:
    def __init__(self, room, limit=None):
        self.room = room
        self.limit = limit
        self.contents = {}

    def get_free_space(self):
        return self.room

    def add_reagent(self, reagent, amount, *, accepted_amount):
        if self.limit == 0:
            return False
        amount = min(self.room, amount, amount if self.limit is None else self.limit)
        self.contents[reagent] = self.contents.get(reagent, 0) + amount
        self.room -= amount
        accepted_amount['amount'] = amount
        return True


def batch(source=SOURCE):
    return vm.project(source, DECL, 'src, output',
                      dict(min=min, max=max, MINIMUM_CHEMICAL_VOLUME=.01, list=dict), method=True)


class KeroseneTests(unittest.TestCase):
    def test_normal_batches_preserve_legacy_yields_and_select_kerosene(self):
        run = batch()
        for setting, output, units in [('kerosene', 'kerosene', 8),
                                        ('gasoline', 'gasoline', 8),
                                        ('diesel', 'diesel', 7),
                                        ('unknown', 'diesel', 7)]:
            with self.subTest(setting=setting):
                refinery = SimpleNamespace(product=setting, volume=20)
                collector = Holder(25)
                self.assertEqual(run(refinery, collector), units)
                self.assertEqual(collector.contents, {output: units})
                self.assertEqual(refinery.volume, 10)

    def test_partial_batch_debits_only_accepted_output(self):
        run = batch()
        for product, rate in [('kerosene', .8), ('gasoline', .8), ('diesel', .7)]:
            with self.subTest(product=product):
                refinery = SimpleNamespace(product=product, volume=10)
                holder = Holder(.5, limit=.25)
                self.assertEqual(run(refinery, holder), .25)
                self.assertAlmostEqual(refinery.volume, 10 - .25 / rate)
                self.assertEqual(holder.contents, {product: .25})

    def test_trace_feed_has_value_once_it_can_make_measurable_output(self):
        run = batch()
        refinery = SimpleNamespace(product='kerosene', volume=.625)
        self.assertEqual(run(refinery, Holder(10)), .5)
        self.assertAlmostEqual(refinery.volume, 0)
        refinery.volume = .005
        holder = Holder(10)
        self.assertEqual(run(refinery, holder), 0)
        self.assertEqual((refinery.volume, holder.contents), (.005, {}))

    def test_full_missing_or_rejecting_barrel_leaves_feed_untouched(self):
        run = batch()
        for holder in [Holder(0), Holder(.005), Holder(10, limit=0), None]:
            with self.subTest(holder=holder):
                refinery = SimpleNamespace(product='kerosene', volume=10)
                self.assertEqual(run(refinery, holder), 0)
                self.assertEqual(refinery.volume, 10)
                if holder:
                    self.assertEqual(holder.contents, {})

    def test_collecting_output_revalidates_the_exact_barrel_after_the_wait(self):
        class BarrelList(list):
            def __isub__(self, barrel):
                self[:] = [item for item in self if item is not barrel]
                return self

        for scenario in ('completed', 'cancelled', 'restarted', 'replaced', 'deleted', 'out_of_reach', 'blocked'):
            with self.subTest(scenario=scenario):
                user = SimpleNamespace(visible_message=lambda *messages: events.append(messages))
                events = []
                refinery = SimpleNamespace(active=False, powered=False)
                original = SimpleNamespace(loc=refinery)
                replacement = SimpleNamespace(loc=refinery)
                refinery.barrel = BarrelList([original])
                refinery.factory_output_barrel = lambda: refinery.barrel[0] if refinery.barrel else None

                def move(destination):
                    if scenario == 'blocked':
                        return False
                    original.loc = destination
                    return True
                original.forceMove = move

                def wait(*_args):
                    if scenario == 'restarted':
                        refinery.active = True
                        refinery.powered = True
                    if scenario == 'replaced':
                        original.loc = 'arm'
                        refinery.barrel[:] = [replacement]
                    if scenario == 'deleted':
                        original.loc = None
                        refinery.barrel.clear()
                    return scenario != 'cancelled'

                collect = vm.project(SOURCE, '/obj/structure/refinery/proc/remove_output_barrel',
                    'src, user', dict(to_chat=lambda *_args: None, SPAN_NOTICE=str, do_after=wait,
                    QDELETED=lambda obj: scenario == 'deleted' and obj is original, Adjacent=lambda _user: scenario != 'out_of_reach',
                    get_turf=lambda _src: 'floor'), method=True)
                self.assertEqual(collect(refinery, user), scenario == 'completed')
                self.assertEqual(len(events), int(scenario == 'completed'))
                self.assertEqual(refinery.powered, scenario == 'restarted')
                if scenario == 'completed':
                    self.assertEqual((refinery.barrel, original.loc), ([], 'floor'))
                elif scenario == 'replaced':
                    self.assertIs(refinery.barrel[0], replacement)
                    self.assertEqual(original.loc, 'arm')
                elif scenario == 'deleted':
                    self.assertEqual(refinery.barrel, [])
                    self.assertIsNone(original.loc)
                else:
                    self.assertIs(refinery.barrel[0], original)
                    self.assertIs(original.loc, refinery)

    def test_capacity_debit_mutation_is_detected(self):
        mutant = SOURCE.replace('volume - produced / rate', 'volume - 10', 1)
        refinery = SimpleNamespace(product='kerosene', volume=10)
        batch(mutant)(refinery, Holder(.5))
        self.assertNotAlmostEqual(refinery.volume, 10 - .5 / .8)

    def test_live_cycle_reaches_batch_and_respects_admission(self):
        for case in ('normal', 'off', 'no_power', 'empty', 'full', 'missing'):
            with self.subTest(case=case):
                collector = Holder(0 if case == 'full' else 25)
                barrel = SimpleNamespace(reagents=collector)
                timers = []
                refinery = SimpleNamespace(product='kerosene', volume=0 if case == 'empty' else 15,
                    powered=case != 'no_power', active=case != 'off', barrel=[barrel],
                    refine_scheduled=False, powersource=None, update_icon=lambda: None,
                    factory_output_barrel=lambda: None if case == 'missing' else barrel)
                refinery.refine_petroleum_batch = lambda output: batch()(refinery, output)
                cycle = vm.project(SOURCE, '/obj/structure/refinery/proc/refine', 'src',
                    dict(isemptylist=lambda items: not items, MINIMUM_CHEMICAL_VOLUME=.01,
                         visible_message=lambda _text: None, deferred=timers.append), method=True)
                cycle(refinery)
                self.assertEqual(collector.contents, {'kerosene': 8} if case == 'normal' else {})
                self.assertEqual(timers, [600] if case == 'normal' else [])
                if case in ('full', 'missing'):
                    self.assertFalse(refinery.active)

    def test_unproductive_cycle_stops_and_releases_power(self):
        for volume, collector in ((.005, Holder(10)), (10, Holder(10, limit=0))):
            with self.subTest(volume=volume, room=collector.room):
                barrel = SimpleNamespace(reagents=collector)
                power, timers = [], []
                refinery = SimpleNamespace(product='kerosene', volume=volume, powered=True,
                    active=True, barrel=[barrel], refine_scheduled=False, powerneeded=1,
                    powersource=SimpleNamespace(update_power=lambda *args: power.append(args)),
                    update_icon=lambda: None, factory_output_barrel=lambda: barrel)
                refinery.refine_petroleum_batch = lambda output: batch()(refinery, output)
                cycle = vm.project(SOURCE, '/obj/structure/refinery/proc/refine', 'src',
                    dict(isemptylist=lambda items: not items, MINIMUM_CHEMICAL_VOLUME=.01,
                         visible_message=lambda _text: None, deferred=timers.append), method=True)
                cycle(refinery)
                self.assertEqual(refinery.volume, volume)
                self.assertFalse(refinery.active)
                self.assertFalse(refinery.powered)
                self.assertEqual(timers, [])
                self.assertEqual(power, [(-1, 1, refinery)])

    def test_nearly_full_output_is_offered_and_taken_by_factory(self):
        source = (ROOT / 'code/modules/1713/factory_chemistry.dm').read_text()
        env = dict(MINIMUM_CHEMICAL_VOLUME=.01)
        petroleum_full = vm.project(source, '/obj/structure/refinery/proc/factory_output_unusable',
                                    'src, R', env, method=True)
        biofuel_full = vm.project(source, '/obj/structure/refinery/biofuel/factory_output_unusable',
                                  'src, R', env, method=True)
        self.assertTrue(petroleum_full(None, Holder(.005)))
        self.assertFalse(petroleum_full(None, Holder(.01)))
        self.assertFalse(biofuel_full(None, Holder(.005)))
        self.assertTrue(biofuel_full(None, Holder(0)))

        class DMList(list):
            def __isub__(self, item):
                self.remove(item)
                return self

        barrel = SimpleNamespace(reagents=Holder(.005), loc='refinery')
        barrel.forceMove = lambda destination: setattr(barrel, 'loc', destination)
        power = []
        refinery = SimpleNamespace(barrel=DMList([barrel]), active=True, powered=True,
            powerneeded=1, powersource=SimpleNamespace(update_power=lambda *args: power.append(args)),
            update_icon=lambda: None, factory_output_barrel=lambda: barrel,
            factory_output_unusable=lambda holder: petroleum_full(None, holder))
        offer = vm.project(source, '/obj/structure/refinery/factory_offer',
            'src, to_dir=0, filter_type=None',
            dict(factory_waiting_barrel=lambda _src: None, istype=lambda _item, _type: True), method=True)
        take = vm.project(source, '/obj/structure/refinery/factory_take',
            'src, I, destination',
            dict(factory_movable_item=lambda _item: True, get_turf=lambda _src: 'floor'), method=True)
        self.assertIs(offer(refinery), barrel)
        self.assertTrue(take(refinery, barrel, 'destination'))
        self.assertEqual((barrel.loc, refinery.barrel), ('destination', []))
        self.assertFalse(refinery.active)
        self.assertFalse(refinery.powered)
        self.assertEqual(power, [(-1, 1, refinery)])

    def test_factory_does_not_start_with_unusable_output(self):
        source = (ROOT / 'code/modules/1713/factory_chemistry.dm').read_text()
        full = vm.project(source, '/obj/structure/refinery/proc/factory_output_unusable',
                          'src, R', dict(MINIMUM_CHEMICAL_VOLUME=.01), method=True)
        start = vm.project(source, '/obj/structure/refinery/proc/factory_try_start', 'src',
                           dict(isturf=lambda _loc: True), method=True)
        for room, expected in ((.005, False), (.01, True)):
            with self.subTest(room=room):
                barrel = SimpleNamespace(reagents=Holder(room))
                refinery = SimpleNamespace(loc='floor', factory_output_barrel=lambda: barrel,
                    factory_output_unusable=lambda holder: full(None, holder), refine_scheduled=False,
                    factory_has_feed=lambda: True, powersource=SimpleNamespace(powered=True),
                    draw_cable_power=lambda: True, power_on=lambda: None, active=False, powered=False)
                self.assertEqual(start(refinery), expected)
                self.assertEqual(refinery.active, expected)
                self.assertEqual(refinery.powered, expected)

    def test_menu_reagent_and_lantern_contracts(self):
        menu = vm.extract(SOURCE, '/obj/structure/refinery/verb/set_product')
        self.assertIn('list("Gasoline", "Diesel", "Kerosene")', menu)
        self.assertLess(menu.rindex('if (active)'), menu.index('product = lowertext(prod)'))
        self.assertLess(menu.index('!Adjacent(user)'), menu.index('product = lowertext(prod)'))
        reagents = (ROOT / 'code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Other.dm').read_text()
        self.assertRegex(reagents, r'/datum/reagent/kerosene\n\tname = "Kerosene"\n\tid = "kerosene"')
        lantern = (ROOT / 'code/modules/1713/lantern.dm').read_text().split('/obj/item/flashlight/lantern/copper', 1)[0]
        rates = dict(re.findall(r'"(\w+)" = (\d+)', lantern))
        self.assertEqual(rates['kerosene'], '360')
        self.assertEqual(rates['petroleum'], '240')
        self.assertFalse({'gasoline', 'diesel'} & rates.keys())
        for furnishing in ('/obj/item/flashlight/lantern/fat_lamp', '/obj/item/flashlight/torch'):
            file = 'fat_lights.dm' if 'fat_lamp' in furnishing else 'lantern.dm'
            text = (ROOT / 'code/modules/1713' / file).read_text()
            own_settings = text.split(furnishing + '\n', 1)[1].split('\n/', 1)[0]
            self.assertNotIn('"kerosene"', own_settings)

    def test_atlas_lists_acquirable_kerosene_with_station_era(self):
        catalog = json.loads((ROOT / 'UI/crafting-atlas.json').read_text(encoding='utf-8'))
        recipe, = [r for r in catalog['recipes'] if r['name'] == 'Refine crude petroleum into kerosene']
        self.assertEqual(recipe['station'], '/obj/structure/refinery')
        self.assertEqual(recipe['unlock_eras'], [4])
        self.assertEqual([(r['id'], r['quantity']) for r in recipe['inputs']], [('petroleum', '10')])
        self.assertEqual([(r['id'], r['quantity']) for r in recipe['outputs']], [('kerosene', '8')])


if __name__ == '__main__':
    unittest.main()

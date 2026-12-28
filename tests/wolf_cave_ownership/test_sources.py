"""Offline ownership/source regressions, not DM compilation or native evidence."""
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest

import prepare

def contract(source):
    """Inspect production ownership paths; reject the audited defect and controls."""
    new = prepare.method(source, 'New()')
    full = prepare.method(source, 'full/New()')
    tick = prepare.method(source, 'proc/Tick()')
    stop = prepare.method(source, 'Destroy()')
    saved = prepare.method(source, 'persistence_runtime_var(key)')
    assert new.count('\tTick()\n') == 1 and 'ticking =' not in new, 'constructor ownership'
    assert 'Tick()' not in full and 'wolfcave_ticking' not in source, 'full extra chain'
    assert '\tif(ticking || gcDestroyed || gc_destroyed)\n\t\treturn\n' in tick, 'duplicate start'
    assert '\tticking = TRUE\n' in tick, 'synchronous claim'
    assert '\tspawn while(src && ticking && !gcDestroyed && !gc_destroyed)\n' in tick, 'retirement guard'
    assert 'for(' not in tick and ' in world' not in tick and 'B.' not in tick, 'global scan'
    recount = '\t\ttotal_population = males + females + cubs\n'
    assert recount in tick, 'population recount'
    assert tick.index(recount) < tick.index('\t\tTicker()\n') < tick.index('\t\tsleep('), 'service order'
    assert '\tticking = FALSE\n' in stop and '\treturn ..()\n' in stop, 'stop and parent cleanup'
    assert 'return key == "ticking" || ..()' in saved, 'saved timer and inherited exclusions'


def service(body):
    """A cave method without the comments of whatever follows it."""
    return '\n'.join(line for line in body.splitlines() if not line.startswith('//')).rstrip()


class SourceTests(unittest.TestCase):
    def test_production_owns_one_self_chain_and_keeps_five_second_wait(self):
        source = prepare.read(prepare.SOURCE)
        contract(source)
        tick = prepare.method(source, 'proc/Tick()')
        self.assertEqual(tick.count('spawn '), 1)
        self.assertEqual(tick.count('sleep(50)'), 1)
        self.assertNotIn('wolfcave_ticking', prepare.read('code/global.dm'))

    def test_population_rng_and_cooldowns(self):
        """The odds, limits and waits of the audited caves, wherever the code moves to."""
        wolf, parent = prepare.read(prepare.SOURCE), prepare.read(prepare.PARENT)
        ticker = prepare.method(wolf, 'proc/Ticker()')
        self.assertEqual(ticker.count('prob('), 1)
        self.assertIn('if(prob(18) && !wolfsAround)', ticker)
        self.assertIn('wanderer_remaining_ds = wanderer_holder', ticker)

        out = prepare.method(wolf, 'proc/wolf_out()')
        self.assertIn('\tif(src.total_population)\n', out)
        # Every wolf that comes out leaves the count: one of each sex, or a cub.
        for sex in ('males', 'females', 'cubs'):
            self.assertEqual(out.count(f'src.{sex}--'), 1, sex)
            self.assertNotIn(f'{sex}++', out)
        self.assertLess(out.index('src.males > 0'), out.index('src.males--'))
        self.assertLess(out.index('src.females > 0'), out.index('src.females--'))
        self.assertLess(out.index('else if(src.cubs)'), out.index('src.cubs--'))
        self.assertIn('new/mob/living/simple_animal/hostile/wolf{cub = TRUE}(loc)',
                      prepare.method(wolf, 'proc/process_cub('))

        aggro = prepare.method(wolf, 'proc/aggro()')
        self.assertIn('pick(1, 2, 3)', aggro)
        self.assertIn('aggro_until = world.time + 50', aggro)

        breed = prepare.method(parent, 'proc/reproduction()', prepare.PARENT_CAVE)
        self.assertIn('total_population < 10', breed)
        self.assertIn('if (females && males)', breed)
        self.assertEqual(breed.count('cubs++'), 1)
        self.assertIn('procreate_remaining_ds = procreate_holder', breed)

        update = prepare.method(parent, 'proc/update_cave_population()', prepare.PARENT_CAVE)
        self.assertIn('if (cubs > 0)', update)
        self.assertIn('cub_growth_remaining_ds = 4500', update)
        self.assertEqual([update.count(change) for change in ('cubs--', 'females++', 'males++')], [1, 1, 2])
        self.assertIn('if (prob(50))', update)

        words = prepare.method(parent, 'proc/update_population_description(', prepare.PARENT_CAVE)
        self.assertEqual(words.count('prob(35)'), 2)
        self.assertIn('if(number_flavor <= 0)\n\t\t\tnumber_flavor = total_population', words)
        for waits in ('procreate_holder = 27000', 'wanderer_holder = 18000'):
            self.assertIn(waits, parent)

    def test_white_caves_select_one_matching_adult_per_sex(self):
        source = prepare.read(prepare.SOURCE)
        climate = prepare.method(source, 'set_cavetype()')
        out = prepare.method(source, 'proc/wolf_out()')
        self.assertIn('src.t_climate = "white"', climate)
        self.assertEqual(out.count('if(src.t_climate == "white")'), 2)
        self.assertIn('new /mob/living/simple_animal/hostile/wolf/white(loc)', out)
        self.assertIn('new /mob/living/simple_animal/hostile/wolf/white/female(loc)', out)
        self.assertEqual(out.count('src.males--'), 1)
        self.assertEqual(out.count('src.females--'), 1)
        self.assertNotIn('switch(src.t_climate)', out)

    def test_full_initialization_still_delegates_to_randomizing_parent(self):
        source = prepare.read(prepare.SOURCE)
        full = prepare.method(source, 'full/New()')
        self.assertIn('src.males = 5', full)
        self.assertIn('src.females = 5', full)
        self.assertEqual(full.count('\t..()'), 1)
        new = prepare.method(source, 'New()')
        self.assertIn('src.males = pick(1, 2, 3)', new)
        self.assertIn('src.females = pick(1, 2, 3)', new)
        self.assertLess(new.index('src.set_cavetype()'), new.index('\tTick()'))

    def test_custom_save_checks_exclusion_on_both_export_and_import(self):
        self.assertIn('if (persistence_runtime_var(key))', prepare.read('code/modules/persistence/functions.dm'))
        self.assertIn('if(A.persistence_runtime_var(v))', prepare.read('code/modules/persistence/saving.dm'))
        self.assertIn('if(persistence_runtime_field(object, v))', prepare.read('code/modules/persistence/loading.dm'))

    def test_generated_mutants_each_break_their_named_source_contract(self):
        targets = {'world-scan': 'global scan', 'duplicate-start': 'duplicate start',
                   'missing-stop': 'stop and parent cleanup', 'saved-flag': 'Expected one cave method',
                   'missing-recount': 'population recount', 'baseline': 'Expected one cave method'}
        contract(prepare.production())
        for case, failure in targets.items():
            with self.subTest(case=case), self.assertRaisesRegex((AssertionError, ValueError), failure):
                contract(prepare.production(case))

    def test_historical_control_is_the_pinned_audited_scan(self):
        source = subprocess.check_output(['git', '-C', str(prepare.ROOT), 'show',
                                          f'{prepare.BASE}:{prepare.SOURCE}']).decode().replace('\r\n', '\n')
        self.assertIn('for(var/obj/structure/animalspawner/wolfcave/B in world)', prepare.method(source, 'proc/Tick()'))
        self.assertIn('if(!wolfcave_ticking)', prepare.method(source, 'full/New()'))

    def test_both_species_update_population_after_their_wanderer_logic(self):
        ticker = prepare.method(prepare.read(prepare.SOURCE), 'proc/Ticker()')
        self.assertLess(ticker.index('update_population_description('), ticker.index('if(!src.wanderer_cooldown)'))
        self.assertLess(ticker.index('range(6,src)'), ticker.index('if(prob(18) && !wolfsAround)'))
        self.assertIn('wanderer_remaining_ds = wanderer_holder', ticker)
        self.assertTrue(service(ticker).endswith('\tupdate_cave_population()'))

        bear_source = prepare.read(str(Path(prepare.SOURCE).with_name('bearcave.dm')))
        bear_ticker = prepare.method(bear_source, 'proc/Ticker()', prepare.PARENT_CAVE + '/bearcave')
        self.assertLess(bear_ticker.index('update_population_description('),
                        bear_ticker.index('if(!wanderer_cooldown)'))
        self.assertIn('\t\tif(prob(18))\n\t\t\tbear_out()\n\t\twanderer_cooldown = TRUE', bear_ticker)
        self.assertTrue(service(bear_ticker).endswith('\tupdate_cave_population()'))

    def test_preparation_is_fresh_hashed_and_never_runs_native_tools(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / 'packet'
            manifest = prepare.prepare(output)
            self.assertFalse(manifest['native_executed'])
            self.assertFalse(manifest['compiler_executed'])
            self.assertEqual(manifest['bounds']['map'], [12, 12, 1])
            self.assertEqual(set(manifest['cases']), set(prepare.CASES))
            for case, files in manifest['cases'].items():
                for name, expected in files.items():
                    self.assertEqual(hashlib.sha256((output / case / name).read_bytes()).hexdigest(), expected)
                generated = (output / case / 'production.dm').read_text()
                fixture = (output / case / 'probe.dm').read_text()
                parent = (output / case / 'parent.dm').read_text()
                # The real movable base is not included in this isolated DME.
                # Keep its inherited declaration and the production override.
                self.assertIn('/atom/movable\n\tvar/anchored = FALSE\n', fixture)
                self.assertIn('\tanchored = TRUE\n', parent)
                self.assertEqual(parent.count('fixture_prob(35)'), 2)
                self.assertNotIn('proc/can_dismantle()', parent)
                self.assertIn('sleep(2)', generated)
                self.assertNotIn('sleep(50)', generated)
                if case == 'baseline':
                    self.assertIn('spawn(procreate_holder)', generated)
                    self.assertIn('spawn(wanderer_holder)', generated)
                else:
                    self.assertIn('procreate_remaining_ds = procreate_holder', generated)
                    self.assertIn('wanderer_remaining_ds = wanderer_holder', generated)
                    self.assertIn('cub_growth_remaining_ds = 150', generated)
                self.assertEqual('update_cave_population()' in generated, case != 'baseline')
            self.assertEqual(json.loads((output / 'manifest.json').read_text()), manifest)
            with self.assertRaises(FileExistsError):
                prepare.prepare(output)

    def test_native_fixture_has_lifecycle_oracles_and_closed_port_adapter(self):
        fixture = prepare.read('tests/wolf_cave_ownership/probe.dm')
        for marker in ('list(1, 3, 10)', 'one chain', 'retired sleeper stops',
                       'survivor after first-owner removal', 'late creation',
                       'replacement serviced once', 'Destroy stops sleeper',
                       'native deletion stops sleeper', 'timer excluded from custom save',
                       'cooldown suppresses next roll', 'spawn(150)', 'OpenPort("none")',
                       '/world/OpenPort(port)', '/client/New()', '/world/Error(exception/E)'):
            self.assertIn(marker, fixture)
        self.assertNotIn('shell(', fixture)
        self.assertNotIn('world.Export', fixture)


if __name__ == '__main__':
    unittest.main()

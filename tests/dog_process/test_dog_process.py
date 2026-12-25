"""Offline source translation; this is neither a DM compiler nor native gameplay."""
from pathlib import Path
import hashlib
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
FIXTURE = Path(__file__).with_name('historical-fire.dm')


def fire_body(source):
    match = re.search(r'^/process/dog/fire\(\)\n(.*?)(?=^/|\Z)', source, re.M | re.S)
    if not match:
        raise ValueError('Missing dog fire procedure')
    return match.group(1)


def translate(source):
    # Only these statements are understood. Indentation and continue targets
    # come from the actual DM source; unknown instructions fail closed.
    vocabulary = {
        'try': 'try:',
        'for (current in current_list)': 'for current in ctx.dogs:',
        'if (!isDeleted(current))': 'if not current["deleted"]:',
        'var/mob/living/simple_animal/complex_animal/dog/dog = current': 'dog = current',
        'var/atom/follow_target = dog.following': 'follow_target = dog["following"]',
        'if (follow_target && (QDELETED(follow_target) || !get_turf(follow_target)) && !ecology_animal_frozen(dog))':
            'if follow_target and (dog["follow_deleted"] or not dog["follow_on_map"]) and not dog["frozen"]:',
        'if (dog.walking_to == follow_target)': 'if dog["following_target"]:',
        'SET_LAZY_ON(dog, walking_to, null)': 'dog["walking_to"] = False',
        'dog.following = null': 'dog["following"] = False',
        'if (dog.stat == CONSCIOUS && dog.walking_to && !ecology_animal_frozen(dog))':
            'if dog["conscious"] and dog["walking_to"] and not dog["frozen"]:',
        'if (QDELETED(dog.walking_to) || !isturf(dog.loc) || dog.z != dog.walking_to.z)':
            'if dog["target_deleted"] or not dog["on_turf"] or not dog["same_z"]:',
        'if (QDELETED(dog.walking_to))': 'if dog["target_deleted"]:',
        'if (ismob(dog.walking_to))': 'if dog["target_is_mob"]:',
        'var/mob/M = dog.walking_to': 'M = dog',
        'if (world.time - M.last_movement >= 10)': 'if M["movement_age"] >= 10:',
        'continue': 'continue',
        'var/dist_x = abs(dog.x - dog.walking_to.x)': 'dist_x = ctx.distance(dog, "dx")',
        'var/dist_y = abs(dog.y - dog.walking_to.y)': 'dist_y = ctx.distance(dog, "dy")',
        'if (dist_x > 1 || dist_y > 1 || dog.walking_to != dog.following)':
            'if dist_x > 1 or dist_y > 1 or not dog["following_target"]:',
        'if (abs(dog.x - dog.walking_to.x) > 1 || abs(dog.y - dog.walking_to.y) > 1 || dog.walking_to != dog.following)':
            'if ctx.distance(dog, "dx") > 1 or ctx.distance(dog, "dy") > 1 or not dog["following_target"]:',
        'if (abs(dog.x - dog.walking_to.x) >= 1 || abs(dog.y - dog.walking_to.y) > 1 || dog.walking_to != dog.following)':
            'if ctx.distance(dog, "dx") >= 1 or ctx.distance(dog, "dy") > 1 or not dog["following_target"]:',
        'var/direction = get_dir(dog, dog.walking_to)': 'direction = ctx.get_dir(dog)',
        'var/turf/target = get_step(dog.loc, get_dir(dog, dog.walking_to))':
            'target = ctx.get_step(dog, ctx.get_dir(dog))',
        'var/turf/target = get_step(dog.loc, direction)': 'target = ctx.get_step(dog, direction)',
        'if (target.density)': 'if target["turf_dense"]:',
        'if (!target || target.density)': 'if target is None or target["turf_dense"]:',
        'for (var/obj/S in target)': 'for S in target["objects"]:',
        'if (S.density)': 'if S:',
        # Deliberately wrong control: treat a dense object like a dense turf.
        'if (dense_object_control(target))': 'if any(target["objects"]):',
        'step(dog, get_dir(dog, dog.walking_to))': 'ctx.step(dog, ctx.get_dir(dog))',
        'step(dog, direction)': 'ctx.step(dog, direction)',
        # Deliberately wrong control: step in a direction other than the checked turf.
        'step(dog, NORTH)': 'ctx.step(dog, "NORTH")',
        'else': 'else:',
        'catchBadType(current)': 'ctx.events.append((current["name"], "bad_type"))',
        'dog_mob_list -= current': 'ctx.events.append((current["name"], "remove"))',
        'PROCESS_LIST_CHECK': 'ctx.events.append((current["name"], "list_check"))',
        'PROCESS_TICK_CHECK': 'ctx.events.append((current["name"], "tick_check"))',
        'catch (var/exception/e)': 'except RuntimeError:',
        'catchException(e)': 'ctx.events.append(("exception", "caught"))',
    }
    lines = ['def execute(ctx):']
    for raw in fire_body(source).splitlines():
        instruction = raw.strip()
        if not instruction:
            continue
        if instruction not in vocabulary:
            raise ValueError('Unsupported dog instruction: ' + instruction)
        depth = len(raw) - len(raw.lstrip('\t'))
        if depth < 1 or raw[:depth] != '\t' * depth:
            raise ValueError('Expected DM tab indentation')
        lines.append('    ' * depth + vocabulary[instruction])
    namespace = {}
    exec(compile('\n'.join(lines), '<restricted dog translation>', 'exec'), namespace)
    return namespace['execute']


def dog(name='dog', **changes):
    result = dict(name=name, deleted=False, conscious=True, walking_to=True,
                  frozen=False, target_is_mob=True, movement_age=0, dx=2, dy=0,
                  following=True, following_target=True, follow_deleted=False,
                  follow_on_map=True, turf_dense=False, objects=[], direction='EAST',
                  target_deleted=False, on_turf=True, same_z=True, step_exists=True)
    result.update(changes)
    return result


def trace_details(source, dogs):
    class Context:
        def distance(self, dog, axis):
            self.distances.append((dog['name'], axis))
            return abs(dog[axis])

        def get_dir(self, dog):
            self.directions.append(dog['name'])
            return dog['direction']

        def get_step(self, dog, direction):
            self.checked.append((dog['name'], direction))
            return dog if dog['step_exists'] else None

        def step(self, dog, direction):
            self.stepped.append((dog['name'], direction))
            self.events.append((dog['name'], 'step'))

    ctx = Context()
    ctx.dogs = dogs
    ctx.events = []
    ctx.directions = []
    ctx.distances = []
    ctx.checked = []
    ctx.stepped = []
    translate(source)(ctx)
    return ctx


def trace(source, dogs):
    return trace_details(source, dogs).events


class DogProcessTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.old = FIXTURE.read_text(encoding='utf-8')
        if hashlib.sha256(cls.old.encode('utf-8')).hexdigest() != 'aae8a95f4f35b482a33a3ef656a4f784ee0d7375e5ceed70762f65091bb5135a':
            raise ValueError('Historical dog fixture differs from the reviewed original')
        cls.new = (ROOT / 'code/processes/dog.dm').read_text(encoding='utf-8')

    def assert_parity(self, dogs, expected):
        self.assertEqual(trace(self.old, dogs), expected)
        self.assertEqual(trace(self.new, dogs), expected)

    def test_object_lists_do_not_prevent_step_attempt(self):
        for objects in ([], [False], [True], [False, True, False], [True, True]):
            with self.subTest(objects=objects):
                self.assert_parity([dog(objects=objects)], [
                    ('dog', 'step'), ('dog', 'list_check'), ('dog', 'tick_check')])

    def test_guards_and_scheduler_check_reachability(self):
        dogs = [dog('unconscious', conscious=False), dog('no_target', walking_to=False),
                dog('frozen', frozen=True), dog('in_range', dx=1, dy=1),
                dog('stale_mob', movement_age=10), dog('dense_turf', turf_dense=True),
                dog('deleted', deleted=True), dog('recent', movement_age=9),
                dog('nonmob', target_is_mob=False, movement_age=100),
                dog('different_following', dx=1, dy=1, following_target=False)]
        expected = []
        for name in ('unconscious', 'no_target', 'frozen', 'in_range'):
            expected.extend([(name, 'list_check'), (name, 'tick_check')])
        # The stale-target and dense-turf continues bypass both checks.
        expected.extend([('deleted', 'bad_type'), ('deleted', 'remove'),
                         ('deleted', 'list_check'), ('deleted', 'tick_check')])
        for name in ('recent', 'nonmob', 'different_following'):
            expected.extend([(name, 'step'), (name, 'list_check'), (name, 'tick_check')])
        self.assert_parity(dogs, expected)

    def test_unavailable_follow_releases_only_its_own_movement(self):
        absent = dog('absent', follow_on_map=False, movement_age=30)
        removed = dog('removed', follow_deleted=True, walking_to=False)
        pursuit = dog('pursuit', follow_deleted=True, following_target=False)
        sleeper = dog('sleeper', movement_age=30)
        frozen = dog('frozen', follow_on_map=False, frozen=True)

        result = trace_details(self.new, [absent, removed, pursuit, sleeper, frozen])

        self.assertFalse(absent['following'])
        self.assertFalse(absent['walking_to'])
        self.assertFalse(removed['following'])
        self.assertFalse(pursuit['following'])
        self.assertTrue(pursuit['walking_to'])
        self.assertEqual(result.stepped, [('pursuit', 'EAST')])
        self.assertTrue(sleeper['following'])
        self.assertTrue(frozen['following'])
        self.assertIn(('absent', 'tick_check'), result.events)

    def test_dense_object_suppression_negative_control(self):
        marker = '\t\t\t\t\t\tstep(dog, direction)'
        self.assertEqual(self.new.count(marker), 1)
        mutant = self.new.replace(marker, '\t\t\t\t\t\tif (dense_object_control(target))\n'
                                  '\t\t\t\t\t\t\tcontinue\n' + marker)
        case = [dog(objects=[False, True])]
        expected = trace(self.old, case)
        self.assertEqual(expected[0], ('dog', 'step'))
        self.assertNotEqual(trace(mutant, case), expected)
        self.assertEqual(trace(mutant, case), [])

    def test_cached_direction_preserves_semantics_and_reduces_calls(self):
        dogs = [dog('clear', direction='EAST'),
                dog('dense', turf_dense=True, direction='WEST'),
                dog('unconscious', conscious=False), dog('no_target', walking_to=False),
                dog('frozen', frozen=True), dog('in_range', dx=1, dy=1),
                dog('stale', movement_age=10), dog('deleted', deleted=True)]
        old = trace_details(self.old, dogs)
        new = trace_details(self.new, dogs)
        self.assertEqual(new.events, old.events)
        self.assertEqual(new.checked, old.checked)
        self.assertEqual(new.stepped, old.stepped)
        self.assertEqual(new.checked, [('clear', 'EAST'), ('dense', 'WEST')])
        self.assertEqual(new.stepped, [('clear', 'EAST')])
        self.assertEqual(old.directions, ['clear', 'clear', 'dense'])
        self.assertEqual(new.directions, ['clear', 'dense'])

    def test_wrong_step_direction_negative_control(self):
        marker = 'step(dog, direction)'
        self.assertEqual(self.new.count(marker), 1)
        mutant = self.new.replace(marker, 'step(dog, NORTH)')
        case = [dog(direction='EAST')]
        expected = trace_details(self.old, case)
        actual = trace_details(mutant, case)
        self.assertEqual(actual.events, expected.events)
        self.assertEqual(actual.checked, expected.checked)
        self.assertNotEqual(actual.stepped, expected.stepped)
        self.assertEqual(actual.stepped, [('dog', 'NORTH')])

    def test_short_circuit_distance_parity_and_count(self):
        dogs = [dog(f'{x},{y},{follow}', dx=x, dy=y, following_target=follow)
                for x in (-2, -1, 0, 1, 2)
                for y in (-2, -1, 0, 1, 2)
                for follow in (False, True)]
        old = trace_details(self.old, dogs)
        new = trace_details(self.new, dogs)
        self.assertEqual(new.events, old.events)
        self.assertEqual(new.checked, old.checked)
        self.assertEqual(new.stepped, old.stepped)
        self.assertEqual(len(old.distances), 100)
        self.assertEqual(len(new.distances), 80)
        self.assertEqual(sum(axis == 'dy' for _, axis in new.distances), 30)

    def test_distance_boundary_negative_control(self):
        marker = 'abs(dog.x - dog.walking_to.x) > 1'
        self.assertEqual(self.new.count(marker), 1)
        mutant = self.new.replace(marker, 'abs(dog.x - dog.walking_to.x) >= 1')
        self.assertNotEqual(trace(mutant, [dog(dx=-1, dy=0)]),
                            trace(self.old, [dog(dx=-1, dy=0)]))

    def test_unknown_source_fails_closed(self):
        with self.assertRaisesRegex(ValueError, 'Unsupported dog instruction'):
            translate(self.new.replace('PROCESS_LIST_CHECK', 'unexpected_operation()'))

    def test_deleted_off_turf_wrong_z_and_null_step_guards(self):
        deleted = dog('deleted_target', target_deleted=True, following_target=False)
        off_turf = dog('off_turf', on_turf=False)
        wrong_z = dog('wrong_z', same_z=False)
        null_step = dog('null_step', step_exists=False)
        result = trace_details(self.new, [deleted, off_turf, wrong_z, null_step])
        self.assertFalse(deleted['walking_to'])
        self.assertTrue(off_turf['walking_to'])
        self.assertTrue(wrong_z['walking_to'])
        self.assertTrue(null_step['walking_to'])
        self.assertEqual(result.stepped, [])
        self.assertEqual(result.checked, [('null_step', 'EAST')])


class DogCeaseOrderTests(unittest.TestCase):
    source = (ROOT / 'code/modules/1713/complex_animal/dog.dm').read_text()
    base = '/mob/living/simple_animal/complex_animal/dog/proc/'

    def test_passive_invalidates_attacks_before_mode_refresh_and_stop_keeps_recall(self):
        passive = self.source.split(self.base + 'passive(', 1)[1].split('\n/mob/', 1)[0]
        refresh = passive.index('onModeChange()')
        for earlier in ('attack_mode = -1', 'bite_order_epoch++', 'enemies = list()', 'SET_LAZY(walking_to, following)'):
            self.assertLess(passive.index(earlier), refresh)
        stop = self.source.split(self.base + 'stop(', 1)[1].split('\n/mob/', 1)[0]
        self.assertLess(stop.index('passive()'), stop.index('stop_patrol()'))
        self.assertIn('if (H && !following)\n\t\tfollow(H)', stop)

    def test_stale_callbacks_do_not_shred_and_fresh_defence_still_can(self):
        import sys
        from types import SimpleNamespace as NS
        sys.path.insert(0, str(ROOT / 'tests/save_movement'))
        from source_adapter import project
        actor, target = NS(deleted=False), NS(deleted=False)
        hits = []
        env = dict(src=actor, QDELETED=lambda x: x.deleted, bite_order_epoch=4, client=False,
                   shred=hits.append)
        attempt = project(self.source, self.base + 'bite_if_current', 'H, order_epoch, autonomous_only', env)
        attempt(target, 3, True)
        attempt(target, 3, False)
        self.assertEqual(hits, [])
        attempt(target, 4, False)
        self.assertEqual(hits, [target])
        env['client'] = True
        attempt(target, 4, True)
        target.deleted = True
        attempt(target, 4, False)
        self.assertEqual(hits, [target])

    def test_every_delayed_bite_captures_the_order_epoch(self):
        queue = self.source.split(self.base + 'queue_bite(', 1)[1].split('\n/mob/', 1)[0]
        self.assertIn('PROC_REF(bite_if_current), H, bite_order_epoch, autonomous_only', queue)
        for call in ('queue_bite(H, 20, TRUE)', 'queue_bite(H, rand(2,3))', 'queue_bite(H, 2)'):
            self.assertIn(call, self.source)
        self.assertNotIn('proc/shred, list(H)', self.source)


if __name__ == '__main__':
    unittest.main()

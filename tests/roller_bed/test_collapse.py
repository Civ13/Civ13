"""Exercise roller-bed collapse with projected DM and fake engine effects."""
from pathlib import Path
import sys
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/save_movement'))
from source_adapter import extract, project, read


class RollerBedCollapseTests(unittest.TestCase):
    def attempt_collapse(self, *, distance=1, open_reach=True, occupied=False, tool=None):
        events = []
        actor = SimpleNamespace(
            Adjacent=lambda other: other is actor,
            contents=SimpleNamespace(Find=lambda obj: False),
            MouseDrop_T=lambda obj, user: None,
        )
        floor = object()
        bed = SimpleNamespace(loc=floor, Adjacent=lambda other: distance <= 1 and open_reach)
        env = {
            'usr': actor, 'Adjacent': bed.Adjacent,
            'wall_marking_drag': lambda user, obj, over: False,
            'deferred': lambda delay: events.append(('deferred', delay)) or True,
            'buckled_mob': occupied, 'ishuman': lambda obj: obj is actor,
            'in_range': lambda obj, user: distance <= 1,
            'visible_message': lambda message: events.append(('announced',)),
            'get_turf': lambda obj: obj.loc,
            'create_roller': lambda loc: events.append(('folded', loc)),
            'qdel': lambda obj: events.append(('deleted', obj)),
            'user_unbuckle_mob': lambda user: events.append(('unbuckled', user)),
            'istype': lambda item, type_name: item == type_name,
        }
        source = read('code/game/objects/structures/stool_bed_chair_nest/bed.dm')
        source = source.replace('new/obj/item/roller(get_turf(src))', 'create_roller(get_turf(src))')
        collapse = project(source, '/obj/structure/bed/roller/proc/collapse', 'src, user', env)
        env['collapse'] = lambda user: collapse(bed, user)

        if tool is None:
            shared = read('code/_onclick/drag_drop.dm')
            parent = project(shared, '/atom/MouseDrop', 'src, over', {**env, 'deferred': lambda delay: True})
            env['parent_call'] = lambda: parent(bed, actor)
            declaration = '/obj/structure/bed/roller/MouseDrop'
            args, inputs = 'src, over_object', (bed, actor)
        else:
            env['parent_call'] = lambda: events.append(('parent_attack',))
            declaration = '/obj/structure/bed/roller/attackby'
            args, inputs = 'src, W, user', (bed, tool, actor)
        body = extract(source, declaration).replace('..()', 'parent_call()')
        for type_name in ('/obj/item/weapon/wrench', '/obj/item/stack',
                          '/obj/item/weapon/wirecutters', '/obj/item/roller_holder'):
            body = body.replace(type_name, repr(type_name))
        interact = project(declaration + '()\n' + body, declaration, args, env)
        return interact(*inputs), events, floor, bed, actor

    def test_window_blocks_collapse(self):
        _, events, *_ = self.attempt_collapse(open_reach=False)
        self.assertEqual(events, [])

    def test_drag_and_rack_each_fold_an_empty_bed_once(self):
        for tool in (None, '/obj/item/roller_holder'):
            with self.subTest(tool=tool):
                result, events, floor, bed, _ = self.attempt_collapse(tool=tool)
                self.assertIsNone(result)
                self.assertEqual(events, [('announced',), ('folded', floor),
                                          ('deferred', 0), ('deleted', bed)])

    def test_distant_or_occupied_bed_does_not_collapse(self):
        for settings in ({'distance': 2}, {'occupied': True}):
            with self.subTest(settings=settings):
                result, events, *_ = self.attempt_collapse(**settings)
                self.assertIs(result, False if settings.get('occupied') else None)
                self.assertEqual(events, [])

    def test_rack_on_occupied_bed_only_unbuckles(self):
        result, events, _, _, actor = self.attempt_collapse(tool='/obj/item/roller_holder', occupied=True)
        self.assertIsNone(result)
        self.assertEqual(events, [('unbuckled', actor)])

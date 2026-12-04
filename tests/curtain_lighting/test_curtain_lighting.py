"""Exercise curtain and roof opacity transitions with fake map boundaries."""
import re
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests' / 'save_movement'))
import source_adapter


def toggle_transition():
    source = (ROOT / 'code/game/objects/structures/curtains.dm').read_text()
    body = source.split('/obj/structure/curtain/proc/toggle()\n', 1)[1]
    body = body.split('\n\tif (opacity)\n\t\ticon_state', 1)[0]
    fixture = '/curtain/transition()\n' + body + '\n'
    previous = source_adapter.FIELDS
    try:
        source_adapter.FIELDS += ('opacity',)
        return source_adapter.project(fixture, '/curtain/transition', 'src', {
            'los_invalidate': lambda *args: None,
            'isturf': lambda value: isinstance(value, Turf),
        }, method=True)
    finally:
        source_adapter.FIELDS = previous


class Turf:
    def __init__(self, curtain):
        self.curtain = curtain
        self.cached_opacity = curtain.opacity
        self.visibility_updates = []

    def recalc_atom_opacity(self):
        self.cached_opacity = self.curtain.opacity

    @property
    def has_opaque_atom(self):
        return self.cached_opacity

    def reconsider_lights(self):
        self.visibility_updates.append(self.cached_opacity)


def projected_roof(openings, callbacks):
    source = (ROOT / 'code/game/objects/roof_stuff.dm').read_text()
    source = re.sub(r'/\*.*?\*/', '', source, flags=re.S)
    source = re.sub(r', (/obj/structure/[\w/]+)', r', "\1"', source)
    env = {
        'range': lambda distance, center: openings if distance == 1 and center.loc else [],
        'typed_iter': lambda items, kind: items,
        'get_turf': lambda atom: atom.loc,
        'istype': lambda atom, kind: atom.kind == kind or atom.kind.startswith(kind + '/'),
        'deferred': lambda delay: callbacks.append((delay, roof.roof_overlay.alpha)) or True,
    }
    previous = source_adapter.FIELDS
    try:
        source_adapter.FIELDS += ('is_window_opening', 'has_visible_opening', 'roof_overlay')
        roof = SimpleNamespace(roof_overlay=SimpleNamespace(alpha=127))
        for name, args in (
            ('is_window_opening', 'S'),
            ('has_visible_opening', ''),
            ('update_transparency', 'on=True, recheck_openings=False'),
        ):
            signature = 'src, ' + args if args else 'src'
            proc = source_adapter.project(source, '/obj/roof/proc/' + name, signature,
                                          env.copy(), method=True)
            setattr(roof, name, proc.__get__(roof))
    finally:
        source_adapter.FIELDS = previous

    return roof


class CurtainLightingTests(unittest.TestCase):
    def test_open_and_close_refresh_cached_opacity_before_lights(self):
        curtain = SimpleNamespace(opacity=True)
        turf = curtain.loc = Turf(curtain)
        transition = toggle_transition()
        transition(curtain)
        self.assertFalse(turf.cached_opacity)
        self.assertEqual(turf.visibility_updates, [False])
        transition(curtain)
        self.assertTrue(turf.cached_opacity)
        self.assertEqual(turf.visibility_updates, [False, True])

    def test_nullspace_transition_does_not_require_a_turf(self):
        curtain = SimpleNamespace(opacity=True, loc=None)
        toggle_transition()(curtain)
        self.assertFalse(curtain.opacity)

    def test_roof_refresh_lifecycle_and_toggle_order(self):
        source = (ROOT / 'code/game/objects/structures/curtains.dm').read_text()
        events = []

        class Roof:
            def update_transparency(self, value, recheck_openings=False):
                events.append(('roof', value, recheck_openings))

        class Overlay:
            def __init__(self, name):
                self.name = name

            def update_overlay(self):
                events.append(('overlay', self.name))

        roofs = [Roof(), Roof()]
        overlays = [Overlay('first'), Overlay('second')]
        roof_turf = object()
        curtain = SimpleNamespace(opacity=True, loc=roof_turf, icon_state='closed')

        def detach():
            events.append(('parent',))
            curtain.loc = None

        def nearby_roofs(distance, center):
            if distance == 1 and (center is roof_turf or getattr(center, 'loc', None) is roof_turf):
                return roofs
            return []

        def visible_overlays(distance, owner):
            self.assertEqual(distance, 21)
            self.assertIs(owner, curtain)
            self.assertIs(owner.loc, roof_turf)
            return overlays

        env = {
            'range': nearby_roofs,
            'view': visible_overlays,
            'get_turf': lambda owner: owner.loc,
            'typed_iter': lambda items, kind: items,
            'los_invalidate': lambda *args: events.append(('invalidate',)),
            'isturf': lambda value: False,
            'deferred': lambda delay: events.append(('delay', delay)) or True,
            'parent': lambda: events.append(('parent',)),
        }
        previous = source_adapter.FIELDS
        try:
            source_adapter.FIELDS += ('opacity', 'refresh_nearby_roofs', 'refresh_nearby_lighting_overlays')
            refresh_roofs = source_adapter.project(source, '/obj/structure/curtain/proc/refresh_nearby_roofs',
                                                   'src, transparent, recheck_openings=False', env.copy(), method=True)
            refresh_overlays = source_adapter.project(source, '/obj/structure/curtain/proc/refresh_nearby_lighting_overlays',
                                                      'src', env.copy(), method=True)
            toggle = source_adapter.project(source, '/obj/structure/curtain/proc/toggle',
                                            'src', env.copy(), method=True)
            new_body = source.split('\tNew()\n', 1)[1].split('\n/obj/structure/curtain/open', 1)[0]
            new_body = '\n'.join(line[1:] if line.startswith('\t') else line
                                 for line in new_body.splitlines()).replace('..()', 'parent()')
            new = source_adapter.project('/curtain/new()\n' + new_body + '\n', '/curtain/new',
                                         'src', env.copy(), method=True)
            destroy_body = source_adapter.extract(source, '/obj/structure/curtain/Destroy').replace('..()', 'parent()')
            destroy = source_adapter.project('/curtain/destroy()\n' + destroy_body + '\n',
                                             '/curtain/destroy', 'src', {**env, 'parent': detach}, method=True)
        finally:
            source_adapter.FIELDS = previous

        curtain.refresh_nearby_roofs = refresh_roofs.__get__(curtain)
        curtain.refresh_nearby_lighting_overlays = refresh_overlays.__get__(curtain)
        overlay_updates = [('overlay', 'first'), ('overlay', 'second')]
        new(curtain)
        self.assertEqual(events, [('parent',), ('delay', 1), ('roof', False, False), ('roof', False, False)])
        events.clear()
        curtain.opacity = False
        new(curtain)
        self.assertEqual(events, [('parent',), ('delay', 1), ('roof', True, False), ('roof', True, False)])
        events.clear()
        curtain.opacity = True
        toggle(curtain)
        self.assertEqual(curtain.icon_state, 'open')
        self.assertEqual(events, [('invalidate',), ('roof', True, True), ('roof', True, True)] + overlay_updates)
        events.clear()
        toggle(curtain)
        self.assertEqual(curtain.icon_state, 'closed')
        self.assertEqual(events, [('invalidate',), ('roof', True, True), ('roof', True, True)] + overlay_updates)
        events.clear()
        curtain.opacity = False
        destroy(curtain)
        self.assertIsNone(curtain.loc)
        self.assertEqual(events, overlay_updates + [('parent',), ('roof', True, True), ('roof', True, True)])

    def test_roof_recheck_uses_surviving_visible_openings(self):
        openings = []
        callbacks = []
        roof = projected_roof(openings, callbacks)

        clear = SimpleNamespace(has_opaque_atom=False, recalc_atom_opacity=lambda: None)
        opaque = SimpleNamespace(has_opaque_atom=True, recalc_atom_opacity=lambda: None)
        for kind, opening_turf, roof_turf, initial, expected in (
            (None, None, clear, 127, 255),
            ('window/classic/reinforced', clear, clear, 255, 127),
            ('window/classic/reinforced', clear, clear, 127, 127),
            ('window_frame', clear, clear, 255, 127),
            ('simple_door', clear, clear, 127, 127),
            ('curtain/open', clear, clear, 127, 127),
            ('window/classic', opaque, clear, 127, 255),
            ('window/barrier', clear, clear, 127, 255),
            ('curtain/open', clear, opaque, 127, 255),
            ('curtain/open', clear, None, 127, 127),
        ):
            with self.subTest(kind=kind, opening_turf=opening_turf, roof_turf=roof_turf):
                roof.loc = roof_turf
                roof.roof_overlay.alpha = initial
                openings[:] = [SimpleNamespace(kind='/obj/structure/' + kind, loc=opening_turf)] if kind else []
                callbacks.clear()
                roof.update_transparency(recheck_openings=True)
                self.assertEqual(callbacks, [(1, initial)])
                self.assertEqual(roof.roof_overlay.alpha, expected)


    def test_hand_toggle_rechecks_each_opening_before_changing_roof_alpha(self):
        source = (ROOT / 'code/game/objects/structures/curtains.dm').read_text()
        curtain = SimpleNamespace(opacity=False, icon_state='open', kind='/obj/structure/curtain')
        curtain.loc = Turf(curtain)
        window_turf = SimpleNamespace(has_opaque_atom=False, recalc_atom_opacity=lambda: None)
        window = SimpleNamespace(kind='/obj/structure/window/classic', loc=window_turf)
        callbacks = []
        roof = projected_roof([curtain, window], callbacks)
        roof.loc = SimpleNamespace(has_opaque_atom=False, recalc_atom_opacity=lambda: None)

        env = {
            'range': lambda distance, center: [roof] if distance == 1 and center is curtain else [],
            'get_turf': lambda turf: turf,
            'typed_iter': lambda items, kind: items,
            'los_invalidate': lambda *args: None,
            'isturf': lambda value: isinstance(value, Turf),
            'playsound': lambda *args: None,
            'parent': lambda: None,
        }
        previous = source_adapter.FIELDS
        try:
            source_adapter.FIELDS += ('opacity', 'toggle', 'refresh_nearby_roofs', 'refresh_nearby_lighting_overlays')
            curtain.refresh_nearby_lighting_overlays = lambda: None
            curtain.refresh_nearby_roofs = source_adapter.project(
                source, '/obj/structure/curtain/proc/refresh_nearby_roofs',
                'src, transparent, recheck_openings=False', env.copy(), method=True,
            ).__get__(curtain)
            curtain.toggle = source_adapter.project(
                source, '/obj/structure/curtain/proc/toggle', 'src', env.copy(), method=True,
            ).__get__(curtain)
            hand_body = source_adapter.extract(source, '/obj/structure/curtain/attack_hand').replace('..()', 'parent()')
            click_curtain = source_adapter.project('/curtain/attack_hand()\n' + hand_body + '\n',
                                                   '/curtain/attack_hand', 'src, user', env.copy(), method=True)
        finally:
            source_adapter.FIELDS = previous

        click_curtain(curtain, object())
        self.assertTrue(curtain.opacity)
        self.assertEqual(roof.roof_overlay.alpha, 127, 'Closing one curtain must preserve the view through the window')
        self.assertEqual(callbacks, [(1, 127)])

        window_turf.has_opaque_atom = True
        click_curtain(curtain, object())
        self.assertFalse(curtain.opacity)
        self.assertEqual(roof.roof_overlay.alpha, 127, 'The reopened curtain still provides a view')
        click_curtain(curtain, object())
        self.assertTrue(curtain.opacity)
        self.assertEqual(roof.roof_overlay.alpha, 255, 'Closing the last visible opening must hide the interior')


if __name__ == '__main__':
    unittest.main()

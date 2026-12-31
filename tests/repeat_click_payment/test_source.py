"""Offline checks: paths that sleep in a prompt pay only after re-checking.

A lagged repeat click is processed while the first click's prompt or build
wait sleeps. Each path below used to pay from values read before that sleep,
so two answers could both build or both pay. No BYOND, network or saves.
The mould pour itself has a native case in tests/stone_molds/casting.dm.
"""
from pathlib import Path
import importlib.util
import re
import unittest
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[2]
_spec = importlib.util.spec_from_file_location('repeat_click_adapter', ROOT/'tests/save_movement/source_adapter.py')
adapter = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(adapter)


def read(path):
    return (ROOT/path).read_text(encoding='utf-8')


def proc(path, declaration):
    return adapter.extract(read(path), declaration)


class RepeatClickPayment(unittest.TestCase):
    def test_grille_repair_requires_payment_and_restores_subtype_defaults(self):
        body = proc('code/game/objects/items/stacks/rods.dm', '/obj/item/stack/rods/attack_self')
        branch = body[body.index('\t\tfor (var/obj/structure/grille/G in storey_contents(user.loc, user))'):
                      body.index('\n\telse if (!in_use)')]

        declaration = '/obj/structure/grille/update_icon'
        appearance = proc('code/game/objects/structures/grille.dm', declaration)
        appearance = appearance.replace('initial(icon)', 'G.initial_sheet')
        appearance = re.sub(r'\b(icon|icon_state|intact_icon_state|destroyed|restore_type_icon|swapped_custom_icon|fence_join_style)\b',
                            r'G.\1', appearance)
        update_icon = adapter.project(declaration + '()\n' + appearance, declaration, 'G', {})

        def run(branch_source, available, destroyed, initial_health=10, initial_icon='grille',
                broken_type=False, details=False):
            grilles = [SimpleNamespace(destroyed=value, health=0, density=False, icon_state='broken',
                                       initial_health=initial_health, initial_sheet='intact.dmi',
                                       restore_type_icon=True, swapped_custom_icon=None,
                                       intact_icon_state='grille' if broken_type else initial_icon,
                                       broken_type=broken_type, initial_density=not broken_type,
                                       fence_join_style=None)
                       for value in destroyed]
            for grille in grilles:
                grille.set_broken_opacity = lambda broken: None  # Native fence probe covers sight.
            stock = [available]

            def use(amount):
                if stock[0] < amount:
                    return False
                stock[0] -= amount
                return True

            env = {'user': SimpleNamespace(loc=grilles), 'use': use, 'update_icon': update_icon,
                   'typed_iter': lambda values, _type: values}
            normalized = '\n'.join(line[1:] if line.startswith('\t') else line
                                   for line in branch_source.splitlines())
            # Model BYOND's type/default-value lookups at the engine boundary.
            normalized = normalized.replace('initial(G.health)', 'G.initial_health')
            normalized = normalized.replace('initial(G.density)', 'G.initial_density')
            normalized = normalized.replace('G.update_icon()', 'update_icon(G)')
            normalized = normalized.replace('istype(G, /obj/structure/grille/broken)', 'G.broken_type')
            projection = '/proc/grille_repair_projection()\n' + normalized + '\n'
            adapter.project(projection, '/proc/grille_repair_projection', '', env)()
            if details:
                return stock[0], [(g.health, g.density, g.destroyed, g.icon_state) for g in grilles]
            return stock[0], [not grille.destroyed for grille in grilles]

        self.assertEqual(run(branch, 1, [True, True]), (0, [True, False]))
        self.assertEqual(run(branch, 0, [True, True]), (0, [False, False]))
        self.assertEqual(run(branch, 2, [True, True]), (0, [True, True]))
        self.assertEqual(run(branch, 1, [False, True]), (1, [True, False]))
        fence = read('code/modules/1713/structures.dm').split('/obj/structure/grille/fence\n', 1)[1].split('\n\n', 1)[0]
        self.assertIn('health = 16', fence)
        self.assertIn('icon_state = "fence"', fence)
        self.assertEqual(run(branch, 1, [True], initial_health=16, initial_icon='fence', details=True),
                         (0, [(16, True, False, 'fence')]))
        self.assertEqual(run(branch, 1, [True], initial_icon='grille-b', broken_type=True, details=True),
                         (0, [(10, True, False, 'grille')]))
        # Recreate the former ordering as a negative control: payment failure
        # did not stop the loop, so one rod could restore two broken grilles.
        old = branch.replace('\t\t\t\tif (!use(1))\n\t\t\t\t\treturn TRUE\n', '')
        old = old.replace('\n\t\t\telse\n\t\t\t\treturn TRUE',
                          '\n\t\t\t\tuse(1)\n\t\t\telse\n\t\t\t\treturn TRUE')
        self.assertEqual(run(old, 1, [True, True]), (0, [True, True]))

    def test_slot_machine_jackpot_distinguishes_symbol_from_payout_weight(self):
        source = read('code/game/objects/structures/slotmachine.dm')
        body = proc('code/game/objects/structures/slotmachine.dm', '/obj/machinery/slotmachine/proc/check_win')
        weights = dict((name, int(weight)) for name, weight in re.findall(r'"(\w+)"\s*=\s*(\d+)',
                       re.search(r'var/weights = list\(([^\n]+)\)', source).group(1)))
        self.assertIn('var/weight = weights[slots["1"]]', body)
        condition = re.search(r'if \(([^\n]+)\) //Case of jackpot', body).group(1)
        self.assertIn('prize = jackpot\n\t\t\tjackpot = 0', body)
        operand = re.fullmatch(r'(weight|slots\["1"\]) == "Seven"', condition).group(1)
        def is_jackpot(symbol):
            return (weights[symbol] if operand == 'weight' else symbol) == 'Seven'
        self.assertTrue(is_jackpot('Seven'))
        self.assertFalse(is_jackpot('Diamond'))

    def assert_order(self, body, *tokens):
        last = -1
        for token in tokens:
            index = body.find(token, last + 1)
            self.assertGreater(index, last, f'{token!r} must follow the previous step')
            last = index

    def test_mould_pour_is_exclusive(self):
        body = proc('code/game/objects/structures/blacksmithing/molds.dm', '/obj/item/weapon/clay/mold/attackby')
        self.assert_order(body, 'if (ML.pouring || pouring)', 'player_input(user,', 'if (!can_receive_pour(ML, user))',
                          'amt_to_transfer = min(input,', '\tcapacity += amt_to_transfer')

    def test_vehicle_and_ship_walls_pay_after_prompts(self):
        frames = 'code/modules/1713/machinery/modular_vehicles/frame_parts.dm'
        pay = proc(frames, '/obj/structure/vehicleparts/frame/proc/pay_for_wall')
        for token in ('QDELETED(src)', 'QDELETED(S)', 'S.loc != H', '!within_reach(src, H)',
                      '!wall_side_free(side)', 'return S.use(cost)'):
            self.assertIn(token, pay)
        for path, declaration, cost in ((frames, '/obj/structure/vehicleparts/frame/attackby', 'choice2/10'),
                                        ('code/modules/1713/machinery/modular_vehicles/ships/frame_parts.dm',
                                         '/obj/structure/vehicleparts/frame/ship/attackby', 'choice2/5')):
            with self.subTest(path=path):
                body = proc(path, declaration)
                self.assert_order(body, 'Which type of wall?', f'if (!pay_for_wall(S, H, choice1, {cost}))', 'update_icon()')
                self.assertNotIn('S.amount -=', body)

    def test_engine_steel_is_paid_after_the_wait(self):
        path = 'code/modules/1713/machinery/engines/engines.dm'
        body = proc(path, '/obj/item/weapon/enginemaker/attack_self')
        self.assertNotIn('.amount -=', body)
        self.assertEqual(body.count('if (!enginemaker_pay_steel(H, (enginesize/1000)*'), 11)
        for chunk in body.split('enginesize = input(')[1:]:
            self.assert_order(chunk, 'if (do_after(H,', 'enginemaker_pay_steel(', '= new/obj/structure/engine/')
        pay = proc(path, '/proc/enginemaker_pay_steel')
        self.assertIn('S.can_use(cost)', pay)
        self.assertIn('return S.use(cost)', pay)

    def test_grenade_and_rocket_parts_are_not_reused(self):
        path = 'code/modules/projectiles/ammo_crafting.dm'
        for declaration in ('/obj/item/stack/ammopart/casing/grenade/attackby', '/obj/item/stack/ammopart/casing/booster/attackby'):
            with self.subTest(declaration=declaration):
                body = proc(path, declaration)
                self.assert_order(body, 'WWinput(', '!QDELETED(src) && !QDELETED(W) && W.loc == user && ammo_part_stack_use(W, amount)',
                                  'new resultpath(', 'qdel(src)')
                self.assertNotIn('W.amount -=', body)

    def test_wall_frames_pay_for_a_live_frame(self):
        path = 'code/modules/1713/structures.dm'
        pay = proc(path, '/obj/structure/wallframe/proc/pay_for_build')
        self.assert_order(pay, 'QDELETED(src)', 'W.loc != H', 'return S.use(cost)')
        for declaration in ('/obj/structure/wallframe/attackby', '/obj/structure/wallframe/bamboo/attackby'):
            with self.subTest(declaration=declaration):
                body = proc(path, declaration)
                self.assertNotIn('W.amount -=', body)
                self.assertNotIn('\tqdel(W)\n', body)
                self.assertEqual(body.count('if (do_after('), body.count('&& pay_for_build(W, H, '))

    def test_plastic_pot_plants_fill_one_pot(self):
        path = 'code/game/objects/structures/plant_pots.dm'
        body = proc(path, '/obj/structure/plant_pot/proc/finish_plastic_plant')
        guard = 'if (!(choice in designs) || QDELETED(src) || filled_type || filled || QDELETED(S) || QDELETED(P) || P.loc != user || !Adjacent(user) || !P.use(1))'
        self.assert_order(body, 'WWinput(', guard, 'qdel(S)', 'return',
                          'S.filled_type = /obj/item/stack/material/plastic',
                          'You finish moulding the plastic.', 'qdel(src)')
        for subtype in ('clay/light', 'medium_planter/clay/yellow'):
            with self.subTest(subtype=subtype):
                handler = proc(path, f'/obj/structure/plant_pot/{subtype}/attackby')
                plastic = handler[handler.index('if (istype(W, /obj/item/stack/material/plastic))'):]
                filled = f'new /obj/structure/plant_pot/{subtype}/filled(loc)'
                self.assert_order(plastic, 'if (filled_type || filled)', 'do_after(user, 15, src)',
                                  filled, 'finish_plastic_plant(W, user, S)', 'return')

    def test_plastic_pot_choices_keep_their_appearances(self):
        body = proc('code/game/objects/structures/plant_pots.dm',
                    '/obj/structure/plant_pot/proc/finish_plastic_plant')
        cases = (
            ('Plastic Tree', 'plastic1', "A pot with a plastic, it won't fool anybody but it looks nice."),
            ('Plastic Pine Tree', 'plastic2', "A pot with a plastic pine tree, it won't fool anybody but it looks nice."),
            ('Plastic Palm Tree', 'plastic3', "A pot with a plastic palm tree, it won't fool anybody but it looks nice."),
            ('Plastic Leaf Plant', 'plastic4', "A pot with a plastic leaf plant, it won't fool anybody but it looks nice."),
        )
        for name, suffix, description in cases:
            with self.subTest(name=name):
                self.assertIn(f'if (choice == "{name}")\n\t\tS.icon_state = "[planttype]{suffix}"\n\t\tS.desc = "{description}"', body)

    def test_computer_payments_recheck(self):
        source = read('code/modules/1713/computers/programs.dm')
        bail = proc('code/modules/1713/computers/programs.dm', '/datum/program/bail/program_action')
        self.assert_order(bail, 'Who do you wish to pay the bail for?', 'if (QDELETED(U) || U.bail_price <= 0)',
                          'M.use(U.bail_price/5)', 'U.bail_price = 0')
        repair = proc('code/modules/1713/computers/programs.dm', '/datum/program/swiftfix/program_action')
        self.assert_order(repair, 'Are you sure?', '!M.use(100/5)', 'switch(user.civilization)')
        self.assertNotIn('M.amount-=', bail + repair)
        self.assertIn('/datum/program/bail/program_action', source)


    def test_export_radios_pay_once(self):
        for path, coin in (('code/game/objects/map_metadata/pepelsibirsk.dm', 'rubles'),
                           ('code/game/objects/map_metadata/colonia.dm', 'silvercoin')):
            with self.subTest(path=path):
                source = read(path)
                self.assert_order(source, 'Sell the whole stack for',
                                  'if (exportChoice == "Yes" && !QDELETED(W) && W.loc == user && within_reach(src, user))',
                                  f'new/obj/item/stack/money/{coin}(loc, round(moneyin))', 'qdel(W)')

    def test_research_desk_and_bookcase(self):
        desk = proc('code/modules/1713/researchcost.dm', '/obj/structure/researchdesk/attackby')
        self.assert_order(desk, 'Which category to research?', 'if (QDELETED(W) || W.loc != H)',
                          'map.custom_civs[H.civilization][1] += (moneyin)')
        shelf = read('code/game/objects/structures/bookcase.dm')
        check = proc('code/game/objects/structures/bookcase.dm', '/obj/structure/bookcase/proc/check_research')
        self.assert_order(check, 'sum_i = 0', 'sum_h = 0', 'for (var/obj/item/weapon/book/research/RB in contents)')
        study = proc('code/game/objects/structures/bookcase.dm', '/obj/structure/bookcase/attackby')
        self.assert_order(study, 'if (studying)', 'check_research()', 'studying = TRUE',
                          'var/studied = do_after(', 'studying = FALSE', 'if (studied)')
        self.assertIn('var/tmp/studying = FALSE', shelf)

    def test_bookcase_research_age_windows(self):
        path = 'code/game/objects/structures/bookcase.dm'
        source = read(path)
        world = SimpleNamespace(time=0)
        faction_tracks = {}
        map_state = SimpleNamespace(custom_civs=faction_tracks)
        messages = []
        nomad = SimpleNamespace(civilization='nomads')
        env = {'world': world, 'map': map_state, 'isnull': lambda value: value is None,
               'to_chat': lambda user, message: messages.append((user, message))}
        prefix = '/obj/structure/bookcase/proc/'
        env['research_limit_reached'] = adapter.project(source, prefix + 'research_limit_reached',
                                                        'deadline, track_cap, projected_total, nomad', env)
        blocked_until = adapter.project(source, prefix + 'research_blocked_until',
                                        'projected_total, nomad=None', env)
        env['research_blocked_until'] = blocked_until
        reject_credit = adapter.project(source, prefix + 'anti_abuse',
                                        'user, tech1, tech2, tech3, sum1, sum2, sum3', env)

        study = proc(path, '/obj/structure/bookcase/attackby')
        self.assert_order(study, 'if (user.original_job_title == "Nomad")',
                          'var/blocked_until = research_blocked_until(null, user)',
                          'if (!isnull(blocked_until))', '[(blocked_until-world.time)/600] minutes.',
                          'return', 'var/studied = do_after(')

        # Distinct caps and deadlines catch a window bound to the wrong map fields.
        caps = (19, 35, 65, 95, 105, 125, 178, 195, 225)
        deadlines = (36000, 43200, 86400, 129600, 172800, 216000, 259200, 302400, 345600)
        for stage, (cap, deadline) in enumerate(zip(caps, deadlines), 1):
            if stage > 1:
                setattr(map_state, f'age{stage - 1}_top', cap)
                setattr(map_state, f'age{stage}_timer', deadline)

        for stage, (cap, deadline) in enumerate(zip(caps, deadlines), 1):
            with self.subTest(stage=stage):
                for age in range(1, 10):
                    setattr(map_state, f'age{age}_done', age < stage)
                map_state.ordinal_age = stage - 1
                world.time = deadline - 1
                faction_tracks['nomads'] = [None, cap - 1, cap - 1, cap - 1]
                self.assertIsNone(blocked_until(None, nomad))
                for track in range(1, 4):
                    faction_tracks['nomads'][track] = cap
                    self.assertEqual(blocked_until(None, nomad), deadline)
                    faction_tracks['nomads'][track] = cap - 1
                self.assertIsNone(blocked_until(3 * cap - 1))
                self.assertEqual(blocked_until(3 * cap), deadline)

                world.time = deadline
                self.assertIsNone(blocked_until(3 * cap))
                faction_tracks.clear()  # Expired windows must leave faction data alone.
                self.assertIsNone(blocked_until(None, nomad))

        world.time = deadlines[-1] - 1
        map_state.ordinal_age = 9
        self.assertIsNone(blocked_until(3 * caps[-1]))
        self.assertIsNone(blocked_until(None, nomad))

        # Non-monotonic flags can admit age 1 and age 3 at the same time.
        for age in range(1, 10):
            setattr(map_state, f'age{age}_done', age == 2)
        world.time = 0
        map_state.age2_top = 10
        faction_tracks['nomads'] = [None, 10, 0, 0]
        self.assertEqual(blocked_until(None, nomad), deadlines[2])
        faction_tracks['nomads'] = [None, 19]  # A matching first track short-circuits.
        map_state.age3_timer = deadlines[0] - 1
        self.assertEqual(blocked_until(None, nomad), deadlines[0])
        self.assertIsNone(blocked_until(19))

        map_state.age2_done = False
        self.assertFalse(reject_credit(nomad, 18, 18, 18, 1, 1, 0))
        self.assertEqual(messages, [])
        self.assertTrue(reject_credit(nomad, 18, 18, 18, 1, 1, 1))
        self.assertEqual(len(messages), 1)
        self.assertIn('This holds too much information', messages[0][1])

    def test_bookcase_research_credits_and_rejections(self):
        source = read('code/game/objects/structures/bookcase.dm')
        research_source = read('code/modules/1713/research.dm')
        attack = adapter.extract(source, '/obj/structure/bookcase/attackby')
        start = attack.index('\t\t\tif (user.civilization != null')
        end = attack.index('\n\t\t\tuser.adaptStat', start)
        body = '\n'.join(line[2:] if line.startswith('\t\t') else line
                         for line in attack[start:end].splitlines())
        fixture = '/fixture/credit()\n' + body + '\n\treturn TRUE\n'

        class DMList:
            def __init__(self, values):
                self.values = list(values)

            def __getitem__(self, index):
                return self.values[index - 1]

            def __setitem__(self, index, value):
                self.values[index - 1] = value

        old_fields = adapter.FIELDS
        try:
            named_factions = 'abcdef'
            adapter.FIELDS += ('sum_i', 'sum_m', 'sum_h', 'anti_abuse', 'credit_research',
                               *(f'civ{letter}_research' for letter in named_factions))
            for faction in (*named_factions, 'custom'):
                has_named_pool = faction in named_factions
                rejections = (None, 1, 2) if has_named_pool else (None, 1)
                for reject in rejections:
                    with self.subTest(faction=faction, rejected_call=reject):
                        custom = DMList([10, 20, 30])
                        named = {letter: DMList([100, 200, 300]) for letter in named_factions}
                        world_map = SimpleNamespace(custom_civs={faction: custom},
                                                    **{f'civ{key}_research': value for key, value in named.items()})
                        calls = []
                        messages = []
                        shelf = SimpleNamespace(sum_i=1, sum_m=2, sum_h=3)
                        def anti_abuse(*args):
                            calls.append(args[1:])
                            return len(calls) == reject
                        shelf.anti_abuse = anti_abuse
                        env = {'map': world_map, 'to_chat': lambda *args: messages.append(args),
                               'isnull': lambda value: value is None,
                               **{f'civname_{letter}': letter for letter in named_factions}}
                        pick_pool = adapter.project(research_source, '/obj/map_metadata/proc/named_civilization_research',
                                                    'src, civilization', env.copy(), method=True)
                        world_map.named_civilization_research = lambda civilization: pick_pool(world_map, civilization)
                        helper = adapter.project(source, '/obj/structure/bookcase/proc/credit_research',
                                                 'src, user, research', env.copy(), method=True)
                        shelf.credit_research = lambda user, research: helper(shelf, user, research)
                        credit = adapter.project(fixture, '/fixture/credit', 'src, user', env.copy(), method=True)
                        result = credit(shelf, SimpleNamespace(civilization=faction))
                        self.assertEqual(result, None if reject else True)
                        self.assertEqual(custom.values, [10, 20, 30] if reject == 1 else [11, 22, 33])
                        for letter, pool in named.items():
                            credited = letter == faction and reject is None
                            self.assertEqual(pool.values, [101, 202, 303] if credited else [100, 200, 300])
                        expected_calls = [(10, 20, 30, 1, 2, 3)]
                        if has_named_pool and reject != 1:
                            expected_calls.append((100, 200, 300, 1, 2, 3))
                        self.assertEqual(calls, expected_calls)
                        self.assertEqual((shelf.sum_i, shelf.sum_m, shelf.sum_h),
                                         (None, None, None) if reject else (1, 2, 3))
                        self.assertFalse(messages)
        finally:
            adapter.FIELDS = old_fields

    def test_bookcase_counts_only_completed_books_in_their_research_track(self):
        source = read('code/game/objects/structures/bookcase.dm')
        research_source = read('code/modules/1713/research.dm')
        track = adapter.project(research_source, '/proc/research_book_track', 'subject', {})
        old_fields = adapter.FIELDS
        try:
            adapter.FIELDS += ('sum_i', 'sum_m', 'sum_h', 'current_research')
            tally = adapter.project(
                source, '/obj/structure/bookcase/proc/check_research', 'src',
                {'map': SimpleNamespace(civilizations=True, tribes=False),
                 'research_book_track': track,
                 'typed_iter': lambda things, path: (item for item in things if item.path == path)},
                method=True,
            )
        finally:
            adapter.FIELDS = old_fields

        book_path = '/obj/item/weapon/book/research'
        cases = (
            ('industry', 1), ('philosophy', 1), ('gunpowder', 2), ('fencing', 2),
            ('archery', 2), ('medicine', 3), ('anatomy', 3), ('unknown', None),
            ('none', None), ('Medicine', None), (None, None),
        )
        for subject, slot in cases:
            with self.subTest(subject=subject):
                contents = [
                    SimpleNamespace(path=book_path, completed=SimpleNamespace(len=1), k_class=subject, k_level=7),
                    SimpleNamespace(path=book_path, completed=SimpleNamespace(len=0), k_class='industry', k_level=100),
                    SimpleNamespace(path='/obj/item/weapon/book'),
                ]
                shelf = SimpleNamespace(contents=contents, sum_i=99, sum_m=99, sum_h=99, current_research=99)
                tally(shelf)
                self.assertEqual((shelf.sum_i, shelf.sum_m, shelf.sum_h),
                                 tuple(7 if index == slot else 0 for index in (1, 2, 3)))
                self.assertEqual(shelf.current_research, 7 if slot else 0)

    def test_research_book_subject_picker_rechecks_book_and_era_after_prompt(self):
        path = 'code/modules/1713/research.dm'
        write = proc(path, '/obj/item/weapon/book/research/attack_self')
        choice = write.index('var/choice = pick_option(')
        rows = re.findall(r'picker_option\("([^"]+)"', write[:choice])
        self.assertEqual(rows, ['Industry', 'Anatomy', 'Fencing', 'Archery',
                                'Gunpowder', 'Medicine', 'Philosophy'])
        self.assertIn('if (map.ordinal_age >= 3)\n\t\t\tsubjects += list(picker_option("Gunpowder"', write[:choice])
        gate = write[choice:write.index('var/modif', choice)]
        for check in ('!choice', 'QDELETED(src)', 'user.get_active_hand() != src',
                      'completed.len', 'choice == "Gunpowder" && map.ordinal_age < 3'):
            self.assertIn(check, gate)
        self.assertNotIn('WWinput(', write[:choice])

    def test_individual_research_book_credits_custom_and_named_pools(self):
        source = read('code/modules/1713/research.dm')
        attack = adapter.extract(source, '/obj/item/weapon/book/research/attackby')
        start = attack.index('\t\t\tvar/research_track = research_book_track(k_class)')
        end = attack.index('\n\t\t\tto_chat(user, "You finish studying', start)
        body = '\n'.join(line[2:] if line.startswith('\t\t') else line
                         for line in attack[start:end].splitlines())
        fixture = '/fixture/credit()\n' + body
        names = {f'civname_{letter}': letter for letter in 'abcdef'}
        pool_fields = tuple(f'civ{letter}_research' for letter in 'abcdef')
        world_map = SimpleNamespace(availablefactions=SimpleNamespace(len=3))
        env = {'map': world_map, 'alive_civilians': SimpleNamespace(len=18),
               'isnull': lambda value: value is None, 'to_chat': lambda *_: None}
        old_fields = adapter.FIELDS
        try:
            adapter.FIELDS += pool_fields
            pick_pool = adapter.project(source, '/obj/map_metadata/proc/named_civilization_research',
                                        'src, civilization', names, method=True)
        finally:
            adapter.FIELDS = old_fields
        world_map.named_civilization_research = lambda civilization: pick_pool(world_map, civilization)
        env['research_book_track'] = adapter.project(source, '/proc/research_book_track', 'subject', {})
        credit = adapter.project(fixture, '/fixture/credit', 'user, k_class, k_level', env)

        names['civname_f'] = 'a'  # Duplicate names retain the first named pool.
        names['civname_e'] = 'renamed'
        cases = [('a', 'civa_research', kind, slot) for kind, slot in (
            ('anatomy', 3), ('medicine', 3), ('fencing', 2), ('archery', 2), ('gunpowder', 2),
            ('philosophy', 1), ('industry', 1), ('unknown', None),
        )]
        cases += [('renamed', 'cive_research', 'industry', 1), ('custom', None, 'industry', 1)]
        for faction, named_field, kind, slot in cases:
            with self.subTest(faction=faction, kind=kind):
                world_map.availablefactions.len = 3 if named_field else 0
                world_map.custom_civs = {faction: dict.fromkeys((1, 2, 3), 10)}
                for field in pool_fields:
                    setattr(world_map, field, dict.fromkeys((1, 2, 3), 100))
                credit(SimpleNamespace(civilization=faction), kind, 36)
                self.assertEqual(world_map.custom_civs[faction],
                                 {i: 10 + (4 if i == slot else 0) for i in (1, 2, 3)})
                for field in pool_fields:
                    self.assertEqual(getattr(world_map, field),
                                     {i: 100 + (6 if field == named_field and i == slot else 0) for i in (1, 2, 3)})

    def test_roulette_brick_wall_and_trench(self):
        roulette = proc('code/game/objects/structures/roulette_table.dm', '/obj/structure/roulette/attackby')
        self.assert_order(roulette, 'Where do you want to place your bet?', 'if (betchoice && !spinning && can_bet)',
                          'if (!QDELETED(I) && I.loc == user)', 'current_bets += ')
        wall = proc('code/game/objects/covers_types/covers_buildable.dm', '/obj/covers/brick_wall/incomplete/attackby')
        self.assert_order(wall, 'What type of wall?', 'if (QDELETED(src) || QDELETED(W) || W.loc != user)', 'new /obj/covers/brick_wall(loc)')
        trench_path = 'code/modules/1713/trench.dm'
        trench = proc(trench_path, '/turf/floor/trench/attackby')
        wet = proc(trench_path, '/turf/floor/trench/flooded/attackby')
        guard = proc(trench_path, '/turf/floor/trench/proc/trench_can_work')
        self.assert_order(trench, 'var/choice = WWinput', 'type == start_type && trench_can_work(user, C, admission)',
                          'qdel(C)', 'check_filling()')
        self.assertIn('QDELETED(tool) || tool.loc != H || H.get_active_hand() != tool', guard)
        self.assertIn('persistence_admission_changed(admission)', guard)
        self.assertIn('..()', wet)
        self.assertNotIn('qdel(C)', wet)

    def test_market_programs_and_vendor(self):
        programs = read('code/modules/1713/computers/programs.dm')
        bank = proc('code/modules/1713/computers/programs.dm', '/datum/program/junglebank/program_action')
        self.assert_order(bank, 'map.globalmarketplace[tcode][7] != 1', 'map.marketplaceaccounts[user.name] -= cost')
        self.assert_order(bank, 'Are you sure you want to sell', 'map.globalmarketplace[tcode][2] != user',
                          'map.marketplaceaccounts[user.name] += cost')
        self.assertEqual(programs.count('QDELETED(ST) || user.get_active_hand() != ST)'), 2)
        self.assertEqual(programs.count('QDELETED(M) || user.get_active_hand() != M)'), 2)
        vendor = proc('code/game/objects/structures/vending/vending_sales.dm', '/obj/structure/vending/sales/attackby')
        # The price is asked while the seller still holds the item; the listing
        # is made only if they still hold it at the stall afterwards.
        self.assert_order(vendor, 'What price do you want to set',
                          'QDELETED(W) || W.loc != user || !in_range(src, user)', 'return add_product(W, inputp, user)')

    def test_mines_shells_and_printing_press(self):
        grenades = read('code/game/objects/items/weapons/grenades/grenade.dm')
        self.assertEqual(grenades.count('if (!QDELETED(src) && loc == user)'), 2)
        for declaration in ('/obj/item/weapon/grenade/secondary_attack_self',
                            '/obj/item/weapon/grenade/antitank/proc/place_as_antitank_mine'):
            with self.subTest(declaration=declaration):
                body = proc('code/game/objects/items/weapons/grenades/grenade.dm', declaration)
                self.assert_order(body, 'if (do_after(user,', 'if (!QDELETED(src) && loc == user)', 'BT = new', 'qdel(src)')
        for subtype in ('n75', 'type99'):
            body = proc('code/game/objects/items/weapons/grenades/grenade.dm',
                        f'/obj/item/weapon/grenade/antitank/{subtype}/secondary_attack_self')
            self.assertIn('return place_as_antitank_mine(user)', body)
        placement = proc('code/game/objects/items/weapons/grenades/grenade.dm',
                         '/obj/item/weapon/grenade/antitank/proc/place_as_antitank_mine')
        self.assert_order(placement, 'if (secondary_action)', 'WWinput(', 'if (inp == "Yes")',
                          'if (do_after(user, 60, src))', 'if (!QDELETED(src) && loc == user)',
                          'BT = new', 'BT.origin = src.type', 'SET_LAZY(firer, user)', 'qdel(src)')
        shells = proc('code/modules/projectiles/ammo_crafting.dm', '/obj/item/stack/ammopart/casing/tank/attack_self')
        self.assert_order(shells, 'if (crafting_shells)', 'crafting_shells = TRUE', 'Which type of shell',
                          'if (QDELETED(src) || loc != user)', 'new/obj/item/cannon_ball/shell/tank', 'crafting_shells = FALSE\n\t\tto_chat', 'qdel(src)')
        source = 'code/modules/1713/production.dm'
        press = proc(source, '/obj/structure/printingpress/attackby')
        self.assertIn('return insert_press_book_or_map(W, user)', press)
        insert = proc(source, '/obj/structure/printingpress/proc/insert_press_book_or_map')
        self.assert_order(insert, 'Add to original or copy?', 'choice == "Cancel"', 'QDELETED(document)',
                          'document.loc != user', 'if (slot.len)', 'slot += document', 'user.transfer_held_item_to')

class PlantPotCinchona(unittest.TestCase):
    """Exercise the shared planting body with an injected wait boundary."""

    def plant(self, pot, item, actor, wait, mutation=None):
        body = proc('code/game/objects/structures/plant_pots.dm',
                    '/obj/structure/plant_pot/proc/plant_cinchona')
        if mutation:
            body = mutation(body)
        # Adapt engine-only icons, typepaths, interpolation and implicit src fields.
        body = re.sub(r'to_chat\(user, "[^\n]*"\)', 'to_chat(user)', body)
        body = body.replace('filled_type || filled', 'src.filled_type || src.filled')
        body = body.replace("icon = 'icons/obj/flora/filled_plantpots.dmi'", 'src.icon = "filled"')
        body = body.replace('icon_state = "[planttype]cinchona"', 'src.icon_state = "cinchona"')
        body = body.replace('desc = "A pot with a cinchona plant."', 'src.desc = "cinchona"')
        body = body.replace('filled_type = /obj/item/weapon/reagent_containers/food/snacks/grown/cinchona',
                            'src.filled_type = "cinchona"')
        source = '/proc/plant_projection()\n' + body + '\n'
        env = {'to_chat': lambda *_: None, 'do_after': wait,
               'QDELETED': lambda obj: obj.deleted,
               'qdel': lambda obj: setattr(obj, 'deleted', True),
               # The pot records the plant (and its remaining quinine) before deleting it.
               'record_potted_cinchona': lambda _plant: setattr(pot, 'filled_type', 'cinchona')}
        return adapter.project(source, '/proc/plant_projection', 'src, W, user', env)(pot, item, actor)

    def test_both_pots_use_shared_planting_and_recheck_after_wait(self):
        source = read('code/game/objects/structures/plant_pots.dm')
        for subtype in ('clay/light', 'medium_planter/clay/yellow'):
            body = adapter.extract(source, '/obj/structure/plant_pot/' + subtype + '/attackby')
            self.assertIn('&& plant_cinchona(W, user)', body)

        actor = object()
        def fresh():
            return (SimpleNamespace(filled_type=None, filled=False, deleted=False),
                    SimpleNamespace(loc=actor, deleted=False))

        pot, item = fresh()
        self.assertTrue(self.plant(pot, item, actor, lambda *_: True))
        self.assertEqual(pot.filled_type, 'cinchona')
        self.assertTrue(item.deleted)

        pot, item = fresh()
        self.assertFalse(self.plant(pot, item, actor, lambda *_: False))
        self.assertIsNone(pot.filled_type)
        self.assertFalse(item.deleted)

        for attribute, value in (('filled_type', 'other plant'), ('filled', True)):
            with self.subTest(concurrent=attribute):
                pot, item = fresh()
                def competing_fill(*_):
                    setattr(pot, attribute, value)
                    return True
                self.assertTrue(self.plant(pot, item, actor, competing_fill))
                self.assertEqual(getattr(pot, attribute), value)
                self.assertFalse(item.deleted)
                # The previous code overwrote the concurrent fill and paid twice.
                old = lambda body: body.replace(
                    '\tif (QDELETED(src) || filled_type || filled || QDELETED(W) || W.loc != user)\n\t\treturn TRUE\n', '')
                pot, item = fresh()
                self.plant(pot, item, actor, competing_fill, mutation=old)
                self.assertTrue(item.deleted)
                self.assertEqual(pot.filled_type, 'cinchona')

        for stale in ('pot', 'item', 'moved'):
            with self.subTest(stale=stale):
                pot, item = fresh()
                def invalidate(*_):
                    if stale == 'pot':
                        pot.deleted = True
                    elif stale == 'item':
                        item.deleted = True
                    else:
                        item.loc = None
                    return True
                self.assertTrue(self.plant(pot, item, actor, invalidate))
                self.assertIsNone(pot.filled_type)

        pot, item = fresh()
        pot.filled_type = 'already occupied'
        self.assertTrue(self.plant(pot, item, actor, lambda *_: self.fail('should not wait')))
        self.assertFalse(item.deleted)


class RouletteSettlement(unittest.TestCase):
    """Execute the production settlement and collection bodies with inert engine seams."""

    class Bet(list):
        def __getitem__(self, index):
            return super().__getitem__(index - 1)

        def __setitem__(self, index, value):
            super().__setitem__(index - 1, value)

    def settle(self, bets, number=7, color='black', half='1 to 18', dozen='1st 12', odd_even='odd', mutation=None):
        body = proc('code/game/objects/structures/roulette_table.dm', '/obj/structure/roulette/proc/process_wins')
        if mutation:
            body = mutation(body)
        # Preserve the nested DM list record; translate only the list API boundary.
        body = body.replace('unclaimed += list(L)', 'unclaimed.append(L)')
        body = body.replace('current_bets.len', 'len(current_bets)')
        body += '\n\treturn (current_bets, can_bet)\n'
        source = '/proc/roulette_settlement()\n' + body
        env = {'typed_iter': lambda values, _type: values, 'num2text': str}
        run = adapter.project(source, '/proc/roulette_settlement',
                              'current_bets, win_number, win_color, win_half, win_3rd, win_odd_even', env)
        return run([self.Bet(bet) for bet in bets], number, color, half, dozen, odd_even)

    def collect(self, bets, user, mutation=None):
        body = proc('code/game/objects/structures/roulette_table.dm', '/obj/structure/roulette/attack_hand')
        if mutation:
            body = mutation(body)
        body = body.replace('new/obj/item/weapon/roulette/chip(loc)', 'new_chip(loc)')
        body = body.replace('newlist += list(L)', 'newlist.append(L)')
        body = body.replace('newlist.Add(L)', 'newlist.extend(L)')
        body = body.replace('current_bets.len', 'len(current_bets)')
        body += '\n\treturn (current_bets, can_bet)\n'
        source = '/proc/roulette_collection()\n' + body
        env = {'typed_iter': lambda values, _type: values, 'to_chat': lambda *_: None,
               'new_chip': lambda _loc: SimpleNamespace(value=0), 'TRUE': True, 'FALSE': False}
        run = adapter.project(source, '/proc/roulette_collection', 'current_bets, H, loc, can_bet', env)
        return run(bets, user, None, False)

    def test_payouts_zero_losses_and_empty_table(self):
        cases = [('black', 20), ('1 to 18', 20), ('odd', 20), ('1st 12', 30), ('7', 360)]
        for choice, expected in cases:
            with self.subTest(choice=choice):
                remaining, can_bet = self.settle([['a', choice, 10]])
                self.assertEqual(remaining, [['a', 'won', expected]])
                self.assertFalse(can_bet)
        self.assertEqual(self.settle([['a', 'red', 10]]), ([], True))
        self.assertEqual(self.settle([]), ([], True))
        remaining, can_bet = self.settle([['a', '0', 5], ['b', 'odd', 5]],
                                         number=0, color='green', half=None, dozen=None, odd_even=None)
        self.assertEqual(remaining, [['a', 'won', 180]])
        self.assertFalse(can_bet)
        # Negative control: the old two-times branch swallowed dozen bets.
        old = lambda body: body.replace('win_half == L[2] || win_odd_even',
                                        'win_half == L[2] || win_3rd == L[2] || win_odd_even')
        self.assertEqual(self.settle([['a', '1st 12', 10]], mutation=old)[0][0][3], 20)
        old_losses = lambda body: body.replace('current_bets = unclaimed', 'current_bets = current_bets')
        self.assertFalse(self.settle([['a', 'red', 10]], mutation=old_losses)[1])

    def test_collection_preserves_other_players_nested_claims(self):
        class Actor:
            def __init__(self):
                self.chips = []
            def put_in_any_hand_if_possible(self, chip, *_):
                self.chips.append(chip.value)
        first, second = Actor(), Actor()
        remaining, can_bet = self.settle([[first, 'black', 10], [second, '1st 12', 5],
                                          [first, 'red', 8]])
        self.assertFalse(can_bet)
        pending, can_bet = self.collect(remaining, first)
        self.assertEqual(first.chips, [20])
        self.assertEqual(pending, [[second, 'won', 15]])
        self.assertFalse(can_bet)
        final, can_bet = self.collect(pending, second)
        self.assertEqual(second.chips, [15])
        self.assertEqual(final, [])
        self.assertTrue(can_bet)
        # DM Add(L) expands a list argument instead of retaining the record.
        old = lambda body: body.replace('newlist += list(L)', 'newlist.Add(L)')
        broken, _ = self.collect(remaining, first, mutation=old)
        self.assertNotEqual(broken, [[second, 'won', 15]])

    def test_safe_charges_space_only_after_an_admitted_hand_transfer(self):
        path = 'code/game/objects/structures/safe.dm'
        safe = (ROOT / path).read_text(encoding='utf-8')
        store = safe.split('/obj/structure/safe/attackby(', 1)[1].split('obj/structure/safe/ex_act', 1)[0]
        guard = store.index('!actor.transfer_held_item_to(I, src)')
        charge = store.index('space += I.w_class')
        self.assertLess(store.index('I.w_class + space <= maxspace'), guard)
        self.assertLess(guard, charge)
        self.assertIn('return', store[guard:charge])
        self.assertNotIn('user.drop_item()', store)
        self.assertNotIn('I.loc = src', store)

    def test_safe_topic_guards_entry_waits_and_retrieve(self):
        safe = (ROOT / 'code/game/objects/structures/safe.dm').read_text(encoding='utf-8')
        topic = safe.split('/obj/structure/safe/Topic(', 1)[1].split('\n/obj/structure/safe/attackby(', 1)[0]
        self.assertIn('if (..())\n\t\treturn', topic)
        entry = topic.split('var/mob/living/human/user = usr', 1)[0]
        for guard in ('!ishuman(usr)', 'usr.incapacitated()', 'usr.restrained()', '!within_reach(src, usr)'):
            self.assertIn(guard, entry)
        for branch in ('href_list["combination"]', 'href_list["listen"]'):
            block = topic.split(branch, 1)[1].split('\n\t\treturn', 1)[0]
            wait = block[block.index('do_after('):block.index('updateUsrDialog()')]
            for guard in ('!QDELETED(src)', '!QDELETED(user)', '!user.incapacitated()', '!user.restrained()', 'within_reach(src, user)'):
                self.assertIn(guard, wait)
        retrieve = topic.split('if (href_list["retrieve"])', 1)[1]
        for guard in ('!QDELETED(P)', 'P.loc == src', 'within_reach(src, user)'):
            self.assertIn(guard, retrieve)

    def test_pepelsibirsk_trader_topic_validates_state_and_item_index(self):
        trader = (ROOT / 'code/modules/1713/pepelsibirsk_traders.dm').read_text(encoding='utf-8')
        topic = trader.split('/mob/living/simple_animal/pepelsibirsk_trader/Topic(', 1)[1].split('\n// ===', 1)[0]
        cast = topic.index('var/mob/living/human/H = usr')
        for guard in ('!ishuman(usr)', 'src.stat != CONSCIOUS'):
            self.assertIn(guard, topic[:cast])
        buy = topic.index('if (href_list["buy"])')
        for guard in ('H.stat != CONSCIOUS', 'H.incapacitated()', 'H.restrained()', '!within_reach(src, H, 2)'):
            self.assertIn(guard, topic[cast:buy])
        self.assertIn('if (!isnum(item_id) || round(item_id) != item_id || item_id < 1 || item_id > products.len)', topic[buy:])
        buy_body = topic[buy:]
        tokens = (
            '!picked_path || !ispath(picked_path) || !isnum(products[picked_path]) || products[picked_path] <= 0',
            '!isnum(picked_price) || picked_price <= 0',
            'var/to_deduct = picked_price',
            'products[picked_path]--',
            'if (ispath(picked_path, /obj/item))',
            'H.put_in_hands(bought_item)',
            'else\n\t\t\tnew_item = new picked_path(get_turf(H))',
        )
        last = -1
        for token in tokens:
            idx = buy_body.find(token, last + 1)
            self.assertGreater(idx, last, f'{token!r} must follow the previous step')
            last = idx
        death = trader.split('/mob/living/simple_animal/pepelsibirsk_trader/death()', 1)[1].split('\n/mob/living/', 1)[0]
        self.assertIn('if (!isnum(products[product_key]) || products[product_key] <= 0)', death)
        shop = trader.split('/mob/living/simple_animal/pepelsibirsk_trader/proc/show_shop(', 1)[1].split('\n/mob/living/', 1)[0]
        self.assertIn('if (!isnum(products[item_path]) || products[item_path] <= 0 || !isnum(prices[item_path]) || prices[item_path] <= 0)', shop)
        self.assertIn('var/atom/movable/item_proto = item_path', shop)
        self.assertNotIn('new item_path', shop)


if __name__ == '__main__':
    unittest.main()

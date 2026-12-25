"""Source-level checks for the turret panel's asynchronous autoload transaction."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TURRET = Path('code/modules/1713/siege/turret.dm')
CANNON = Path('code/modules/1713/siege/piece.dm')


def entry(source, name):
    return source.split(name, 1)[1].split('\n/', 1)[0]


class TurretAutoloadTest(unittest.TestCase):
    def setUp(self):
        self.source = (ROOT / TURRET).read_text(encoding='utf-8')
        self.topic = entry(self.source, '/obj/structure/turret/Topic(')
        # The panel's breech button works through cycle_breech(), which the HUD shares.
        self.breech = entry(self.source, '/obj/structure/turret/proc/cycle_breech(')

    def test_busy_guard_precedes_unload_and_delay_claim(self):
        guard = 'if (istype(A) && A.is_loading)'
        self.assertIn(guard, self.breech)
        self.assertLess(self.breech.index(guard), self.breech.index('C.loaded -= S'))
        self.assertLess(self.breech.index('A.is_loading = TRUE'), self.breech.index('finish_autoload(A, user, loadable)'))

    def test_panel_answers_only_the_seated_gunner(self):
        guard = 'if (!user || user != gunner || user.stat != CONSCIOUS)\n\t\treturn FALSE'
        self.assertIn(guard, self.topic)
        self.assertLess(self.topic.index(guard), self.topic.index('switch_weapon()'))
        self.assertIn('cycle_breech(user)', self.topic)
        self.assertIn('(user != gunner && user != loader)', self.breech)

    def test_cancelled_and_empty_attempts_share_cleanup_without_releasing_early(self):
        self.assertIn('/proc/finish_autoload(', self.source)
        finish = entry(self.source, '/proc/finish_autoload(')
        choose = entry(self.source, '/proc/choose_autoload_shell(')
        self.assertIn('var/did_load = choose_autoload_shell(cannon, actor, loadable)\n'
                      '\tif (QDELETED(cannon))\n\t\treturn\n\tcannon.is_loading = FALSE', finish)
        self.assertIn('if (!loadable.len)\n', choose)
        self.assertIn('= WWinput(actor,', choose)
        self.assertIn('if (!istype(chosen) || QDELETED(chosen) || !(chosen in loadable))\n\t\treturn FALSE', choose)
        self.assertNotIn('is_loading = FALSE', choose)

    def test_selection_rechecks_custody_before_committing_shell(self):
        self.assertIn('/proc/choose_autoload_shell(', self.source)
        choose = entry(self.source, '/proc/choose_autoload_shell(')
        expected = ('= WWinput(actor,',
                    'cannon.loaded.len >= cannon.max_loaded',
                    'rack.storage != storage || !(rack in range(1, src))',
                    'if (!chosen.persistence_set_loc(src))\n\t\treturn FALSE',
                    'cannon.loaded += chosen')
        indexes = [choose.index(anchor) for anchor in expected]
        self.assertEqual(indexes, sorted(indexes))

    def test_success_updates_existing_panel_only_after_releasing_busy_flag(self):
        self.assertIn('/proc/finish_autoload(', self.source)
        finish = entry(self.source, '/proc/finish_autoload(')
        render = entry(self.source, '/proc/do_html(')
        interact = entry(self.source, '/obj/structure/turret/ui_interact(')
        self.assertIn('if (did_load && !QDELETED(src))', finish)
        self.assertLess(finish.index('cannon.is_loading = FALSE'), finish.index('GLOB.nanomanager.update_uis(src)'))
        self.assertNotIn('do_html(', finish)
        self.assertIn('do_html(viewer, ui_key, ui, force_open)', interact)
        self.assertIn('ui_key = ui_key, ui = ui, force_open = force_open', render)

    def test_in_flight_loader_flag_is_not_persisted(self):
        cannon = (ROOT / CANNON).read_text(encoding='utf-8')
        self.assertIn('var/tmp/is_loading = FALSE', cannon)
        self.assertNotIn('var/is_loading =', cannon)


class CannonPieceAndTripodSecurityTest(unittest.TestCase):
    def setUp(self):
        self.piece = (ROOT / CANNON).read_text(encoding='utf-8')
        self.mg = (ROOT / 'code/modules/1713/weapons/guns/mg/stationary/mg.dm').read_text(encoding='utf-8')

    def test_cannon_steel_repair_uses_validated_use(self):
        self.assertNotIn('MAT.amount -= 10', self.piece)
        self.assertEqual(self.piece.count('if (QDELETED(src) || QDELETED(MAT) || MAT.loc != M || !MAT.use(10))'), 2)

    def test_cannon_topic_reach_stat_unload_autoload_and_inputs(self):
        reach = entry(self.piece, '/obj/structure/cannon/proc/in_operator_reach(')
        self.assertIn('if (locate(actor) in range(1, src))', reach)
        self.assertIn('if (dir == SOUTH)', reach)
        self.assertIn('if (T && (locate(actor) in range(1, T)))', reach)
        self.assertNotIn('dir != EAST && dir != WEST', self.piece)

        topic = entry(self.piece, '/obj/structure/cannon/Topic(')
        self.assertIn('if (!user || user.lying || user.stat || user.restrained())', topic)
        self.assertIn('if (!in_operator_reach(user))', topic)
        self.assertIn('addtimer(CALLBACK(src, PROC_REF(finish_autoload), user, loadable), 6 SECONDS)', topic)
        self.assertNotIn('spawn (6 SECONDS)', topic)
        self.assertIn('if (QDELETED(M) || !(M in loaded) || M.loc != src)', topic)
        self.assertIn('!isnum(new_distance)', topic)
        self.assertIn('!isnum(new_azimuth)', topic)
        self.assertIn('azimuth = ((new_azimuth % 360) + 360) % 360', topic)

        finish = entry(self.piece, '/obj/structure/cannon/proc/finish_autoload(')
        self.assertIn('loaded.len >= max_loaded', finish)
        self.assertIn('if (!istype(chosen) || QDELETED(chosen) || !(chosen in loadable))', finish)
        self.assertIn('rack.storage != storage || !(rack in range(1, src))', finish)
        self.assertIn('if (!chosen.persistence_set_loc(src))\n\t\tis_loading = FALSE\n\t\treturn FALSE', finish)

    def test_type92_tripod_and_hmg_guard_reentrancy_and_post_wait_state(self):
        for type_path in (
            '/obj/item/weapon/gun/projectile/automatic/stationary/type98\n',
            '/obj/structure/type92tripod\n',
            '/obj/item/weapon/type92tripod\n',
        ):
            block = entry(self.mg, type_path)
            self.assertIn('\tvar/tmp/busy = FALSE', block)
        attackby = entry(self.mg, '/obj/structure/type92tripod/attackby(')
        self.assertIn('if (busy)', attackby)
        self.assertIn('QDELETED(src) || QDELETED(H) || QDELETED(W) || !isturf(src.loc) || W.loc != H || !H.item_is_in_hands(W) || !H.Adjacent(src)', attackby)
        attack_hand = entry(self.mg, '/obj/structure/type92tripod/attack_hand(')
        self.assertIn('if (busy)', attack_hand)
        self.assertIn('QDELETED(src) || QDELETED(H) || !isturf(src.loc) || !H.Adjacent(src) || (H.l_hand && H.r_hand)', attack_hand)
        attack_self = entry(self.mg, '/obj/item/weapon/type92tripod/attack_self(')
        self.assertIn('if (busy)', attack_self)
        self.assertIn('QDELETED(src) || QDELETED(H) || src.loc != H || !H.item_is_in_hands(src)', attack_self)
        self.assertEqual(attack_self.count('targetfloor = get_turf(get_step('), 2)
        disassemble = entry(self.mg, '/obj/item/weapon/gun/projectile/automatic/stationary/type98/verb/disassemble(')
        self.assertIn('if (busy)', disassemble)
        self.assertIn('QDELETED(src) || QDELETED(user) || !isturf(src.loc) || !user.Adjacent(src) || loft_reach_refused(user, src) || (user.l_hand && user.r_hand)', disassemble)


if __name__ == '__main__':
    unittest.main()

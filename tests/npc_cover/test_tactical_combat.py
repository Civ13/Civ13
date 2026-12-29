"""Offline contracts for directional walkable NPC cover, unlocked door traversal,
barricade breaching and unreachable-target blacklisting."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(source, header):
    return source.split(header, 1)[1].split('\n/', 1)[0]


class TacticalCombatContracts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tactical = read('code/game/mob/living/simple_animal/hostile/tactical_ai.dm')
        cls.combat = read('code/game/mob/living/simple_animal/hostile/humans/tactical_combat.dm')
        cls.human = read('code/game/mob/living/simple_animal/hostile/humans/human.dm')
        cls.capture = read('code/modules/nomad_raids/nomad_capture.dm')
        cls.raider = read('code/modules/nomad_raids/nomad_raider.dm')
        cls.visit = read('code/modules/nomad_raids/nomad_visit.dm')

    def test_is_good_cover_rejects_blocked_standing_tiles_and_checks_enemy_side(self):
        cover = proc(self.tactical, '/proc/is_good_cover(turf/T, atom/enemy, mob/who)')
        self.assertIn('if(T.opacity || T.density) return FALSE', cover)
        self.assertIn('if(S.density) return FALSE', cover)
        self.assertIn('var/turf/front = get_step(T, dir_to_enemy)', cover)
        self.assertIn('if(front.density || front.opacity) return TRUE', cover)

    def test_tactical_cover_distinguishes_wounded_hiding_from_ranged_firing_lanes(self):
        reload_check = proc(self.combat, '/mob/living/simple_animal/hostile/human/proc/npc_is_reloading()')
        self.assertIn('PG.getAmmo() <= 0', reload_check)
        self.assertNotIn('!length(gun.loaded)', reload_check)
        walkable = proc(self.combat, '/mob/living/simple_animal/hostile/human/proc/npc_tile_walkable(turf/T)')
        self.assertIn('!npc_door_passable_readonly(O)', walkable)
        self.assertNotIn('canOpen(', walkable)
        finder = proc(self.combat, '/mob/living/simple_animal/hostile/human/proc/find_tactical_cover(atom/enemy)')
        self.assertIn('if (!npc_tile_walkable(T))', finder)
        self.assertIn('var/want_hide = (health < maxHealth * 0.6) || npc_is_reloading()', finder)
        self.assertIn('score += has_los ? -35 : 70', finder)
        self.assertIn('score += has_los ? (cover_kind == 1 ? 45 : 20) : 15', finder)
        self.assertIn('ai_check_los(cover_turf, target_mob)', self.human)
        self.assertIn('find_tactical_cover(target_mob)', self.human)
        self.assertIn('find_tactical_cover(MB)', self.human)

    def test_human_npcs_open_unlocked_doors_and_respect_locks_and_wards(self):
        open_door = proc(self.combat, '/mob/living/simple_animal/hostile/human/proc/npc_try_open_door(')
        for guard in ('!npc_opens_doors()', 'D.locked', 'D.door_lock?.blocks()',
                      'boards_over(get_turf(D), storey_of(D))', 'D.door_barred()',
                      'D.arcane_ward_refuses(src)',
                      '!D.door_route_passable(src)', '!D.canOpen(src)'):
            self.assertIn(guard, open_door)
        self.assertIn('D.Open()', open_door)
        opens = proc(self.combat, '/mob/living/simple_animal/hostile/human/npc_opens_doors()')
        self.assertIn('!istype(src, /mob/living/simple_animal/hostile/human/zombie)', opens)

    def test_assault_barricade_breaching_excludes_ship_hulls_and_ropes(self):
        dmg_helper = proc(self.tactical, '/proc/npc_damage_barricade(')
        self.assertIn('B.health -= dmg', dmg_helper)
        self.assertIn('B.try_destroy()', dmg_helper)
        self.assertIn('!B.can_damage', dmg_helper)
        breach = proc(self.combat, '/mob/living/simple_animal/hostile/human/proc/npc_try_breach_barricade(')
        self.assertIn('B.batter(dmg)', breach)
        self.assertIn('!istype(A, /obj/structure/barricade/ship)', breach)
        self.assertIn('!istype(A, /obj/structure/barricade/velvet_rope)', breach)
        self.assertIn('npc_damage_barricade(src, BR, dmg)', breach)
        self.assertIn('npc_damage_barricade(src, obstacle,', proc(self.tactical, '/mob/living/simple_animal/proc/DestroySurroundings()'))

    def test_stalled_pursuit_blacklists_unreachable_targets_and_clears_raider_quarry(self):
        lose = proc(self.combat, '/mob/living/simple_animal/hostile/human/LoseTarget()')
        self.assertIn('pursuit_stalled_ticks = 0', lose)
        progress = proc(self.combat, '/mob/living/simple_animal/hostile/human/proc/note_pursuit_progress(')
        self.assertIn('if (dist < pursuit_last_dist)', progress)
        self.assertNotIn('dist < pursuit_last_dist || here_x != pursuit_last_x', progress)
        self.assertIn('unreachable_targets[ref] = world.time + NPC_UNREACHABLE_COOLDOWN', progress)
        self.assertIn('LoseTarget()', progress)
        self.assertIn('pathfind_target = null', progress)
        self.assertIn('npc_target_unreachable(A)', proc(self.human, '/mob/living/simple_animal/hostile/human/FindTarget('))
        self.assertIn('npc_target_unreachable(L)', proc(self.raider, '/mob/living/simple_animal/hostile/human/nomad_raider/FindTarget()'))
        chase = proc(self.capture, '/datum/nomad_raid/proc/chase_step(')
        self.assertIn('M.npc_target_unreachable(L)', chase)
        self.assertIn('M.note_pursuit_progress(L)', chase)
        self.assertIn('!M.npc_target_unreachable(focus)', self.visit)
        callout = proc(self.combat, '/mob/living/simple_animal/hostile/human/proc/npc_tactical_callout(')
        self.assertIn('Focus on [target_mob]!', callout)


if __name__ == '__main__':
    unittest.main()

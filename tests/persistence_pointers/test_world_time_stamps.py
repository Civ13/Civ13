"""Saved world.time stamps must not survive a reboot (offline source audit, no BYOND).

world.time restarts at zero after a reboot, so a cooldown or "last time" stamp
restored from a save sits in the future and can block an action for hours.
code/modules/persistence/world_time_stamps.dm names those vars so they are
neither exported nor imported. This audit finds every var on a saved type that
is assigned from world.time and requires an entry there, an existing
type-specific exclusion, or a reviewed exception below.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
CODE = ROOT / 'code'
REGISTRY = (CODE / 'modules/persistence/world_time_stamps.dm').read_text()

# Saved without an allowlist: mobs, items, structures, map metadata and covers.
# Other objs and turfs save only map_storage_saved_vars (functions.dm get_saved_vars).
SAVED_TYPE = re.compile(r'^/?(atom|mob|obj/item|obj/structure|obj/map_metadata|obj/covers)(/|$)')
EXTRA_SAVED_TYPES = {'/datum/wound'}

# Reviewed: not a world.time stamp on that type, or deliberately left alone.
REVIEWED = {
    'call_until': 'declared var/tmp on a lander on its way down (landing_party/descent.dm), which is never saved; when the last call leaves the screens',
    'call_cooldowns': 'declared var/tmp/list on a lander on its way down (landing_party/descent.dm), which is never saved; per-caller callout rate limits',
    'countdown_until': 'declared var/tmp on a lander on its way down (landing_party/descent.dm), which is never saved; when the orbital launch countdown ends',
    'last_orbit_draw': 'declared var/tmp on a lander on its way down (landing_party/descent.dm), which is never saved; when orbit panels last refreshed',
    'sail_paced': 'declared var/tmp on ships (naval/ship_free_steer.dm), so never saved; when a ship last took her pace from the wind',
    'sails_luff_told': 'declared var/tmp on ships (naval/ship_free_steer.dm), so never saved; when the helm was last told the sails luff',
    'steer_settle_next': 'declared var/tmp on frame vehicles (craft/vehicle_free_steer_frame.dm), so never saved; when a swing\'s end may be drawn a degree further on',
    'steer_held_told': 'declared var/tmp on ships (naval/ship_free_steer.dm), so never saved; when the helm was last told there is no room to turn',
    'tower_orders': 'declared var/tmp on control tower consoles (control_tower.dm), so never saved; when each call to a craft in space was made',
    'death_blow_at': 'declared var/tmp on humans (death_blow.dm), so never saved; when the blow that shapes a fall landed, good for a moment',
    'fall_moved_at': 'declared var/tmp on humans (death_falls.dm), so never saved; when the last step was taken, for the speed of a fall',
    'quiet_until': 'declared var/tmp on air alarms (compartments/air_alarms.dm), so never saved; a reloaded alarm may tell Engineering at once',
    'changed_at': 'declared var/tmp on lighting overlays (lighting_overlay.dm), so never saved; when the light of a tile last changed',
    'dry_at': 'declared var/tmp on adobe bricks (earth_building.dm), so never saved; reloaded bricks are dry',
    'wet_until': 'declared var/tmp on half-built cob walls (earth_building.dm), so never saved; a reloaded lift is firm',
    'loft_slide_kept': 'declared var/tmp on humans (multiz/loft_storeys.dm), so never saved; until when a climb between storeys draws its own slide',
    'human_tile_slide_start': 'declared var/tmp on humans (subtile_movement.dm), so never saved; a camera slide lasts one step',
    'straight_slide': 'declared var/tmp on living mobs (free_view/straight.dm), so never saved; the slide of the step in hand, for tilted views',
    'water_slide_start': 'declared var/tmp on humans (water_line_slide.dm), so never saved; a water line slide lasts one step',
    'craft_drawn_until': 'declared var/tmp on mobs (core turn_swing.dm), so never saved; lasts one quarter-turn swing or slide',
    'turn_swing_arc': 'declared var/tmp on mobs (core turn_swing.dm), so never saved; when a craft\'s swing drawing the body began, to lay his arc again after a step',
    'turned_ground_checked': 'declared var/tmp on clients (naval/sea_view.dm), never saved; when a turned view last looked its floors over',
    'sun_swing_state': 'declared var/tmp on masts (sea_shadows.dm), so never saved; when the swing of the mast shadow began, to draw it for turned views',
    'sun_shadow_swing_until': 'declared var/tmp on masts (sea_shadows.dm), so never saved; holds the mast shadow off for one quarter-turn swing',
    'limb_stance_until': 'declared var/tmp on humans (limb_acts.dm), so never saved; when a pose kept up for a while ends',
    'limb_work_named_time': 'declared var/tmp on humans (limb_work.dm), so never saved; when the kind of work about to start was named',
    'limb_work_text_time': 'declared var/tmp on humans (limb_work.dm), so never saved; when they last said what they are doing',
    'limb_music_note': 'declared var/tmp on humans (limb_music.dm), so never saved; when the last note was played',
    'limb_music_ready': 'declared var/tmp on humans (limb_music.dm), so never saved; when the next stroke may start',
    'gait_until': 'declared var/tmp on animals (gaits.dm), so never saved; when a walking animal next stands still',
    'water_step_time': 'declared var/tmp on humans (water_line_slide.dm), so never saved',
    'loft_under_keyed_at': 'declared var/tmp on humans (loft_storeys.dm), so never saved',
    'hvac_next_crawl': 'declared var/tmp on humans (hvac_ducts.dm), so never saved',
    'hvac_next_bump': 'declared var/tmp on humans (hvac_ducts.dm), so never saved',
    'loft_wall_keyed_at': 'declared var/tmp on humans (loft_storeys.dm), so never saved',
    'rock_dark_keyed_at': 'declared var/tmp on humans (storey_rock_sight.dm), so never saved',
    'dug_water_keyed_at': 'declared var/tmp on humans (storey_dug_water.dm), so never saved',
    'storey_view_keyed_at': 'declared var/tmp on ghosts (storey_sight_filter.dm), so never saved',
    'seeped_at': 'declared var/tmp on cave pools (storey_rock_caverns.dm), so never saved',
    'dug_at': 'declared var/tmp on guano heaps (storey_cave_life.dm), so never saved',
    'picked_at': 'declared var/tmp on cave mushrooms (storey_cave_life.dm), so never saved',
    'fished_at': 'declared var/tmp on cave pools (storey_cave_life.dm), so never saved',
    'tear_next': 'declared var/tmp on plate leeches (storey_sea_hunters.dm), so never saved',
    'spawn_next': 'declared var/tmp on leech nests (storey_sea_hunters.dm), which are never saved',
    'edge_hang_until': 'declared var/tmp on humans (gap_jump.dm), so never saved',
    'resource_stamina_until': 'declared var/tmp on humans (weighted_stamina.dm), so never saved',
    'npc_loft_moved_at': 'declared var/tmp on hostile human NPCs (storey_npcs.dm), so never saved',
    'storey_rests_at': 'declared var/tmp on lifts (storey_lifts.dm), so never saved; a loaded car is at rest',
    'npc_storey_failed_at': 'declared var/tmp on hostile human NPCs (storey_npcs.dm), so never saved',
    'decay_since': 'declared var/tmp on food (food.dm), so never saved; New() starts it at world.time',
    'decay_temp_at': 'declared var/tmp on food (food_temperature.dm), so never saved; a reload measures again',
    'civilization': 'regex hit on a comparison, not an assignment',
    'firing_until': 'declared var/tmp on module pods (orbit_pods.dm) and RCS jets (orbit_attitude.dm), so never saved',
    'last_key': 'declared var/tmp on module pods (orbit_pods.dm), so never saved',
    'thrust_tile_at': 'declared var/tmp on orbital helms (space_traffic/spacecraft_autodock.dm), so never saved',
    'freighter_step_at': 'declared var/tmp on uncrewed freighters (space_traffic/space_freighter.dm), so never saved',
    'approach_checked': 'declared var/tmp on docking ports (space_traffic/docking_beacon.dm), so never saved',
    'next_shove': 'declared var/tmp on orbit satellites (orbit_satellites.dm), so never saved',
    'next_burst': 'declared var/tmp on the Huey (huey_assault.dm), which has should_save FALSE',
    'last_send': 'declared var/tmp on the circuit Network Port (network_port.dm); circuits are never saved',
    'island_unwelcome_since': 'declared var/tmp on humans (island_access.dm), so never saved',
    'smoke_hit_at': 'declared var/tmp on humans (carbon_defines.dm), so never saved',
    'patch_deadline': 'declared var/tmp on the telephone switchboard (telephone_exchange.dm), so never saved',
    'next_usage': 'temporary produce basket cooldown, checked against its declaration below',
    'next_cutting': 'declared var/tmp on bushes (garden_design.dm), so never saved',
    'berry_regrow_remaining': 'saved duration, not a world.time stamp; the restart schedules a new deadline',
    'next_blow': 'declared var/tmp on whales (whaling.dm), which are never saved',
    'fired_at': 'declared var/tmp on harpoons (whaling.dm), so never saved',
    'next_warning': 'declared var/tmp on safety lamps and canary cages (mine_damp.dm), so never saved',
    'next_wail': 'declared var/tmp on air-raid sirens (civil_defence.dm), so never saved',
    'next_steam_whistle': 'declared var/tmp on locomotives (train_stations.dm), so never saved',
    'shaft_draw_until': 'declared var/tmp on engines (engines.dm), so never saved',
    'shaft_next_check': 'declared var/tmp on dynamos (shaft_electric.dm), so never saved',
    'cranked_until': 'declared var/tmp on hand-crank generators (portable_generators.dm), so never saved',
    'next_sprint_collision': 'declared var/tmp on humans (sprint.dm), so never saved',
    'next_body_bump': 'declared var/tmp on humans (intent_body.dm), so never saved',
    'next_hold_ground': 'declared var/tmp on humans (intent_body.dm), so never saved',
    'slip_past_until': 'declared var/tmp on humans (intent_body.dm), so never saved',
    'next_door_chime': 'declared var/tmp on doors (door_features.dm), so never saved',
    'curare_weaken_until': 'declared var/tmp on humans (poisons.dm), so never saved',
    'curare_resist_until': 'declared var/tmp on humans (poisons.dm), so never saved',
    'next_wipe': 'declared var/tmp on poison frogs (poisons.dm), so never saved',
    'seasick_next': 'declared var/tmp on humans (life_aboard.dm), so never saved',
    'below_deck_warned_at': 'declared var/tmp on humans (below_deck.dm), so never saved',
    'storey_water_warned_at': 'declared var/tmp on humans (storey_water.dm), so never saved',
    'ground_edge_refused_at': 'declared var/tmp on vehicle axes (ground_crossing.dm), so never saved',
    'bite_next': 'declared var/tmp on sharks (sea_surface_life.dm); surface sea life is never saved',
    'flee_until': 'declared var/tmp on surface sea life (sea_surface_life.dm) and whales (whaling.dm), which are never saved',
    'eat_until': 'declared var/tmp on bone crabs (storey_sea_predators.dm); sea life down the water storeys is never saved',
    'ram_next': 'declared var/tmp on large sea predators (storey_sea_predators.dm), which are never saved',
    'rest_until': 'declared var/tmp on reef eels and large sea predators (storey_sea_life.dm, storey_sea_predators.dm), which are never saved',
    'next_ping': 'declared var/tmp on the sonar station (hull_sonar.dm); a reload only lets the next ping go at once',
    'plant_settled': 'declared var/tmp on the naval reactor plant (reactor_crewed.dm); plant_settle() starts the clock again when it is unset',
    'body_motion_until': 'declared var/tmp on humans (body_motion.dm), so never saved',
    'divine_challenge_until': 'declared var/tmp on humans (divine_holy_war.dm), so never saved',
    'divine_avatar_until': 'declared var/tmp on humans (divine_avatar.dm); avatars are dismissed before every save',
    'offering_rank_read_at': 'declared var/tmp on humans (faith_offering.dm), so never saved',
    'knocked_out_at': 'declared var/tmp on teeth stacks (dentistry.dm), so never saved',
    'body_motion_started': 'declared var/tmp on humans (body_motion.dm), so never saved',
    'body_motion_watch_checked': 'declared var/tmp on humans (body_motion.dm), so never saved',
    'limbs_seen_checked': 'declared var/tmp on humans (body_motion.dm), so never saved',
    'faith_next_sample': 'declared var/tmp on humans (god_might.dm), so never saved',
    'body_motion_stroke_next': 'declared var/tmp on humans (body_motion.dm), so never saved',
    'faction_text': 'regex hit on a comparison, not an assignment',
    'original_job_title': 'regex hit on a comparison, not an assignment',
    'move_delay': 'assigned on client, not on the saved gun',
    'last_action': 'grabs are never saved (should_save = FALSE)',
    'next_exchange': 'declared var/tmp on interconnector stations (subsea_interconnector.dm), so never saved',
    'peer_at': 'declared var/tmp on interconnector stations (subsea_interconnector.dm), so never saved',
    'wear_due': 'declared var/tmp on interconnector stations (subsea_interconnector.dm), so never saved',
    'last_preview': 'declared var/tmp on the ship\'s draught (ship_designer.dm): a summary rate limit, never saved',
    'stopped_until': 'football map mode is not persistent',
    'round_deadline': 'extraction raid instances are not persistent',
    'boat_deadline': 'Deep Crew boat vote fallback; the mode is never persistent',
    'next_checkpoint': 'extraction raid instances are not persistent',
    'npc_corpses': 'extraction raid instances are not persistent',
    'raid_items': 'extraction raid instances are not persistent',
    'next_population': 'extraction raid instances are not persistent',
    'next_win': 'map metadata restores it as an offset through the durable schema (durable_contract.dm)',
    'gcDestroyed': 'deleted atoms are never saved',
    'time': 'assigned on a callproc helper, not on compasses or syringes',
    'flee_ticket': 'a flee_ticket parameter list, not a saved mob var',
    'data': 'reagent message throttles share the generic data field with blood and dose data',
    'lob_launch_time': 'projectiles are never saved (should_save = 0 in projectile.dm)',
    'combat_reason_time': 'declared var/tmp on mobs (combat_stance.dm), so never saved',
    'last_struck_time': 'declared var/tmp on mobs (combat_stance.dm), so never saved',
    'next_combat_reaction': 'declared var/tmp on mobs (combat_reactions.dm), so never saved',
    'next_martial_reflex': 'declared var/tmp on mobs (combat_reactions.dm), so never saved',
    'held_since': 'capture clock of a Broadside TDM tiller; the Broadside map is not persistent',
    'crossing_hold': 'declared var/tmp/list on hull tillers (ship_crossing.dm), so never saved',
    'familiar_last_use': 'declared var/tmp/list on humans (familiarity.dm), so never saved',
    'next_familiar_click': 'declared var/tmp on humans (familiarity.dm), so never saved',
    'frost_nipped_at': 'declared var/tmp on crops (crop_frost.dm), so never saved',
    'hail_beaten_at': 'declared var/tmp on crops (crop_frost.dm), so never saved',
    'next_feels_like_message': 'declared var/tmp on humans (feels_like.dm), so never saved',
    'spirit_hud_ends': 'declared var/tmp on ghosts (spirit_hud.dm), so never saved',
    'heteromorph_started': 'declared var/tmp on heteromorph forms (heteromorph_form.dm); saves return every form to human first',
    'bandaged_at': 'declared var/tmp on wounds (wound.dm), so never saved',
    'heteromorph_breath_ready': 'declared var/tmp on heteromorph forms (heteromorph_breath.dm); saves return every form to human first',
    'ils_slip_at': 'declared var/tmp on aircraft (aircraft_ils.dm), so never saved',
    'slide_ready_at': 'declared var/tmp on the helicopter (helicopter_controls.dm), so never saved',
    'spool_started_at': 'declared var/tmp on the helicopter (helicopter.dm), so never saved',
    'powered_until': 'declared var/tmp on ILS stations (aircraft_ils.dm), so never saved',
    'bleedout_until': 'declared var/tmp on /mob/living (xcom_tactics.dm), so never saved',
    'suppressed_until': 'declared var/tmp on /mob/living (xcom_tactics.dm), so never saved',
    'pilot_cloak_until': 'declared var/tmp on humans (pilot_mobility.dm), so never saved',
    'pilot_slide_ready': 'declared var/tmp on humans (pilot_mobility.dm), so never saved',
    'pilot_stim_until': 'declared var/tmp on humans (pilot_mobility.dm), so never saved',
    'pilot_tactical_ready': 'declared var/tmp on humans (pilot_mobility.dm), so never saved',
    'pilot_wallrun_ready': 'declared var/tmp on humans (pilot_mobility.dm), so never saved',
    'pilot_wallrun_until': 'declared var/tmp on humans (pilot_mobility.dm), so never saved',
    'next_ai_tick': 'declared var/tmp on Frontier commandos (commando_squad.dm), so never saved',
    'next_shot_time': 'declared var/tmp on Frontier commandos (commando_squad.dm), so never saved',
    'next_frontier_tick': 'declared var/tmp on Frontier AI units (frontier_ai.dm), so never saved',
    'next_frontier_shot': 'declared var/tmp on Frontier AI units (frontier_ai.dm), so never saved',
    'last_charge_time': 'Pilot Jumpkit thruster recharge clock; Titanfall Frontier rounds are not persistent',
    'dome_shield_until': 'Titan orbital dome shield timer (titans.dm); Titanfall Frontier rounds are not persistent',
    'last_damage_time': 'Titan shield regen timer (titans.dm); Titanfall Frontier rounds are not persistent',
    'next_dash_recharge': 'Titan dash recharge timer (titans.dm); Titanfall Frontier rounds are not persistent',
    'next_move_time': 'Titan movement delay clock (titans.dm); Titanfall Frontier rounds are not persistent',
    'next_fire': 'Titanfall anti-Titan weapon cooldown (arsenal.dm) and Outbreak scenario clock; neither mode is persistent',
    'paired_checked_at': 'declared var/tmp on ILS localizers (aircraft_ils.dm), so never saved',
    'cab_read_at': 'declared var/tmp on locomotives (train_cab_hud.dm), so never saved',
    'cab_poked_at': 'declared var/tmp on locomotives (train_cab_hud.dm), so never saved',
    'dives_at': 'declared var/tmp on the rogue whale (sea_events.dm); sea mammals are never saved',
    'next_ram': 'declared var/tmp on the rogue whale (sea_events.dm); sea mammals are never saved',
    'charged_at': 'declared var/tmp on the Loom (landing_party/loom.dm), so never saved; a reloaded Loom counts its charging from then on',
    'depart_at': 'declared var/tmp on waystone caravans, shrine pilgrims and Outbreak survivor scavengers/bandits (npc_society.dm, npc_encounters.dm), which have should_save FALSE',
    'leave_at': 'declared var/tmp on frontier raiders (npc_society.dm), which have should_save FALSE',
    'shift_until': 'declared var/tmp on hired contract laborers (npc_society.dm), which have should_save FALSE',
    'next_breach_at': 'declared var/tmp on hostile human NPCs (tactical_combat.dm), so never saved',
    'next_tactical_callout_at': 'declared var/tmp on hostile human NPCs (tactical_combat.dm), so never saved',
    'unreachable_targets': 'declared var/tmp/list on hostile human NPCs (tactical_combat.dm), so never saved',
    'next_report_at': 'declared var/tmp on station crew assistants (npc_assistants.dm), which have should_save FALSE',
    'eco_last_harmed_at': 'declared var/tmp on simple animals (simple_animal.dm), so never saved; combat grace before transient wildlife unloads',
    'eco_last_reachable_at': 'declared var/tmp on simple animals (simple_animal.dm), so never saved; when transient wildlife was last seen or reachable',
    'predator_charge_until': 'declared var/tmp on simple animals (tactical_ai.dm), so never saved; when a territorial bear warning windup ends',
    'predator_retreat_until': 'declared var/tmp on simple animals (tactical_ai.dm), so never saved; short cooldown while a predator backs away from a person',
    'predator_stalk_until': 'declared var/tmp on simple animals (tactical_ai.dm), so never saved; when a starving predator finishes stalking and lunges',
}

# An optional [key] catches stamps kept in a keyed list, such as next_emote["normal"].
ASSIGN = re.compile(r'^(?:[A-Za-z_]\w*\.)*([A-Za-z_]\w*)(?:\[[^\]]*\])?\s*(?:=|\+=)\s*(.*)$')


def dm_files():
    return sorted(CODE.rglob('*.dm'))


def registry():
    body = REGISTRY[REGISTRY.index('/proc/persistence_world_time_stamps_table()'):]
    body = body[:body.index('\n)\n')]
    entries = {}
    for name, owners in re.findall(r'^\t"(\w+)" = list\(([^)]*)\)', body, re.M):
        entries[name] = [owner.strip() for owner in owners.split(',')]
    return entries


def scan():
    """Collect type var declarations, world.time assignments and existing exclusions.

    An assignment is (name, owner): owner is the proc's type for a bare name,
    or None for a dotted name such as H.frostbitten. Proc locals are skipped.
    """
    declared = {}
    assigned = set()
    excluded = set()
    defined_types = set()
    for path in dm_files():
        current = None
        in_proc = False
        locals_ = set()
        in_var_block = False
        in_exclusion = False
        for line in path.read_text(encoding='utf-8', errors='replace').splitlines():
            stripped = line.strip()
            if stripped.startswith('//'):
                continue
            if line and not line[0].isspace():
                head = re.match(r'^(/?[A-Za-z_][\w/]*?)(?:/(?:proc|verb))?(?:/(\w+))?\(', line)
                plain = re.match(r'^(/?[A-Za-z_][\w/]*)\s*(?://.*)?$', line)
                current = plain.group(1) if plain else (head.group(1) if head else None)
                if current and not current.startswith('/'):
                    current = '/' + current
                if plain:
                    defined_types.add(current)
                in_proc = bool(head) and not plain
                locals_ = set()
                in_exclusion = 'persistence_runtime_var(' in line
                in_var_block = False
                inline = re.match(r'^(/[\w/]+?)/var/(?:[\w]+/)*(\w+)\b', line)
                if inline:
                    declared.setdefault(inline.group(2), set()).add(inline.group(1))
                    defined_types.add(inline.group(1))
                continue
            if in_exclusion or 'saved -=' in stripped:
                excluded.update(re.findall(r'"(\w+)"', stripped))
            local = re.match(r'^var/(?:[\w]+/)*(\w+)\b', stripped)
            if in_proc and local:
                locals_.add(local.group(1))
                continue
            if stripped == 'var':
                in_var_block = True
                continue
            match = re.match(r'^\tvar/(?:[\w]+/)*(\w+)\b', line)
            if match and current:
                declared.setdefault(match.group(1), set()).add(current)
            elif in_var_block and current and re.match(r'^\t\t(?:\w+/)*(\w+)\b', line):
                declared.setdefault(re.match(r'^\t\t(?:\w+/)*(\w+)\b', line).group(1), set()).add(current)
            match = ASSIGN.match(stripped)
            if match and 'world.time' in match.group(2) and 'world.timeofday' not in match.group(2):
                name = match.group(1)
                if name in locals_:
                    continue
                dotted = '.' in stripped[:match.start(1) + len(name)] and not stripped.startswith('src.')
                assigned.add((name, None if dotted else current))
    return declared, assigned, excluded, defined_types


def saved_owner(owner):
    return bool(owner) and (bool(SAVED_TYPE.match(owner)) or any(owner == t or owner.startswith(t + '/') for t in EXTRA_SAVED_TYPES))


DECLARED, ASSIGNED, EXCLUDED, DEFINED_TYPES = scan()
ENTRIES = registry()


class WorldTimeStampRegistry(unittest.TestCase):
    def test_registry_parses(self):
        self.assertIn('last_bumped', ENTRIES)
        self.assertEqual(ENTRIES['last_bumped'], ['/atom'])
        self.assertEqual(ENTRIES['next_attack_hand'], ['/obj/structure/simple_door'])
        self.assertGreater(len(ENTRIES), 50)

    def test_keyed_list_stamps_are_registered(self):
        # Emote cooldowns live in a keyed list. A restored list blocked *pee and
        # *poop on Gaia until world.time caught up with the saved round.
        self.assertIn(('next_emote', '/mob/living/human'), ASSIGNED)
        self.assertEqual(ENTRIES['next_emote'], ['/mob/living/human'])

    def test_every_entry_names_a_declared_var(self):
        for name in ENTRIES:
            with self.subTest(name=name):
                self.assertIn(name, DECLARED, f'{name} is not declared on any type')

    def test_owner_types_exist(self):
        builtin = {'/atom', '/atom/movable', '/mob', '/datum/wound'}
        for name, owners in ENTRIES.items():
            for owner in owners:
                with self.subTest(name=name, owner=owner):
                    self.assertTrue(owner in builtin or owner in DEFINED_TYPES, owner)

    def test_registry_is_consulted_on_export_and_import(self):
        # get_saved_vars and Load_Entry both skip keys that persistence_runtime_var claims.
        self.assertIn('/atom/persistence_runtime_var(key)\n\treturn persistence_world_time_stamp(src, key) || ..()', REGISTRY)
        self.assertIn('/datum/wound/persistence_runtime_var(key)\n\treturn persistence_world_time_stamp(src, key) || ..()', REGISTRY)
        functions = (CODE / 'modules/persistence/functions.dm').read_text()
        loading = (CODE / 'modules/persistence/loading.dm').read_text()
        self.assertIn('persistence_runtime_var(key)', functions[functions.index('/datum/proc/get_saved_vars()'):])
        self.assertIn('if(persistence_runtime_field(object, v))', loading)
        dme = (ROOT / 'civ13.dme').read_text()
        self.assertIn('#include "code\\modules\\persistence\\world_time_stamps.dm"', dme)

    def test_saved_world_time_stamps_are_not_restored(self):
        missing = set()
        for name, owner in sorted(ASSIGNED, key=lambda row: (row[0], row[1] or '')):
            if name in ENTRIES or name in EXCLUDED or name in REVIEWED:
                continue
            owners = [owner] if owner else sorted(DECLARED.get(name, set()))
            if owner and name not in DECLARED:
                continue  # a builtin or a var on another object
            if any(saved_owner(candidate) for candidate in owners):
                missing.add(f'{name} on {owners}')
        self.assertEqual(sorted(missing), [], 'add these world.time stamps to world_time_stamps.dm or review them')

    def test_produce_basket_cooldown_is_temporary(self):
        owner = '/obj/item/weapon/storage/produce_basket'
        self.assertEqual(DECLARED['next_usage'], {owner})
        production = (CODE / 'modules/1713/production.dm').read_text()
        basket = production.split(owner + '\n', 1)[1].split('\n/', 1)[0]
        self.assertRegex(basket, r'(?m)^\tvar/tmp/next_usage\b')

    def test_bandage_overlay_stamp_is_temporary(self):
        wound = (CODE / 'modules/organs/wound.dm').read_text()
        wound_declaration = wound[wound.index('/datum/wound\n'):].split('\n/', 1)[0]
        self.assertRegex(wound_declaration, r'(?m)^\tvar/tmp/bandaged_at\b')

    def test_tmp_vars_are_skipped(self):
        # The saver walks D.vars, tmp vars included; the base runtime hook
        # excludes a field declared var/tmp, on export and import alike.
        functions = (CODE / 'modules/persistence/functions.dm').read_text()
        base = functions[functions.index('/datum/proc/persistence_runtime_var(key)'):]
        base = base[:base.index('\n/', 1)]
        self.assertIn('persistence_declared_tmp(src, key)', base)
        helper = functions[functions.index('/proc/persistence_declared_tmp(datum/D, key)'):]
        helper = helper[:helper.index('\n/', 1)]
        self.assertIn('!issaved(D.vars[key])', helper)


if __name__ == '__main__':
    unittest.main()

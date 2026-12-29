"""Source contracts and omission controls only; never native/visual acceptance."""
import re,sys,unittest,hashlib
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'save_movement'))
from source_adapter import plain_links

ROOT=Path(__file__).resolve().parents[2]
TRANSPORT=ROOT/'code/game/objects/structures/transports.dm'
CARRIAGE=ROOT/'code/game/objects/structures/carriage.dm'
HUMAN=ROOT/'code/game/mob/living/carbon/human/subtile_movement.dm'
SAVER=ROOT/'code/modules/persistence/functions.dm'

def proc(source,path):
    start=source.index(path+'(')
    end=source.find('\n/',start+1)
    return source[start:end if end!=-1 else None]

def contracts(s,h,p):
    release=proc(s,'/atom/movable/proc/release_carriage_glide')
    assert release.index('carriage_glide_owner = null')<release.index('if (glide_size == carriage_glide_applied)')<release.index('glide_size = carriage_glide_previous')
    assert 'lease.members -= src' in release
    for event in ('moved','destroyed'):assert f'GLOB.{event}_event.unregister(src, lease,' in release
    retired=proc(s,'/datum/carriage_glide_lease/proc/release')
    assert retired.index('carriage = null')<retired.index('A.release_carriage_glide()')
    assert 'C.carriage_glide == src' in retired and 'A.carriage_glide_owner == src' in retired
    moved=proc(s,'/datum/carriage_glide_lease/proc/moved')
    assert 'if (!carriage || !A || A.carriage_glide_owner != src)' in moved
    assert moved.index('A.carriage_glide_step = null')<moved.index('if (expected && old_loc == expected[1] && new_loc == expected[2])')
    claim=proc(s,'/datum/carriage_glide_lease/proc/claim')
    assert 'isDeleted(A) || A.loc != carriage.loc' in claim
    assert claim.index('human_subtile_release_visuals()')<claim.index('H.human_subtile_release_glide()')<claim.index('A.carriage_glide_previous = A.glide_size')
    assert '32 * world.tick_lag / max(interval, world.tick_lag)' in claim
    assert '!(A.appearance_flags & LONG_GLIDE)' in claim and '*= ROOT2_FAST' in claim
    for event in ('moved','destroyed'):assert f'GLOB.{event}_event.register(A, src,' in claim
    assert 'release_carriage_glide()' in proc(h,'/mob/living/human/proc/human_subtile_update_visuals')
    persistence=proc(p,'/atom/movable/persistence_runtime_var')
    for key in ('original_target','carriage_glide_owner','carriage_glide_previous','carriage_glide_applied','carriage_glide_step'):assert '"'+key+'"' in persistence
    assert 'key == "glide_size" && ("carriage_glide_owner" in vars) && vars["carriage_glide_owner"]' in persistence
    assert 'key == "carriage_glide" || ..()' in s
    assert '/datum/carriage_glide_lease\n\tshould_save = FALSE' in s

OLD_BOAT_WIND = '\t\tswitch(map.windspeedvar)\n\t\t\tif (0)\n\t\t\t\ttimer = 40\n\t\t\tif (1)\n\t\t\t\ttimer = 15\n\t\t\tif (2)\n\t\t\t\ttimer = 11\n\t\t\tif (3)\n\t\t\t\ttimer = 7\n\t\t\tif (4)\n\t\t\t\ttimer = 4\n\t\tswitch(map.winddirection)\n\t\t\tif ("North")\n\t\t\t\tif (dir == SOUTH)\n\t\t\t\t\ttimer /= 1\n\t\t\t\tif  (dir == WEST || dir == EAST)\n\t\t\t\t\ttimer /= 0.4\n\t\t\t\tif (dir == NORTH)\n\t\t\t\t\ttimer /= 0.1\n\t\t\tif ("South")\n\t\t\t\tif (dir == NORTH)\n\t\t\t\t\ttimer /= 1\n\t\t\t\tif  (dir == WEST || dir == EAST)\n\t\t\t\t\ttimer /= 0.4\n\t\t\t\tif (dir == SOUTH)\n\t\t\t\t\ttimer /= 0.1\n\t\t\tif ("East")\n\t\t\t\tif (dir == WEST)\n\t\t\t\t\ttimer /= 1\n\t\t\t\tif  (dir == NORTH || dir == SOUTH)\n\t\t\t\t\ttimer /= 0.4\n\t\t\t\tif (dir == EAST)\n\t\t\t\t\ttimer /= 0.1\n\t\t\tif ("West")\n\t\t\t\tif (dir == EAST)\n\t\t\t\t\ttimer /= 1\n\t\t\t\tif  (dir == NORTH || dir == SOUTH)\n\t\t\t\t\ttimer /= 0.4\n\t\t\t\tif (dir == WEST)\n\t\t\t\t\ttimer /= 0.1\n'

OLD_BOAT_SAIL_LOOP = (
    '/obj/structure/vehicle/boat/check_sails()\n'
    '\tvar/timer = 15\n'
    '\tif (!sails || !sails_on)\n'
    '\t\treturn\n'
    '\tif (!istype(get_turf(get_step(src,dir)), /turf/floor/beach/water) && !istype(get_turf(get_step(src,dir)), /turf/floor/trench/flooded))\n'
    '\t\tvisible_message("<span class=\'notice\'>\\The [src] crashes into \\the [get_turf(get_step(src,dir))]!</span>")\n'
    '\t\tsails_on = FALSE\n'
    '\t\treturn\n'
    '\tif (sails && sails_on)\n'
    + OLD_BOAT_WIND
    + '\tspawn(timer)\n'
    '\t\tfor (var/mob/living/ML in ontop)\n'
    '\t\t\tML.forceMove(get_step(src, dir))\n'
    '\t\tfor (var/obj/O in ontop_o)\n'
    '\t\t\tO.forceMove(get_step(src, dir))\n'
    '\t\tforceMove(get_step(src, dir))\n'
    '\t\tupdatepassdir()\n'
    '\t\tupdate_icon()\n'
    '\t\tcheck_sails()\n'
)


class Sources(unittest.TestCase):
    @classmethod
    def setUpClass(cls):cls.s=TRANSPORT.read_text();cls.c=CARRIAGE.read_text();cls.h=HUMAN.read_text();cls.p=SAVER.read_text()
    def test_ownership_and_custom_save_contracts(self):contracts(self.s,self.h,self.p)
    def test_omission_controls(self):
        mutations=[('carriage_glide_owner = null','// omitted'),('if (glide_size == carriage_glide_applied)','if (TRUE)'),('carriage = null // Retire','// Retire'),('C.carriage_glide == src','TRUE'),('if (!carriage || !A || A.carriage_glide_owner != src)','if (!carriage)'),('A.carriage_glide_step = null // One arrival','// One arrival'),('H.human_subtile_release_glide()','// omitted'),('GLOB.moved_event.unregister(src, lease,','GLOB.moved_event.register(src, lease,'),('32 * world.tick_lag / max(interval, world.tick_lag)','32 / max(interval, world.tick_lag)')]
        for before,after in mutations:
            with self.subTest(before=before),self.assertRaises((AssertionError,ValueError)):contracts(self.s.replace(before,after),self.h,self.p)
    def test_original_force_moves_and_callbacks_stay_in_parent(self):
        # Every vehicle leases its riders' glide around the original moves.
        body=proc(self.s,'/obj/structure/vehicle/proc/do_move')
        self.assertEqual(body.count('forceMove(get_step(src, m_dir))'),3)
        self.assertLess(body.index('claim_ride_glides(m_dir, interval)'),body.index('forceMove(get_step(src, m_dir))'))
        self.assertIn('lease.release()\n\t\tthrow E',body)
        self.assertNotIn('/obj/structure/vehicle/carriage/do_move(',self.s)
        claim=proc(self.s,'/obj/structure/vehicle/proc/claim_ride_glides')
        self.assertNotIn('forceMove(',claim)
        self.assertIn('release_stale_ride_glides()',proc(self.s,'/obj/structure/vehicle/proc/safety_check'))
    def test_interval_is_captured_before_real_step_and_used_by_carriage_wait(self):
        body=proc(self.s,'/obj/structure/vehicle/proc/movementloop')
        self.assertLess(body.index('interval = vehicle_m_delay + 1'),body.index('do_move(driver.dir, interval)'))
        # The carriage (carriage.dm) leases each leg for the interval it then waits.
        step=proc(self.c,'/obj/structure/vehicle/carriage/do_move')
        self.assertLess(step.index('interval = step_interval(start, target)'),step.index('next_step = due + interval'))
        self.assertLess(step.index('next_step = due + interval'),step.index('claim_ride_glides(m_dir, interval)'))
        loop=proc(self.c,'/obj/structure/vehicle/carriage/movementloop')
        self.assertIn('max(world.tick_lag, next_step - world.time)',loop)
    def test_stop_and_repeated_start_wait_for_existing_wake(self):
        stop=proc(self.c,'/obj/structure/vehicle/carriage/stopmovementloop')
        self.assertIn('deltimer(step_timer)',stop);self.assertIn('release_carriage_glides()',stop)
        start=proc(self.c,'/obj/structure/vehicle/carriage/startmovementloop')
        self.assertIn('if (moving || !gear || !driver_ready())\n\t\treturn',start)
        helpers=self.s.split('// Appearance-only leases.')[1]
        self.assertNotIn('spawn(',helpers);self.assertNotIn('sleep(',helpers)
    def test_explicit_dismount_cargo_and_untie_release_without_needing_arrival(self):
        # Everything leaves a carriage through let_off(), which drops the lease first.
        body=proc(self.c,'/obj/structure/vehicle/carriage/proc/let_off')
        self.assertLess(body.index('A.release_carriage_glide()'),body.index('ontop -= A'))
        self.assertNotRegex(self.c,r'(?m)^\t+(ontop|ontop_o) -= (?!A$)')
    def test_external_movement_and_deletion_retire_carriage_or_member(self):
        for path in ('moved','destroyed'):
            body=proc(self.s,'/datum/carriage_glide_lease/proc/'+path)
            self.assertIn('if (A == carriage)\n\t\trelease()\n\telse\n\t\tA.release_carriage_glide()',body)
    def test_turn_shape_and_pixel_offsets_are_not_written_by_helpers(self):
        s=self.s.split('// Appearance-only leases.')[1]
        for field in ('dir','pixel_x','pixel_y','step_x','step_y','bound_width','bound_height','appearance_flags','movement_mode','fps'):
            self.assertNotRegex(s,rf'\b{field}\s*=(?!=)')
    def test_late_old_listener_cannot_clear_reboarded_lease(self):
        for path in ('moved','destroyed'):
            self.assertIn('if (!carriage || !A || A.carriage_glide_owner != src)',proc(self.s,'/datum/carriage_glide_lease/proc/'+path))
        self.assertIn('if (C && C.carriage_glide == src)',proc(self.s,'/datum/carriage_glide_lease/proc/release'))
    def test_null_callback_arguments_return_before_dereference(self):
        for path in ('moved','destroyed'):
            body=proc(self.s,'/datum/carriage_glide_lease/proc/'+path)
            guard='if (!carriage || !A || A.carriage_glide_owner != src)\n\t\treturn'
            self.assertIn(guard,body)
            self.assertLess(body.index('!A'),body.index('A.carriage_glide_owner'))
    def test_release_unregisters_stale_members_without_restoring_new_owner(self):
        body=proc(self.s,'/datum/carriage_glide_lease/proc/release')
        for event in ('moved','destroyed'):
            self.assertIn(f'\n\t\tGLOB.{event}_event.unregister(A, src, /datum/carriage_glide_lease/proc/{event})',body)
        self.assertIn('if (A.carriage_glide_owner == src)\n\t\t\tA.release_carriage_glide()',body)
        self.assertIn('if (!A)\n\t\t\tcontinue',body)
    def test_shared_force_move_and_destroy_have_no_new_overrides(self):
        self.assertNotIn('/atom/movable/forceMove(',self.s)
        self.assertNotIn('/atom/movable/Destroy(',self.s)
    def test_tack_substitutions_are_exact_before_legacy_projection(self):
        # The harness halves the draft hunger of every animal in a team.
        self.assertEqual(self.c.count('A.simplehunger -= A.animal_draft_hunger_cost() * hill'),1)
        self.assertNotIn('simplehunger -= 1',self.c)

    def test_complete_legacy_transport_projection(self):
        # The carriage moved to carriage.dm. The rest of the legacy file keeps
        # its reviewed changes; undo them and compare with the frozen hash
        # (the earlier frozen projection with the carriage block cut off).
        self.assertNotIn('/obj/structure/vehicle/carriage',self.s.split('// Appearance-only leases.')[0])
        s=self.s.split('// Appearance-only leases.')[0].removesuffix('\n\n')
        # Project out the small-boat propulsion & speed-calibration changes (transports.dm).
        small_boat_helpers = (
            '\n/obj/structure/vehicle/proc/can_paddle_unpowered()\n\treturn FALSE\n\n'
            '/obj/structure/vehicle/proc/has_sleek_hull()\n\treturn FALSE\n\n'
            '/obj/structure/vehicle/proc/water_step_factor(turf/T)\n\treturn 1.0\n\n'
            '/obj/structure/vehicle/proc/driver_active_at_controls()\n'
            '\treturn driver && !driver.stat && !driver.inducedSSD && !(driver.ckey && driver.ssd_check())\n\n'
            '/obj/structure/vehicle/proc/update_step_delay()\n\treturn\n\n'
            '/obj/structure/vehicle/proc/has_free_hand_or_paddle(mob/living/human/M)\n'
            '\treturn M && (!M.l_hand || !M.r_hand || istype(M.l_hand, /obj/item/weapon/paddle) || istype(M.r_hand, /obj/item/weapon/paddle))\n\n'
            '/obj/structure/vehicle/proc/second_crew_paddler()\n'
            '\tif (!driver)\n\t\treturn null\n'
            '\tfor (var/mob/living/human/M in ontop)\n'
            '\t\tif (M == driver || M.stat != CONSCIOUS || M.incapacitated() || M.lying || M.loc != loc)\n\t\t\tcontinue\n'
            '\t\tif (!has_free_hand_or_paddle(M))\n\t\t\tcontinue\n'
            '\t\tif (M.stats && islist(M.stats["stamina"]) && M.stats["stamina"][1] < OAR_MIN_STAMINA)\n\t\t\tcontinue\n'
            '\t\treturn M\n'
            '\treturn null\n'
        )
        self.assertEqual(s.count(small_boat_helpers), 1)
        s = s.replace(small_boat_helpers, '')
        s = s.replace(
            '\tif (moving && driver && !movement_processes)\n'
            '\t\tif (!driver_active_at_controls())\n'
            '\t\t\tmoving = FALSE\n'
            '\t\t\tif (axis)\n'
            '\t\t\t\taxis.currentspeed = 0\n'
            '\t\t\tcontrols_released(driver)\n'
            '\t\t\treturn\n',
            '\tif (moving && driver && !movement_processes)\n',
            1,
        )
        s = s.replace(
            '\t\tif (do_vehicle_check() && (!axis || axis.currentspeed > 0))\n'
            '\t\t\tupdate_step_delay()\n'
            '\t\t\tinterval = vehicle_m_delay + 1\n'
            '\t\t\tdo_move(driver.dir, interval)\n'
            '\t\telse\n'
            '\t\t\tif (axis)\n'
            '\t\t\t\taxis.currentspeed = 0\n'
            '\t\t\tmoving = FALSE\n',
            '\t\tif (do_vehicle_check() && axis.currentspeed > 0)\n'
            '\t\t\tinterval = vehicle_m_delay + 1\n'
            '\t\t\tdo_move(driver.dir, interval)\n'
            '\t\telse\n'
            '\t\t\taxis.currentspeed = 0\n',
            1,
        )
        s = s.replace(
            '/obj/structure/vehicle/proc/stopmovementloop()\n\tmoving = FALSE\n\tif (axis)\n\t\taxis.currentspeed = 0\n',
            '/obj/structure/vehicle/proc/stopmovementloop()\n\tmoving = FALSE\n\taxis.currentspeed = 0\n',
            1,
        )
        s = s.replace('\tvehicle_m_delay = 1.8\n\tmobcapacity = 2\n', '\tvehicle_m_delay = 12\n', 1)
        raft_helpers = (
            '\n/obj/structure/vehicle/raft/can_paddle_unpowered()\n\treturn TRUE\n\n'
            '/obj/structure/vehicle/raft/water_step_factor(turf/T)\n'
            '\tif (!istype(T))\n\t\treturn 1.0\n'
            '\tif (istype(T, /turf/floor/trench/flooded))\n\t\treturn 1.1\n'
            '\tif (istype(T, /turf/floor/beach/water/deep))\n\t\treturn has_sleek_hull() ? 0.95 : 1.05\n'
            '\treturn 1.0\n\n'
            '/obj/structure/vehicle/raft/update_step_delay()\n'
            '\tif (driver)\n\t\tvehicle_m_delay = effective_step_delay(driver.dir)\n'
        )
        self.assertEqual(s.count(raft_helpers), 1)
        s = s.replace(raft_helpers, '')
        s = s.replace('\tif (boat_moored_refusal())\n\t\treturn FALSE\n', '', 1)
        s = s.replace('\t\tif (istype(DT, /turf/floor/beach/sand))\n\t\t\tsmall_craft_beach_feedback(DT)\n', '', 1)
        s = s.replace('\tvehicle_m_delay = 1.4\n', '\tvehicle_m_delay = 12\n', 1)
        s = s.replace('\tvar/tmp/sail_step_interval = 40\n', '', 1)
        boat_helpers = (
            '/obj/structure/vehicle/boat/can_paddle_unpowered()\n\treturn !engine\n\n'
            '/obj/structure/vehicle/boat/has_sleek_hull()\n\treturn TRUE\n\n'
            '/obj/structure/vehicle/boat/water_step_factor(turf/T)\n'
            '\tif (!istype(T))\n\t\treturn 1.0\n'
            '\tif (istype(T, /turf/floor/trench/flooded))\n\t\treturn 1.1\n'
            '\tif (istype(T, /turf/floor/beach/water/deep))\n\t\treturn 0.95\n'
            '\treturn 1.0\n\n'
            '/obj/structure/vehicle/boat/proc/unpowered_paddle_delay()\n'
            '\treturn second_crew_paddler() ? 1.0 : 1.4\n\n'
            '/obj/structure/vehicle/boat/update_step_delay()\n'
            '\tif (!engine && can_paddle_unpowered())\n'
            '\t\tvehicle_m_delay = max(0.4, round(unpowered_paddle_delay() * water_step_factor(loc), 0.2))\n'
            '\telse if (axis && axis.currentspeed > 0)\n'
            '\t\tvar/spd = axis.get_speed()\n'
            '\t\tif (spd > 0)\n'
            '\t\t\tvehicle_m_delay = max(0.2, round(spd * water_step_factor(loc), 0.2))\n\n'
            '/obj/structure/vehicle/boat/startmovementloop()\n'
            '\tif (!engine && can_paddle_unpowered() && axis && axis.currentspeed <= 0)\n'
            '\t\taxis.currentspeed = 1\n'
            '\tupdate_step_delay()\n\t..()\n\n'
            '/// Checks whether a canal step blocks the boat from moving onto destination without using a second literal get_turf(src) call.\n'
            '/obj/structure/vehicle/boat/proc/boat_canal_blocked(turf/destination)\n'
            '\tvar/turf/origin = get_turf(src)\n'
            '\treturn canal_step_blocked(origin, destination)\n\n'
        )
        self.assertEqual(s.count(boat_helpers), 1)
        s = s.replace(boat_helpers, '')
        s = s.replace('\tif (boat_moored_refusal())\n\t\tmoving = FALSE\n\t\tstopmovementloop()\n\t\treturn FALSE\n', '', 1)
        s = s.replace('\t\tif (istype(T, /turf/floor/beach/sand))\n\t\t\tsmall_craft_beach_feedback(T)\n', '', 1)
        # Project the reviewed sail timer and wind changes back to the frozen loop before upkeep_hooks.
        sail_start = s.index('/obj/structure/vehicle/boat/check_sails()')
        sail_end = s.index('/obj/structure/vehicle/boat/updatepassdir()', sail_start)
        s = s[:sail_start] + OLD_BOAT_SAIL_LOOP + s[sail_end:]
        # Project out the tile fuel hook (modular_vehicles/vehicle_fuel.dm).
        fuel_hook = '\t\t\t// Each tile ridden costs fuel (vehicle_fuel.dm).\n\t\t\tburn_drive_fuel()\n'
        self.assertEqual(s.count(fuel_hook), 1)
        s = s.replace(fuel_hook, '')
        # Project out the vehicle upkeep hooks (craft/vehicle_upkeep.dm).
        upkeep_hooks = (
            '\t// Wheels, chains, frames, tanks and harness (craft/vehicle_upkeep.dm).\n\tif (upkeep_attackby(W, user))\n\t\treturn TRUE\n',
            '\t\tvar/turf/upkeep_start = loc\n',
            '\t\tif (loc != upkeep_start)\n\t\t\tupkeep_step(upkeep_start)\n',
            '\tvar/upkeep_why = upkeep_move_refusal()\n\tif (upkeep_why)\n\t\tif (driver)\n\t\t\tto_chat(driver, SPAN_WARNING("\\The [src] won\'t go: [upkeep_why]."))\n\t\tmoving = FALSE\n\t\tstopmovementloop()\n\t\treturn FALSE\n',
            # Banks and slopes (modular_vehicles/vehicle_ground.dm).
            '\t// Banks and slopes ahead (modular_vehicles/vehicle_ground.dm).\n\tif (!terrain_grade_ok())\n\t\treturn FALSE\n',
        )
        for hook in upkeep_hooks:
            self.assertEqual(s.count(hook), 1)
            s = s.replace(hook, '')
        # health moved up to /obj/structure (shared structure damage).
        shared_health='\thealth = 100\n\tvar/customcolor'
        self.assertEqual(s.count(shared_health),1)
        s=s.replace(shared_health,'\tvar/health = 100\n\tvar/customcolor')
        retake='\tif (retake_controls(user))\n\t\treturn\n'
        self.assertEqual(s.count(retake),2)
        s=s.replace(retake,'')
        s=re.sub(r'(?m)^\t+(M|O|user|driver)\.release_carriage_glide\(\)\n','',s)
        s=s.replace('var/m_dir = null, interval = null','var/m_dir = null')
        s=s.replace('\t\tvar/interval = null\n','').replace('\t\t\tinterval = vehicle_m_delay + 1\n','')
        s=s.replace('do_move(driver.dir, interval)','do_move(driver.dir)')
        s=s.replace('spawn(vehicle_m_delay + 1)','spawn(vehicle_m_delay+1)')
        s=re.sub(r'(?m)^\t+M\.settle_on_tile\(\)\n','',s)
        own='\t\t// A rider\'s body can reach into the tile ahead; never hit our own.\n\t\tif (L == driver || (L in ontop))\n\t\t\tcontinue\n'
        self.assertEqual(s.count(own),1)
        s=s.replace(own,'')
        # A motorcycle staggers people or knocks them over (modular_vehicles/vehicle_hits.dm).
        blow = (
            "\t\t// A body on the ground doesn't stop it, nor does one so small.\n"
            '\t\tif (L.stat == DEAD || L.lying || L.prone || L.mob_size <= MOB_SMALL)\n'
            '\t\t\tif (L.stat != DEAD)\n'
            '\t\t\t\tvar/how = L.vehicle_blow(axis.currentspeed, driver.dir, src)\n'
            '\t\t\t\tif (how == "over" || L.mob_size <= MOB_SMALL)\n'
            '\t\t\t\t\tvisible_message(SPAN_WARNING("\\The [src] runs over \\the [L]!"), SPAN_WARNING("You run over \\the [L]!"))\n'
            '\t\t\t\telse if (how == "stagger")\n'
            '\t\t\t\t\tvisible_message(SPAN_WARNING("\\The [src] bumps into \\the [L]!"), SPAN_WARNING("You bump into \\the [L]!"))\n'
            '\t\t\t\telse\n'
            '\t\t\t\t\tvisible_message(SPAN_DANGER("\\The [src] knocks \\the [L] over!"), SPAN_DANGER("You knock \\the [L] over!"))\n'
            '\t\t\tcontinue\n'
            '\t\tblocked = 1\n'
            '\t\tvar/how = L.vehicle_blow(axis.currentspeed, driver.dir, src)\n'
            '\t\tif (how == "stagger")\n'
            '\t\t\tvisible_message(SPAN_WARNING("\\The [src] bumps into \\the [L]!"), SPAN_WARNING("You bump into \\the [L]!"))\n'
            '\t\telse\n'
            '\t\t\tvisible_message(SPAN_DANGER("\\The [src] knocks \\the [L] over!"), SPAN_DANGER("You knock \\the [L] over!"))\n'
        )
        self.assertEqual(s.count(blow), 1)
        s = s.replace(blow, (
            '\t\tif (ishuman(L))\n'
            '\t\t\tvar/mob/living/human/HH = L\n'
            '\t\t\tHH.adjustBruteLoss(rand(7,16)*axis.currentspeed)\n'
            '\t\t\tHH.Weaken(rand(2,5))\n'
            '\t\t\tblocked = 1\n'
            '\t\t\tvisible_message("<span class=\'warning\'>\\The [src] hits \\the [L]!</span>","<span class=\'warning\'>You hit \\the [L]!</span>")\n'
            '\t\telse if (istype(L,/mob/living/simple_animal))\n'
            '\t\t\tvar/mob/living/simple_animal/SA = L\n'
            '\t\t\tSA.health -= rand(7,16)*axis.currentspeed\n'
            '\t\t\tif (SA.mob_size >= 30)\n'
            '\t\t\t\tblocked = 1\n'
            '\t\t\t\tvisible_message("<span class=\'warning\'>\\The [src] hits \\the [SA]!</span>","<span class=\'warning\'>You hit \\the [SA]!</span>")\n'
            '\t\t\telse\n'
            '\t\t\t\tvisible_message("<span class=\'warning\'>\\The [src] runs over \\the [SA]!</span>","<span class=\'warning\'>You run over \\the [SA]!</span>")\n'
        ))
        # Canal steps stop rafts and boats (canals.dm).
        canal_raft='\tif (canal_step_blocked(get_turf(src), DT))\n\t\tto_chat(driver, SPAN_WARNING("The canal steps here. Work a pound lock to pass."))\n\t\treturn FALSE\n'
        canal_boat='\tif (canal_step_blocked(get_turf(src), T))\n\t\tto_chat(driver, SPAN_WARNING("The canal steps here. Work a pound lock to pass."))\n\t\tmoving = FALSE\n\t\tstopmovementloop()\n\t\treturn FALSE\n'
        # The raft's own sheet and the engineless boat description guard (small boats rework).
        for new,old in (("\ticon = 'icons/obj/vehicles/raft.dmi'\n\ticon_state = \"raft\"\n","\ticon = 'icons/obj/vehicles/vehicleparts.dmi'\n\ticon_state = \"raft\"\n"),
                ('/obj/structure/vehicle/boat/proc/update_customdesc()\n\tif (!engine || !fueltank?.reagents)\n\t\treturn\n','/obj/structure/vehicle/boat/proc/update_customdesc()\n')):
            self.assertEqual(s.count(new),1)
            s=s.replace(new,old)
        for canal in (canal_raft,canal_boat):
            self.assertEqual(s.count(canal),1)
            s=s.replace(canal,'')
        # Undo only the reviewed raft-ocean change before the legacy checksum.
        ocean_gate = (
            '\n/obj/structure/vehicle/raft/proc/can_travel_open_sea()\n\treturn FALSE\n\n'
            '/obj/structure/vehicle/raft/do_vehicle_check()\n'
            '\tif (!driver || swamped_refusal())\n\t\treturn FALSE\n'
        )
        self.assertEqual(s.count(ocean_gate), 1)
        s = s.replace(ocean_gate, '/obj/structure/vehicle/raft/do_vehicle_check()\n')
        live_driver_shape = 'if (istype(DT, /turf/floor/beach/water) || istype(DT, /turf/floor/trench/flooded))'
        sea_exception = ' && !can_travel_open_sea()'
        self.assertEqual(s.count(live_driver_shape), 1)
        self.assertEqual(s.count(sea_exception), 1)
        s = s.replace(live_driver_shape, live_driver_shape.replace('if (', 'if (driver && ', 1))
        s = s.replace(sea_exception, '')
        # Project out only the recheck at the end of the boarding delay.
        board = proc(s, '/obj/structure/vehicle/MouseDrop_T')
        boarding_recheck = (
            '\t\t\t\tif (QDELETED(src) || QDELETED(M) || M.anchored || M.driver || '
            '(M in ontop) || ontop.len >= mobcapacity)\n\t\t\t\t\treturn\n'
        )
        self.assertEqual(board.count(boarding_recheck), 1)
        s = s.replace(board, board.replace(boarding_recheck, ''), 1)
        stale='\trelease_stale_ride_glides()\n'
        self.assertEqual(s.count(stale),1)
        s=s.replace(stale,'')
        boat_dead_new = (
            '\tif (driver.stat == UNCONSCIOUS || driver.stat == DEAD)\n'
            '\t\tvisible_message("<span class=\'warning\'>[driver] falls from \\the [src]!</span>","<span class=\'warning\'>You fall from \\the [src]!</span>")\n'
            '\t\tstopmovementloop()\n'
            '\t\tvar/mob/living/human/fallen = driver\n'
            '\t\tfallen.driver = FALSE\n'
            '\t\tSET_LAZY_ON(fallen, driver_vehicle, null)\n'
            '\t\tfallen.pixel_x = 0\n'
            '\t\tfallen.pixel_y = 0\n'
            '\t\tunbuckle_mob()\n'
            '\t\tontop -= fallen\n'
            '\t\tSET_LAZY(driver, null)\n'
            '\t\tupdate_overlay()\n'
            '\t\tupdate_icon()\n'
            '\t\treturn FALSE\n'
        )
        boat_dead_old = (
            '\tif (driver.stat == UNCONSCIOUS || driver.stat == DEAD)\n'
            '\t\tvisible_message("<span class=\'warning\'>[driver] falls from \\the [src]!</span>","<span class=\'warning\'>You fall from \\the [src]!</span>")\n'
            '\t\tstopmovementloop()\n'
            '\t\tdriver.driver = FALSE\n'
            '\t\tSET_LAZY_ON(driver, driver_vehicle, null)\n'
            '\t\tdriver.pixel_x = 0\n'
            '\t\tdriver.pixel_y = 0\n'
            '\t\tunbuckle_mob()\n'
            '\t\tupdate_overlay()\n'
            '\t\tupdate_icon()\n'
            '\t\tontop -= driver\n'
            '\t\tSET_LAZY(driver, null)\n'
        )
        self.assertEqual(s.count(boat_dead_new), 1)
        s = s.replace(boat_dead_new, boat_dead_old, 1)
        headlamp = (
            '\t// The headlamp follows the engine even if it stalls while parked.\n'
            '\tif (light_range && engine && !engine.on)\n'
            '\t\tset_light(0)\n'
        )
        self.assertIn(headlamp, proc(s, '/obj/structure/vehicle/proc/safety_check'),
                      'The reviewed headlamp cleanup changed or moved')
        self.assertEqual(s.count(headlamp), 1, 'Expected exactly one headlamp cleanup block')
        s = s.replace(headlamp, '', 1)
        leased=('\t// Riders and cargo glide with the vehicle for this leg (see the leases below).\n'
            '\tvar/datum/carriage_glide_lease/lease = claim_ride_glides(m_dir, interval)\n\ttry\n')
        self.assertEqual(s.count(leased),1)
        start=s.index(leased);end=s.index('\treturn\n',start)
        body=s[start+len(leased):end]
        tail='\tcatch (var/exception/E)\n\t\tlease.release()\n\t\tthrow E\n\tfor (var/atom/movable/A in lease.members)\n\t\tA.carriage_glide_step = null\n'
        self.assertTrue(body.endswith(tail))
        body=body[:-len(tail)]
        body=re.sub(r'(?m)^\t','',body)
        s=s[:start]+body+s[end:]
        # A boat's change of facing is drawn turning (craft/turn_swing.dm).
        swing=('\tif (driver)\n\t\tvar/was = dir\n\t\tdir = driver.dir\n\t\tbuckle_dir = dir\n'
            '\t\tturn_swing_facing(was) // craft/turn_swing.dm\n')
        self.assertEqual(s.count(swing),1)
        s=s.replace(swing,'\tif (driver)\n\t\tdir = driver.dir\n\t\tbuckle_dir = dir\n')
        # Restore the old motorcycle cover ordering for the frozen projection.
        motorcycle = proc(s, '/obj/structure/vehicle/motorcycle/do_vehicle_check')
        driver_cleared = '\t\t\tSET_LAZY(driver, null)\n'
        rider_unbuckled = '\t\t\tunbuckle_mob()\n'
        refresh_cover = '\t\t\tupdate_overlay()\n'
        refresh_icon = '\t\t\tupdate_icon()\n'
        self.assertEqual(motorcycle.count(driver_cleared + refresh_cover), 2)
        self.assertEqual(motorcycle.count(rider_unbuckled + refresh_icon), 2)
        projected_motorcycle = motorcycle.replace(driver_cleared + refresh_cover, driver_cleared)
        projected_motorcycle = projected_motorcycle.replace(
            rider_unbuckled + refresh_icon, rider_unbuckled + refresh_cover + refresh_icon)
        s = s.replace(motorcycle, projected_motorcycle, 1)
        # Project out only the live cargo recheck in each loading handler.
        cargo_recheck = (
            '\t\t\tif (do_after(user, 40, src) && !QDELETED(O) && !O.anchored && '
            '!(O in ontop_o) && ontop_o.len < storagecapacity)\n'
        )
        legacy_load = '\t\t\tif (do_after(user, 40, src) && ontop_o.len < storagecapacity)\n'
        for path in ('/obj/structure/vehicle/MouseDrop_T', '/obj/structure/vehicle/boat/MouseDrop_T'):
            loading = proc(s, path)
            self.assertEqual(loading.count(cargo_recheck), 1)
            s = s.replace(loading, loading.replace(cargo_recheck, legacy_load), 1)
        # Project out the small craft crossing hooks (naval/strait_boats.dm).
        raft_hook = '\t// Against a linked edge she goes on across (naval/strait_boats.dm).\n\tif (!DT && strait_edge_reached())\n\t\treturn FALSE\n'
        rebuild_guard = '\t// A save or crossing rebuild brings her own engine and tank (crossing_rebuilt).\n\tif (persistence_saved_atom_construction)\n\t\treturn\n'
        self.assertEqual(s.count(raft_hook), 1)
        self.assertEqual(s.count(rebuild_guard), 2)
        s = s.replace(raft_hook, '').replace(rebuild_guard, '')
        # Project out the ridden motorbike edge hook (persistence/region_edge_motorbike.dm).
        bike_hook = '\t// Off a linked map edge the rider goes on (region_edge_motorbike.dm).\n\tif (!T && driver && check_engine() && driver.region_edge_step(driver.dir, TRUE))\n\t\tmoving = FALSE\n\t\tstopmovementloop()\n\t\treturn FALSE\n'
        self.assertEqual(s.count(bike_hook), 1)
        s = s.replace(bike_hook, '')
        # Project out the storey checks: a building's storeys over the road are not in the way (modular_vehicles/vehicle_ground.dm).
        storey_hooks = (
            ('\t\t// What is built up on a building\'s storey or down in its cellar is not in the way (vehicle_ground.dm).\n\t\tif (O.density == TRUE && !vehicle_ground_leaves(O, T))\n',
             '\t\tif (O.density == TRUE)\n'),
            ('\t\t// Nobody up on a building\'s storey or down in its cellar is hit (vehicle_ground.dm).\n\t\tif (vehicle_ground_leaves(L, T))\n\t\t\tcontinue\n', ''),
            ('\t\t\t\tfor(var/obj/structure/OB in TT)\n\t\t\t\t\tif (!vehicle_ground_leaves(OB, TT))\n\t\t\t\t\t\tinvalid = TRUE\n',
             '\t\t\t\tfor(var/obj/structure/OB in TT)\n\t\t\t\t\tinvalid = TRUE\n'),
        )
        s = re.sub(r' // any storey: the storey is checked below$', '', s, flags=re.M)
        for hooked, legacy in storey_hooks:
            self.assertEqual(s.count(hooked), 1)
            s = s.replace(hooked, legacy)
        # Project out the first-spawn guards and the engine rating a load gives back (tests/cable_reload).
        load_guard = '\t// A save or crossing rebuild brings its own engine, tank and controls.\n\tif (persistence_saved_atom_construction)\n\t\treturn\n'
        self.assertEqual(s.count(load_guard), 1)
        s = s.replace(load_guard, '')
        s = s.replace('\tif (persistence_saved_atom_construction)\n\t\treturn\n\tqdel(fueltank)\n', '\tqdel(fueltank)\n')
        s = s.replace('\t\tif (!persistence_saved_atom_construction)\n\t\t\tSET_LAZY_ON(dwheel, origin, src)\n', '\t\tSET_LAZY_ON(dwheel, origin, src)\n')
        s, rating = re.subn(r'\n// The constructor leaves the controls alone.*?(?=////////MOVEMENT)', '', s, count=1, flags=re.S)
        s, restored = re.subn(r'/obj/structure/vehicle/[\w/]+/persistence_restore_finished\(\)\n\t\.\.\(\)\n\trestore_engine_rating\(\d+\)\n\n', '', s)
        self.assertEqual((rating, restored), (1, 3))
        s = s.replace('\tif(engine && fueltank?.reagents)\n', '\tif(engine && fueltank)\n')
        # Project out the lazy fields (code/datums/lazy_fields.dm).
        s = s.replace('SET_LAZY_ON(user, buckled, null)\n\t\t\t\tupdatepassdir()', 'user.buckled = FALSE\n\t\t\t\tupdatepassdir()', 1)
        s = plain_links(s)
        s = re.sub(r'LAZY_VAR\((/[\w/]+), (\w+)\)', r'var\1/\2 = null', s)
        full_tank = 'fueltank = new/obj/item/weapon/reagent_containers/glass/barrel/fueltank/bike/full'
        self.assertEqual(s.count('\tqdel(fueltank)\n\t' + full_tank + '(src)\n'), 1)
        s = s.replace('\tqdel(fueltank)\n\t' + full_tank + '(src)\n', '\t' + full_tank + '\n')
        s = s.replace('leave the [src].")\n\t\t\tdriver.buckled = null\n\t\t\tdriver.pixel_x', 'leave the [src].")\n\t\t\tdriver.buckled  = null\n\t\t\tdriver.pixel_x', 1)
        s = re.sub(r' // (?:carried|owned|holder)$', '', s, flags=re.M)
        for part in ('engine/internal/diesel', 'fueltank/small', 'engine/internal/gasoline', 'fueltank/smalltank', 'fueltank/bike'):
            s = s.replace(part + '(src)\n', part + '\n')
        b=s.encode();self.assertEqual(hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest(),'a2916e33f2d5228ae2774344fc3c7966bf903781')
    def test_ci_is_explicit_source_only_and_preserves_mixed_file_fallback(self):
        s=(ROOT/'scripts/ci_baseline.py').read_text()
        self.assertIn("'carriage_glide': {'files': ('tests/carriage_glide/test_sources.py',)",s)
        entry=s.split("'carriage_glide':",1)[1].split('},',1)[0]
        self.assertNotIn('transports.dm',entry)
        self.assertNotIn('probe.dm',entry)
    def test_ride_regression_compares_every_member_to_the_carriage(self):
        probe=(ROOT/'tests/carriage_glide/ride_probe.dm').read_text()
        runner=(ROOT/'tests/carriage_glide/ride.py').read_text()
        self.assertIn('#include "tests\\\\carriage_glide\\\\ride_probe.dm"',runner)
        self.assertIn('R.glide_size = 4',probe)
        self.assertIn('for(var/key in list("rider", "horse1", "horse2"))',probe)
        self.assertIn('if(row[key] != row["carriage"])',probe)
        self.assertIn('32 * world.tick_lag / max(row["delay"], world.tick_lag)',probe)
        self.assertIn('after["rider_glide"] != 4',probe)
        for gear in ('gear1','gear2','gear3'):self.assertIn('"'+gear+'" = 0',probe)

if __name__=='__main__':unittest.main()

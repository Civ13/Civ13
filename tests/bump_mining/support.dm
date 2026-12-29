#define TRUE 1
#define FALSE 0
#define INCAPACITATION_DEFAULT 1
#define OPPOSITE_DIR(D) turn(D,180)
#define ON_BORDER 1
/world
	visibility = 0
	maxx = 8
	maxy = 8
	maxz = 1
	fps = 10
	turf = /turf
	hub = ""
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Error(exception/E)
	text2file("runtime error: [E]", "errors.txt")
	del(world)
/datum
	var/should_save = TRUE
	var/gcDestroyed = FALSE
	var/gc_destroyed = FALSE
/client
	var/canmove = TRUE
	var/moving = FALSE
/client/New()
	return FALSE
/proc/get_turf(atom/A)
	while (A && !isturf(A))
		A = A.loc
	return A
/obj
	var/flags = 0
	var/throwpass = FALSE
/obj/structure/vehicleparts/frame
// Types and the allowlist var named by the extracted persistence field policy.
/obj/structure/wild
/obj/map_metadata
/obj/covers
/datum/var/map_storage_saved_vars = ""
/obj/structure/window/proc/is_fulltile()
	return FALSE
/mob/proc/limb_work_start(atom/target, delay)
	return 0
/mob/proc/limb_work_stop(number)
	return
/mob
	var/canmove = TRUE
	var/stat = 0
	var/lying = FALSE
	var/prone = FALSE
	var/resting = FALSE
	var/sleeping = FALSE
	var/buckled
	var/riding
	var/riding_mob
	var/using_drone
	var/control_object
	var/incorporeal_move
	var/using_object
	var/using_cannon
	var/football
	var/in_throw_mode
	var/now_pushing
	var/civilization
	var/original_job_title = ""
	var/next_click = -1
	var/next_move = -1
	var/hand = FALSE
	var/obj/item/l_hand
	var/obj/item/r_hand
	var/actions = 0
	var/starts = 0
	var/ends = 0
	var/parent_bumps = 0
/mob/proc/get_active_hand()
	return hand ? l_hand : r_hand
/mob/proc/get_inactive_hand()
	return hand ? r_hand : l_hand
/mob/proc/incapacitated(flags = 1)
	return stat
/mob/proc/restrained()
	return FALSE
/mob/proc/canClick()
	return next_move <= world.time
/mob/proc/getStatCoeff(statname)
	return 1
#define WORK_MINE "mine"
// Labour speed lives in work_speed.dm; an average miner here, as a raw
// time-per-speed wait against the iron pickaxe's speed of 2.
/proc/work_delay(mob/user, base, kind, obj/item/tool)
	return base * 2 / (user.getStatCoeff("strength") * tool.usespeed)
/mob/proc/survival_action_started(atom/target, datum/pickaxe_mining_action/mining_context)
	actions++
	starts++
	return 3
/mob/proc/survival_action_finished(workload)
	if (workload != 3)
		return
	actions--
	ends++
/atom/proc/visible_message(a, b)
	return
/mob/living/Bump(atom/AM, yes)
	parent_bumps++
/mob/living/human/proc/football_bump(atom/A)
	return
/mob/living/human/proc/sprint_collide(atom/A)
	return FALSE // Sprint collision is outside this fixture.
/mob/living/human/proc/try_bump_chopping(atom/A)
	return FALSE // Tree chopping lives in wild.dm; not part of this fixture.
/mob/proc/halt_held_movement_toward(atom/A)
	return // Held-key movement lives in mob_movement.dm; not part of this fixture.
/mob/living/human/probe/bump_mining_authority()
	return TRUE // Explicit headless client/movement ownership seam only.
/obj/item/football
/obj/item
	var/usespeed = 2
/obj/item/weapon/material/pickaxe
/obj/item/weapon/material/pickaxe/steel
/obj/item/weapon/material/kitchen/utensil
	usespeed = 0.2
/turf
	var/is_mineable = FALSE
	var/mining_in_progress = FALSE
	var/effects = 0
/turf/floor/dirt/underground
	density = TRUE
	is_mineable = TRUE
/turf/floor/dirt/underground/empty
	density = FALSE
/turf/proc/collapse_check()
	return
/turf/proc/mining_proc(mob/H)
	effects++ // Fixed output observer; not production yield/RNG acceptance.
/turf/floor/dirt/underground/empty/proc/mining_clear_debris()
	effects++
/datum/progressbar/New(user, delay, target)
	return
/datum/progressbar/proc/update(elapsed)
	return
/proc/playsound(a,b,c,d)
	return
/proc/qdel(datum/D)
	del(D)

#ifdef CIV13_GAMEPLAY_BRIDGE
// Only the unused gather boundary is stubbed here; mining and do_after are production.
/datum/gameplay_action_lease
	var/claims = 0
/datum/gameplay_action_lease/proc/claim_gather_wait(mob/user, atom/target)
	claims++
	return FALSE
/datum/gameplay_action_lease/proc/valid()
	return FALSE
#endif
/datum/resource_work_animation/proc/stop()
	return

// Rendering is intentionally outside this extracted mining-behaviour fixture.
/mob/proc/prepare_resource_work_animation(obj/item/tool, atom/target, duration)
	return null

// Ship construction waits are not exercised by the mining fixture.
/datum/ship_construction
	var/obj/workpiece
/datum/ship_construction/proc/fixture_stationary(atom/target)
	return FALSE
/datum/ship_construction/proc/stationary(mob/user)
	return FALSE

// Stamina outcomes are covered by the full-world weighted stamina probe.
/proc/resource_power_delay(mob/user, delay, base_cost)
	return delay

// The fixture miner has no loose hair penalty and works on a single storey.
/mob/living/human/proc/hair_dusty_work_delay(delay)
	return delay
/proc/same_storey(atom/A, atom/B)
	return TRUE
/proc/storey_out_of_reach(atom/A, atom/B)
	return FALSE

/mob/living/human/var/finished_mining = 0
/proc/resource_work_finished(mob/living/human/miner)
	miner.finished_mining++

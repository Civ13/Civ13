// Titan Chassis Archetypes (Light/Stryder, Medium/Atlas, Heavy/Ogre),
// Shield + Hull + Doomed + Termination + Standard/Nuclear Eject,
// Embark/Disembark, Auto-Titan AI (Follow/Guard), Rodeo + Batteries + Electric Smoke,
// and Core Abilities.

/obj/structure/titan
	name = "Atlas Medium Titan"
	desc = "A heavy bipedal combat chassis with energy shielding, thruster dashes, and an AI core."
	icon_state = "atlas"
	anchored = TRUE
	density = TRUE
	var/chassis_kind = "atlas"
	var/owner_ckey = ""
	var/tmp/mob/living/human/owner_mob
	var/tmp/mob/living/human/pilot
	var/tmp/mob/living/human/rodeo_rider
	var/hull = 500
	var/max_hull = 500
	var/shield = 200
	var/max_shield = 200
	var/doomed = FALSE
	var/doomed_hull = 120
	var/dashes = 2
	var/max_dashes = 2
	var/dash_cooldown = 40
	var/next_dash_recharge = 0
	var/core_meter = 0
	var/core_name = "Salvo Core"
	var/ai_mode = "follow" // "follow" or "guard"
	var/dome_shield_until = 0
	var/smoke_charges = 1
	var/last_damage_time = 0
	var/move_delay = 3
	var/next_move_time = 0
	var/tmp/auto_walking = FALSE
	var/primary_weapon = "40mm Tracker Cannon"
	var/ordnance_weapon = "Tracking Rockets"
	var/tactical_weapon = "Particle Wall"

/obj/structure/titan/stryder
	name = "Stryder Light Titan"
	desc = "High-mobility recon Titan chassis with three dash thrusters and Flight/Sword Core."
	icon_state = "stryder"
	chassis_kind = "stryder"
	hull = 350
	max_hull = 350
	shield = 150
	max_shield = 150
	dashes = 3
	max_dashes = 3
	move_delay = 2
	core_name = "Sword Core"
	primary_weapon = "Leadwall Shotgun"
	ordnance_weapon = "Arc Wave"
	tactical_weapon = "Phase Dash"

/obj/structure/titan/atlas
	name = "Atlas Medium Titan"
	desc = "Balanced frontline Titan chassis with two dash thrusters and Salvo/Laser Core."
	icon_state = "atlas"
	chassis_kind = "atlas"
	hull = 500
	max_hull = 500
	shield = 200
	max_shield = 200
	dashes = 2
	max_dashes = 2
	move_delay = 3
	core_name = "Salvo Core"
	primary_weapon = "40mm Tracker Cannon"
	ordnance_weapon = "Tracking Rockets"
	tactical_weapon = "Particle Wall"

/obj/structure/titan/ogre
	name = "Ogre Heavy Titan"
	desc = "Heavily armored siege Titan chassis with reinforced plating and Flame/Smart Core."
	icon_state = "ogre"
	chassis_kind = "ogre"
	hull = 700
	max_hull = 700
	shield = 250
	max_shield = 250
	dashes = 1
	max_dashes = 1
	move_delay = 4
	core_name = "Flame Core"
	primary_weapon = "T-203 Thermite Launcher"
	ordnance_weapon = "Incendiary Trap"
	tactical_weapon = "Thermal Shield"

/obj/structure/titan/New()
	..()
	processing_objects |= src

/obj/structure/titan/Destroy()
	auto_walking = FALSE
	processing_objects -= src
	give_nothing_off()
	if (pilot)
		disembark_pilot(TRUE)
	if (rodeo_rider)
		SET_WEAK(rodeo_rider, null)
	if (owner_mob && owner_mob.active_titan == src)
		SET_WEAK_ON(owner_mob, active_titan, null)
	return ..()

/// Activates a protective orbital Dome Shield for duration_ds deciseconds.
/obj/structure/titan/proc/activate_dome_shield(duration_ds = 120)
	dome_shield_until = world.time + duration_ds
	give_off(/obj/effect/frontier/dome, duration_ds)
	visible_message("<span class='notice'>[src]'s protective dome shield flickers to life!</span>")

/// Returns TRUE while the orbital Dome Shield is active.
/obj/structure/titan/proc/dome_active()
	return world.time < dome_shield_until

/// Applies damage to shields first, then hull, transitioning to Doomed state at 0 hull.
/obj/structure/titan/proc/take_titan_damage(amount, source_label = "weapon fire")
	if (!isnum(amount) || amount <= 0 || QDELETED(src))
		return FALSE
	if (dome_active())
		visible_message("<span class='notice'>[src]'s dome shield absorbs [source_label]!</span>")
		return FALSE
	last_damage_time = world.time
	var/remaining = amount
	if (shield > 0)
		var/absorbed = min(shield, remaining)
		shield -= absorbed
		remaining -= absorbed
	if (remaining > 0)
		if (!doomed)
			hull = max(0, hull - remaining)
			if (hull <= 0)
				doomed = TRUE
				give_off(/obj/effect/frontier/burning)
				visible_message("<span class='danger'>[src] enters DOOMED state! Hull critical!</span>")
				if (pilot)
					to_chat(pilot, "<span class='danger'>WARNING: Chassis doomed! Eject immediately!</span>")
		else
			doomed_hull = max(0, doomed_hull - remaining)
			if (doomed_hull <= 0)
				destroy_titan()
				return TRUE
	return TRUE

/// Destroys the Titan, killing any pilot still inside unless they ejected.
/obj/structure/titan/proc/destroy_titan()
	var/turf/T = get_turf(src)
	visible_message("<span class='danger'>[src] detonates in a shower of sparks and shrapnel!</span>")
	blast_drawn()
	if (pilot && !QDELETED(pilot))
		var/mob/living/human/P = pilot
		disembark_pilot(TRUE)
		P.adjustBruteLoss(150)
		P.updatehealth()
	if (T)
		for (var/mob/living/M in range(2, T))
			M.adjustBurnLoss(30)
	qdel(src)

/// Embarks H into the Titan cockpit. Returns TRUE on success.
/obj/structure/titan/proc/embark_pilot(mob/living/human/H)
	if (!istype(H) || H.stat != CONSCIOUS || pilot)
		return FALSE
	if (owner_ckey && H.ckey && H.ckey != owner_ckey)
		to_chat(H, "Neural link rejected: this Titan is keyed to another Pilot.")
		return FALSE
	SET_WEAK(pilot, H)
	auto_walking = FALSE
	H.forceMove(src)
	dome_shield_until = 0
	give_nothing_off()
	if (doomed)
		give_off(/obj/effect/frontier/burning)
	kneel_drawn()
	to_chat(H, "<span class='notice'>Neural link established. Welcome back, Pilot.</span>")
	vehicle_mfd_open(H, src)
	return TRUE

/// Disembarks the current pilot beside the Titan.
/obj/structure/titan/proc/disembark_pilot(forced = FALSE)
	if (!pilot)
		return FALSE
	var/mob/living/human/H = pilot
	SET_WEAK(pilot, null)
	vehicle_mfd_close_all(H, src)
	var/turf/T = get_turf(src)
	if (T)
		H.forceMove(T)
	if (!forced)
		kneel_drawn()
		to_chat(H, "Disembarked [src]. Auto-Titan AI engaging ([ai_mode] mode).")
	return TRUE

/// Triggers Standard Eject or Nuclear Eject (destroying the Titan and blasting nearby enemies).
/obj/structure/titan/proc/eject_pilot(nuclear = FALSE)
	if (!pilot)
		return FALSE
	var/mob/living/human/H = pilot
	var/turf/origin = get_turf(src)
	disembark_pilot(TRUE)
	var/turf/dest = origin
	for (var/i in 1 to 4)
		var/turf/next_t = get_step(dest, H.dir)
		if (next_t && !next_t.density)
			dest = next_t
	if (dest)
		H.forceMove(dest)
	to_chat(H, "<span class='notice'>[nuclear ? "Nuclear Eject" : "Eject"] sequence fired! You clear the cockpit!</span>")
	if (nuclear)
		visible_message("<span class='danger'>WARNING: [src] reactor going critical! NUCLEAR EJECT!</span>")
		addtimer(CALLBACK(src, PROC_REF(detonate_nuclear_eject), H), 25)
	else
		qdel(src)
	return TRUE

/// Completes a Nuclear Eject reactor detonation, sparing the ejecting pilot H.
/obj/structure/titan/proc/detonate_nuclear_eject(mob/living/human/H)
	if (QDELETED(src))
		return
	var/turf/blast = get_turf(src)
	if (blast)
		blast_drawn()
		for (var/mob/living/M in range(4, blast))
			if (M == H)
				continue
			M.adjustBurnLoss(140)
			M.adjustBruteLoss(80)
			M.updatehealth()
		for (var/obj/structure/titan/other in range(4, blast))
			if (other != src)
				other.take_titan_damage(350, "nuclear detonation")
	qdel(src)

/// Executes a melee Termination on a Doomed enemy Titan within 1 tile.
/obj/structure/titan/proc/execute_termination(obj/structure/titan/target)
	if (!istype(target) || target == src || !target.doomed || get_dist(src, target) > 1)
		return FALSE
	visible_message("<span class='danger'>[src] executes a brutal Termination on [target]!</span>")
	core_meter = min(100, core_meter + 25)
	target.destroy_titan()
	return TRUE

/// Fires a Titan thruster dash 3 tiles in dir.
/obj/structure/titan/proc/thruster_dash(dir_to_go)
	if (dashes <= 0)
		return FALSE
	dashes--
	next_dash_recharge = world.time + dash_cooldown
	var/turf/from = loc
	for (var/i in 1 to 3)
		var/turf/next_t = get_step(src, dir_to_go)
		if (!next_t || next_t.density)
			break
		forceMove(next_t)
	dash_drawn(from)
	return TRUE

/// Activates the Titan's Core Ability at 100% Core Meter.
/obj/structure/titan/proc/activate_core()
	if (core_meter < 100)
		return FALSE
	core_meter = 0
	visible_message("<span class='danger'>[src] unleashes [core_name]!</span>")
	core_drawn()
	var/turf/T = get_turf(src)
	if (T)
		for (var/mob/living/M in range(5, T))
			if (M == pilot || M == owner_mob)
				continue
			M.adjustBurnLoss(65)
			M.adjustBruteLoss(45)
			M.updatehealth()
		for (var/obj/structure/titan/other in range(5, T))
			if (other != src)
				other.take_titan_damage(260, core_name)
	return TRUE

/// Deploys Electric Smoke around the Titan, damaging and flushing any Rodeo rider.
/obj/structure/titan/proc/deploy_electric_smoke()
	if (smoke_charges <= 0)
		return FALSE
	smoke_charges--
	visible_message("<span class='warning'>[src] vents a crackling cloud of Electric Smoke!</span>")
	give_off(/obj/effect/frontier/smoke, 60)
	if (rodeo_rider && !QDELETED(rodeo_rider))
		rodeo_rider.adjustBurnLoss(35)
		rodeo_rider.updatehealth()
		to_chat(rodeo_rider, "<span class='danger'>Electric smoke shocks you off [src]'s hull!</span>")
		SET_WEAK(rodeo_rider, null)
	return TRUE

/// Rodeo boarding by an enemy Pilot: pulls a Titan Battery and deals 120 hull/shield damage.
/obj/structure/titan/proc/attempt_rodeo(mob/living/human/H)
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return FALSE
	if (rodeo_rider)
		to_chat(H, "Someone is already rodeoing [src].")
		return FALSE
	SET_WEAK(rodeo_rider, H)
	visible_message("<span class='warning'>[H] grapples onto [src]'s hull to pull its battery!</span>")
	if (!do_after(H, 30, src))
		if (rodeo_rider == H)
			SET_WEAK(rodeo_rider, null)
		return FALSE
	if (QDELETED(src) || rodeo_rider != H)
		return FALSE
	SET_WEAK(rodeo_rider, null)
	take_titan_damage(120, "rodeo battery pull")
	var/obj/item/weapon/titan_battery/B = new(get_turf(H))
	H.put_in_hands(B)
	to_chat(H, "<span class='notice'>Pulled a live Titan Battery from [src]!</span>")
	return TRUE

/// Inserts a Titan Battery to restore 100% shield, 100 hull, and 20% Core Meter.
/obj/structure/titan/proc/insert_battery(mob/living/human/H, obj/item/weapon/titan_battery/B)
	if (!istype(H) || !istype(B) || !Adjacent(H))
		return FALSE
	H.unEquip(B, TRUE)
	qdel(B)
	shield = max_shield
	if (!doomed)
		hull = min(max_hull, hull + 100)
	core_meter = min(100, core_meter + 20)
	smoke_charges = min(2, smoke_charges + 1)
	visible_message("<span class='notice'>[H] slots a fresh Titan Battery into [src]!</span>")
	if (pilot)
		to_chat(pilot, "Friendly Pilot inserted a Titan Battery! Shields full, +100 hull, +20% Core.")
	return TRUE

/obj/structure/titan/attackby(obj/item/I, mob/user)
	if (istype(I, /obj/item/weapon/titan_battery) && istype(user, /mob/living/human))
		return insert_battery(user, I)
	return ..()

/obj/structure/titan/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return
	if (!pilot && (!owner_ckey || H.ckey == owner_ckey))
		embark_pilot(H)
	else if (pilot != H)
		attempt_rodeo(H)

/// Steps the Titan one tile in direction if clear on its storey. Optionally executes Termination on a doomed Titan.
/obj/structure/titan/proc/titan_step_dir(direction, allow_termination = FALSE)
	if (QDELETED(src) || !direction)
		return FALSE
	var/turf/next_t = get_step(src, direction)
	if (!next_t)
		return FALSE
	var/obj/structure/titan/blocking = storey_locate(/obj/structure/titan, next_t, src)
	if (blocking)
		if (allow_termination && blocking.doomed)
			execute_termination(blocking)
		return FALSE
	if (next_t.density)
		return FALSE
	for (var/obj/structure/S in storey_contents(next_t, src))
		if (S != src && S.density)
			return FALSE
	var/turf/from = loc
	dir = direction
	forceMove(next_t)
	step_drawn(from)
	return TRUE

/// Returns TRUE when the unpiloted Auto-Titan should continue walking toward owner_mob.
/obj/structure/titan/proc/can_auto_follow()
	if (QDELETED(src) || pilot || ai_mode != "follow")
		return FALSE
	if (!owner_mob || QDELETED(owner_mob) || !isturf(loc) || !isturf(owner_mob.loc) || owner_mob.z != z)
		return FALSE
	return get_dist(src, owner_mob) > 2

/// Steps the Auto-Titan continuously every move_delay ds until within 2 tiles of owner_mob.
/obj/structure/titan/proc/auto_follow_tick()
	auto_walking = FALSE
	if (!can_auto_follow())
		return FALSE
	if (world.time < next_move_time)
		auto_walking = TRUE
		addtimer(CALLBACK(src, PROC_REF(auto_follow_tick)), max(1, next_move_time - world.time), TIMER_UNIQUE | TIMER_OVERRIDE)
		return TRUE
	var/turf/step_t = get_step_towards(src, owner_mob)
	if (!step_t || step_t == loc)
		return FALSE
	var/step_d = get_dir(src, step_t)
	var/moved = titan_step_dir(step_d, allow_termination = FALSE)
	if (!moved && (step_d & (step_d - 1)))
		moved = titan_step_dir(step_d & (NORTH | SOUTH), allow_termination = FALSE) || titan_step_dir(step_d & (EAST | WEST), allow_termination = FALSE)
	if (!moved)
		return FALSE
	next_move_time = world.time + move_delay
	if (can_auto_follow())
		auto_walking = TRUE
		addtimer(CALLBACK(src, PROC_REF(auto_follow_tick)), move_delay, TIMER_UNIQUE | TIMER_OVERRIDE)
	return TRUE

/obj/structure/titan/relaymove(mob/user, direction)
	if (user != pilot || world.time < next_move_time)
		return
	next_move_time = world.time + move_delay
	titan_step_dir(direction, allow_termination = TRUE)

/obj/structure/titan/process()
	if (QDELETED(src))
		return PROCESS_KILL
	// Shield regeneration after 6s out of combat.
	if (shield < max_shield && world.time - last_damage_time >= 60)
		shield = min(max_shield, shield + 10)
	// Dash recharge.
	if (dashes < max_dashes && world.time >= next_dash_recharge)
		dashes++
		next_dash_recharge = world.time + dash_cooldown
	// Passive Core meter build.
	if (core_meter < 100 && pilot)
		core_meter = min(100, core_meter + 1)
	// Auto-Titan AI when unpiloted.
	if (!pilot)
		if (!auto_walking && can_auto_follow())
			auto_follow_tick()
		for (var/mob/living/simple_animal/hostile/target in view(6, src))
			if (target.stat == DEAD)
				continue
			target.adjustBruteLoss(18)
			if (!doing)
				dir = get_dir(src, target)
			look_as("fire", 6)
			frontier_shot(loc, get_turf(target), /obj/effect/frontier/shot/heavy, 46)
			visible_message("<span class='warning'>Auto-Titan [src] fires [primary_weapon] at [target]!</span>")
			break

/obj/item/weapon/titan_battery
	name = "Titan battery"
	desc = "High-energy green power cell. Slot into a friendly Titan to restore shields, hull, and Core charge."
	icon = 'icons/obj/frontier/items.dmi'
	icon_state = "titan_battery"
	item_state = "titan_battery"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_frontier.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_frontier.dmi',
		)
	w_class = ITEM_SIZE_NORMAL

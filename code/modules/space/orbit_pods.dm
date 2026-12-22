// ============================================================
// Module pods and docking (orbital stations, stage C)
// ------------------------------------------------------------
// A module pod is a habitat module packed into one object. In orbit a module
// kit can be released as a pod in front of the person holding it, and an
// undocked module can be folded back into one. A pod has a 5x5 footprint
// (the module it unfolds into) that it checks itself. On its RCS thrusters it
// turns to any heading and pushes any way, burning rocket propellant, and
// drifts by pixels until braked (orbit_drift.dm): space has no drag.
//
// A person with magboots switched on can clamp onto the pod's hull and fly it
// with the movement keys: forward pushes ahead, back brakes, left and right
// turn. They ride along as it turns and drifts.
//
// Docking: steer the pod until its centre lines up four tiles from a module
// core (HABITAT_MODULE_SPACING, the pitch docked modules already use), square
// to the module and at rest, then hard dock it with a wrench. It unfolds in place with habitat_unfold(), and
// the shared wall's hatch joins the two modules; opening it equalises their
// air, and cable runs through it as on any module. Folding a module back is
// the undock: every hatch shut, nobody else inside, no cables and no bunk
// someone keeps as home. Its machines, furniture and air go into the pod.
//
// On a station plane only the station's party may steer, dock or fold; a pod
// released by a party answers only to that party. A pod that runs into
// something stops and is damaged itself: pods are not battering rams.
//
// Nothing here stores world.time; a burn in progress is process-local.
// ============================================================

#define ORBIT_POD_RADIUS 2
#define ORBIT_POD_TANK 60
#define ORBIT_POD_KIT_PROPELLANT 20
// Propellant: one unit per this many px/s of push or brake, one per 45
// degrees of turn. A bump faster than ORBIT_POD_RAM_SPEED px/s buckles it.
#define ORBIT_POD_DV_PER_UNIT 16
#define ORBIT_POD_TURN_PER_UNIT 45
#define ORBIT_POD_RAM_SPEED 24
#define ORBIT_POD_RAM_DAMAGE 25
// One key press while riding: px/s pushed or braked, degrees turned, ticks between presses.
#define ORBIT_POD_KEY_PUSH 8
#define ORBIT_POD_KEY_TURN 15
#define ORBIT_POD_KEY_DELAY 3
// Pixels off square a pod may sit and still hard dock.
#define ORBIT_POD_DOCK_SLACK 4
#define ORBIT_POD_RELEASE_DISTANCE 3
#define ORBIT_POD_CONSOLE_RANGE 12
#define ORBIT_POD_DOCK_DELAY 50
#define ORBIT_POD_FOLD_DELAY 100

var/global/list/orbit_pods = list()

/obj/structure/orbit_pod
	name = "module pod"
	desc = "A habitat module packed tight, with RCS thrusters at its corners. Steer it by its docking view until it lines up four tiles from a module, then hard dock it with a wrench."
	icon = 'icons/obj/orbit_pod.dmi'
	icon_state = "module_pod"
	pixel_x = -64
	pixel_y = -64
	layer = 3.5
	anchored = TRUE
	density = FALSE
	can_buckle = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = FALSE
	var/kind = "quarters"
	var/core_type = /obj/structure/habitat_core
	// A pod straight from a kit is furnished when it unfolds; a folded one
	// carries its own furniture and machines in its contents.
	var/fresh = TRUE
	var/air_oxygen = 0
	var/air_co2 = 0
	var/air_inert = 0
	var/air_temperature = HABITAT_ROOM_C
	var/propellant = ORBIT_POD_KIT_PROPELLANT
	var/integrity = 100
	var/party = null
	var/tmp/last_key = -1000
	var/tmp/firing_until = 0

/obj/structure/orbit_pod/New()
	..()
	orbit_pods |= src

/obj/structure/orbit_pod/Destroy()
	orbit_pods -= src
	return ..()

/obj/structure/orbit_pod/after_load()
	..()
	orbit_heading_drawn()
	update_icon()

/obj/structure/orbit_pod/update_icon()
	if (integrity <= 0)
		icon_state = "module_pod_wrecked"
	else
		icon_state = world.time < firing_until ? "module_pod_firing" : "module_pod"
	// The rider's turned map (orbit_map_turn.dm) shows the pod upright in its new state.
	if (buckled_mob)
		orbit_map_turn_follow(buckled_mob)

// The rider faces the nearest side to the pod's heading.
/obj/structure/orbit_pod/orbit_heading_drawn()
	..()
	if (buckled_mob)
		buckled_mob.set_dir(orbit_heading_side(orbit_heading))
		// The rider's map turns in the same tick as the pod's sprite (orbit_map_turn.dm).
		orbit_map_turn_follow(buckled_mob, TRUE)

// The rider's turned map keeps the pod in the middle as it drifts (orbit_map_turn.dm).
/obj/structure/orbit_pod/orbit_drift_drawn()
	if (buckled_mob)
		orbit_map_turn_follow(buckled_mob)

/// Shows the thrusters firing for a moment.
/obj/structure/orbit_pod/proc/puff()
	firing_until = world.time + 6
	update_icon()
	addtimer(CALLBACK(src, TYPE_PROC_REF(/obj, update_icon)), 7)

/obj/structure/orbit_pod/ex_act(severity)
	return

/// Sets the pod's module kind and core type and renames it.
/obj/structure/orbit_pod/proc/set_kind(new_kind, new_core_type)
	kind = new_kind
	core_type = new_core_type
	name = "[kind] module pod"

// ---------------------------------------------------------------- footprint

// Null when a pod centred on T has room, otherwise "edge", "pod" or "hull".
/// Returns why a pod cannot stand at turf T (edge or pod), or null when it can.
/proc/orbit_pod_blocker(turf/T, obj/structure/orbit_pod/self)
	var/r = ORBIT_POD_RADIUS
	if (!T || !orbit_clear_of_seams(T, r))
		return "edge"
	for (var/obj/structure/orbit_pod/P in orbit_pods)
		if (P != self && !QDELETED(P) && P.z == T.z && abs(P.x - T.x) <= r * 2 && abs(P.y - T.y) <= r * 2)
			return "pod"
	// Lined up to dock, the pod's hull ring takes the shared wall.
	var/obj/structure/habitat_core/port = orbit_pod_dock_core_at(T)
	for (var/turf/F in block(locate(T.x - r, T.y - r, T.z), locate(T.x + r, T.y + r, T.z)))
		if (port && (abs(F.x - T.x) == r || abs(F.y - T.y) == r) && istype(F, /turf/wall/habitat_shell) && orbit_other_ring_core(F, null) == port)
			continue
		if (!istype(F, /turf/floor/space/orbit) || F.density)
			return "hull"
		for (var/obj/O in F) // any storey: a pod is as tall as a module and its decks
			if (O != self && (O.density || istype(O, /obj/structure/habitat_core)))
				return "hull"
	return null

/// Returns the pod whose 5x5 hull covers turf T, other than except, or null.
/proc/orbit_pod_hull_at(turf/T, atom/except)
	if (!T)
		return null
	for (var/obj/structure/orbit_pod/P in orbit_pods)
		if (P != except && !QDELETED(P) && P.z == T.z && abs(P.x - T.x) <= ORBIT_POD_RADIUS && abs(P.y - T.y) <= ORBIT_POD_RADIUS)
			return P
	return null

// The core a pod centred on T lines up with to dock, or null.
/// Returns the habitat core a pod at T would line up to dock with, or null.
/proc/orbit_pod_dock_core_at(turf/T)
	if (!T)
		return null
	for (var/obj/structure/habitat_core/C in habitat_cores)
		if (QDELETED(C) || C.z != T.z)
			continue
		if ((C.x == T.x && abs(C.y - T.y) == HABITAT_MODULE_SPACING) || (C.y == T.y && abs(C.x - T.x) == HABITAT_MODULE_SPACING))
			return C
	return null

/// Returns the module core the pod is lined up with for docking, or null.
/obj/structure/orbit_pod/proc/dock_core()
	return orbit_pod_dock_core_at(get_turf(src))

// ---------------------------------------------------------------- control

// Null when user may steer, dock or fold here, otherwise why not.
/// Returns text saying why user may not use a pod of party at where, or null.
/proc/orbit_pod_party_refusal(mob/user, party, atom/where)
	var/station = orbit_station_party(where)
	if (station && !party_train_may_board(user, station))
		return "This space belongs to [party_train_party_name(station)]."
	if (party && !party_train_may_board(user, party))
		return "This pod answers only to [party_train_party_name(party)]."
	return null

/// Returns a text reason user cannot burn the pod's thrusters now, or null.
/obj/structure/orbit_pod/proc/burn_refusal(mob/user)
	if (!orbit_world())
		return "\The [src] can only fly in orbit."
	. = orbit_pod_party_refusal(user, party, src)
	if (.)
		return
	if (integrity <= 0)
		return "\The [src]'s thrusters are wrecked. Patch its frame with steel first."
	if (propellant < 1)
		return "\The [src] is out of propellant."
	return null

// Costs are the share of a unit the burn is worth, so a key press costs what
// the same burn costs from the menu; the tank only has to hold enough for the
// burn asked for.
/// Returns the propellant a change of px pixels per second costs.
/proc/orbit_pod_push_cost(px)
	return abs(px) / ORBIT_POD_DV_PER_UNIT

/// Returns the propellant a turn of deg degrees costs.
/proc/orbit_pod_turn_cost(deg)
	return abs(deg) / ORBIT_POD_TURN_PER_UNIT

/// Pushes the pod px pixels per second towards heading (its own by default). Returns null or a reason.
/obj/structure/orbit_pod/proc/push(px, heading = null, mob/user)
	. = burn_refusal(user)
	if (.)
		return
	if (!isnum(px) || px <= 0)
		return "Pick how hard to push."
	var/cost = orbit_pod_push_cost(px)
	if (propellant < cost)
		px = propellant * ORBIT_POD_DV_PER_UNIT
		cost = propellant
	propellant = max(0, propellant - cost)
	drift_body().push(px, isnum(heading) ? heading : orbit_heading)
	puff()
	return null

/// Brakes the pod by up to px pixels per second (all of its drift by default). Returns null or a reason.
/obj/structure/orbit_pod/proc/brake(px = null, mob/user)
	. = burn_refusal(user)
	if (.)
		return
	var/datum/vehicle_offset/drift/D = drift_body()
	var/want = isnum(px) ? min(px, D.speed()) : D.speed()
	if (want < ORBIT_DRIFT_REST)
		return "\The [src] is not drifting."
	var/cost = orbit_pod_push_cost(want)
	if (propellant < cost)
		want = propellant * ORBIT_POD_DV_PER_UNIT
		cost = propellant
	propellant = max(0, propellant - cost)
	D.brake(want)
	puff()
	return null

/// Turns the pod by deg degrees (clockwise positive) on its RCS. Returns null or a reason.
/obj/structure/orbit_pod/proc/rcs_turn(deg, mob/user)
	. = burn_refusal(user)
	if (.)
		return
	deg = orbit_heading_delta(0, deg)
	if (!deg)
		return "\The [src] already faces that way."
	var/cost = orbit_pod_turn_cost(deg)
	if (propellant < cost)
		return "\The [src] needs [round(cost, 0.1)] units of propellant for that turn."
	propellant = max(0, propellant - cost)
	var/datum/vehicle_offset/drift/D = drift_body()
	// A turn asked for while it still turns adds to what is left, rather than
	// dropping it, so holding a turn key turns by what it paid for.
	var/left = D.turn_left && D.spin ? D.turn_left * (D.spin > 0 ? 1 : -1) : 0
	D.heading_float = orbit_heading
	D.turn_by(deg + left)
	puff()
	return null

/// Turns the pod to face heading. Returns null or a reason.
/obj/structure/orbit_pod/proc/face(heading, mob/user)
	return rcs_turn(orbit_heading_delta(orbit_heading, heading), user)

/// Returns TRUE while the pod drifts or turns.
/obj/structure/orbit_pod/proc/under_way()
	return orbit_body_drift && !orbit_body_drift.still()

/obj/structure/orbit_pod/orbit_drift_bumped(dir, speed)
	var/turf/T = get_step(src, dir)
	if (orbit_pod_blocker(T, src) == "edge")
		visible_message(SPAN_WARNING("\The [src] stops short of the edge of this stretch of space."))
		return
	// A satellite in the way takes the knock (orbit_satellites.dm).
	for (var/obj/structure/orbit_satellite/S in range(3, src))
		if (get_dist(src, S) == 3 && (get_dir(src, S) & dir))
			S.rammed(speed, dir)
	if (speed < ORBIT_POD_RAM_SPEED)
		visible_message(SPAN_NOTICE("\The [src] nudges into something and stops that way."))
		return
	integrity = max(0, integrity - ORBIT_POD_RAM_DAMAGE)
	update_icon()
	visible_message(SPAN_DANGER("\The [src] bumps into something, its frame buckling[integrity <= 0 ? " and its thrusters wrecked" : ""]."))

/obj/structure/orbit_pod/orbit_drift_stopped()
	if (dock_core() && orbit_heading_cardinal(orbit_heading))
		visible_message(SPAN_NOTICE("\The [src] comes to rest lined up with a docking port."))

// The pod's drift checks its whole 5x5 footprint for the tile ahead.
/datum/vehicle_offset/drift/pod/can_cover(dir)
	var/obj/structure/orbit_pod/P = owner
	if (!istype(P) || QDELETED(P) || !isturf(P.loc))
		return FALSE
	return !orbit_pod_blocker(get_step(P.loc, dir), P)

// The tile step is checked again: the tile ahead was only looked at as the pod
// began to lean over it, and a pod drifting at an angle has moved sideways
// since, so a corner of its footprint may now meet a hull that was clear then.
/datum/vehicle_offset/drift/pod/commit(dir)
	var/obj/structure/orbit_pod/P = owner
	if (!istype(P) || QDELETED(P) || !isturf(P.loc) || orbit_pod_blocker(get_step(P.loc, dir), P))
		return FALSE
	return ..()

/obj/structure/orbit_pod/drift_body(make = TRUE)
	if ((!orbit_body_drift || QDELETED(orbit_body_drift)) && make)
		orbit_body_drift = new /datum/vehicle_offset/drift/pod(src)
		if (buckled_mob)
			orbit_body_drift.carry_at(buckled_mob, 0, 0)
	return orbit_body_drift

// Moves one tile at once (folding, tests). Returns FALSE when blocked.
/// Moves the pod one whole tile in direction, or stops it if blocked. Returns FALSE when it stopped.
/obj/structure/orbit_pod/proc/move_one(direction)
	var/turf/T = get_step(src, direction)
	var/blocker = orbit_pod_blocker(T, src)
	if (blocker)
		if (blocker != "edge")
			integrity = max(0, integrity - ORBIT_POD_RAM_DAMAGE)
			update_icon()
		return FALSE
	loc = T
	if (buckled_mob)
		buckled_mob.forceMove(T)
	return TRUE

// ---------------------------------------------------------------- riding

/// Returns TRUE when H wears magboots with the magnetic pulse on.
/proc/orbit_magboots_on(mob/living/human/H)
	if (!istype(H) || !istype(H.shoes, /obj/item/clothing/shoes/magboots))
		return FALSE
	var/obj/item/clothing/shoes/magboots/B = H.shoes
	return B.magpulse ? TRUE : FALSE

/// Returns a text reason H cannot clamp onto the pod, or null.
/obj/structure/orbit_pod/proc/clamp_refusal(mob/living/human/H)
	if (!orbit_world())
		return "\The [src] can only be ridden in orbit."
	if (buckled_mob)
		return "Someone is already clamped to \the [src]'s hull."
	if (!orbit_magboots_on(H))
		return "You need magboots with the mag-pulse on to stand on \the [src]'s hull."
	if (!within_reach(H, src, ORBIT_POD_RADIUS + 1) || H.z != z)
		return "Get closer to \the [src] first."
	if (H.buckled || H.restrained() || H.stat)
		return "You can't do that now."
	return orbit_pod_party_refusal(H, party, src)

/// Clamps H onto the pod's hull to ride and fly it. Returns TRUE when clamped.
/obj/structure/orbit_pod/proc/clamp_on(mob/living/human/H)
	var/reason = clamp_refusal(H)
	if (reason)
		to_chat(H, SPAN_WARNING(reason))
		return FALSE
	H.forceMove(loc)
	if (!buckle_mob(H))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H]'s magboots clamp onto \the [src]'s hull."), SPAN_NOTICE("Your magboots clamp onto \the [src]. Forward pushes, back brakes, left and right turn, Ctrl with the left or right arrow strafes. Resist to let go."))
	return TRUE

/obj/structure/orbit_pod/post_buckle_mob(mob/living/M)
	var/datum/vehicle_offset/drift/D = drift_body()
	if (M.buckled == src)
		D.carry_at(M, 0, 0)
		M.set_dir(orbit_heading_side(orbit_heading))
	else
		D.drop(M, TRUE)
		vehicle_offset_refile(M)
	// The rider's map turns about the pod from now on, or squares up again (orbit_map_turn.dm),
	orbit_map_turn_rider(M)
	// and their sky with it (orbit_sky.dm).
	orbit_sky_refresh(M)

/obj/structure/orbit_pod/user_buckle_mob(mob/living/M, mob/user)
	if (M == user && ishuman(M))
		clamp_on(M)

// Flying it by key while clamped on.
/obj/structure/orbit_pod/relaymove(mob/living/human/user, direction)
	if (user != buckled_mob || !istype(user) || user.stat || user.restrained())
		return FALSE
	if (world.time < last_key + ORBIT_POD_KEY_DELAY)
		return FALSE
	last_key = world.time
	if (!orbit_magboots_on(user))
		unbuckle_mob()
		to_chat(user, SPAN_WARNING("Without the mag-pulse your boots let go of \the [src]."))
		return FALSE
	var/reason
	switch (direction)
		if (NORTH)
			reason = push(ORBIT_POD_KEY_PUSH, null, user)
		if (SOUTH)
			reason = brake(ORBIT_POD_KEY_PUSH, user)
		if (EAST)
			reason = rcs_turn(ORBIT_POD_KEY_TURN, user)
		if (WEST)
			reason = rcs_turn(-ORBIT_POD_KEY_TURN, user)
	if (reason)
		orbit_eva_notice(user, SPAN_WARNING(reason))
	return TRUE

// Strafing while clamped on: a facing key (Ctrl with the left or right arrow) pushes the
// pod sideways off its heading instead of turning it. Up and down keep their
// ordinary meaning for the rider's facing.
/obj/structure/orbit_pod/rider_face(mob/living/human/user, ndir)
	if (user != buckled_mob || !istype(user) || (ndir != EAST && ndir != WEST))
		return FALSE
	if (user.stat || user.restrained())
		return TRUE
	if (world.time < last_key + ORBIT_POD_KEY_DELAY)
		return TRUE
	last_key = world.time
	if (!orbit_magboots_on(user))
		return FALSE
	var/side = orbit_heading_normal(orbit_heading + (ndir == EAST ? 90 : -90))
	var/reason = push(ORBIT_POD_KEY_PUSH, side, user)
	if (reason)
		orbit_eva_notice(user, SPAN_WARNING(reason))
	return TRUE

// ---------------------------------------------------------------- docking

/// Returns a text reason user cannot dock the pod now, or null.
/obj/structure/orbit_pod/proc/dock_refusal(mob/user)
	if (!orbit_world())
		return "\The [src] can only dock in orbit."
	. = orbit_pod_party_refusal(user, party, src)
	if (.)
		return
	if (under_way())
		return "Wait for \the [src] to stop drifting."
	if (!orbit_heading_cardinal(orbit_heading))
		return "\The [src] is not square to the module. Turn it to face north, east, south or west."
	if (orbit_body_drift && orbit_body_drift.off_square() > ORBIT_POD_DOCK_SLACK)
		return "\The [src] is between tiles. Nudge it square first."
	if (buckled_mob)
		return "Someone is still clamped to \the [src]'s hull."
	if (persistence_save_active())
		return "The world is saving. Try again in a moment."
	if (!dock_core())
		return "\The [src] is not lined up with a module. Steer it so its centre sits four tiles straight out from a module's core."
	. = orbit_attitude_docking_refusal(orbit_station_party(src)) // orbit_attitude.dm
	if (.)
		return
	return habitat_module_refusal(get_turf(src), user)

// What a hard dock asks of the pod, a lamp each, for the docking view
// (docking_view.dm): list(label, lit, what is wrong when it is not).
/// Returns the docking lamps of the pod for user as a list of list(label, lit, fault).
/obj/structure/orbit_pod/proc/docking_lamps(mob/user)
	var/list/lamps = list()
	lamps += list(list("REST", under_way() ? 0 : 1, "Brake until it neither drifts nor turns."))
	lamps += list(list("SQUARE", orbit_heading_cardinal(orbit_heading) ? 1 : 0, "Turn it to face north, east, south or west."))
	lamps += list(list("ON TILE", (orbit_body_drift && orbit_body_drift.off_square() > ORBIT_POD_DOCK_SLACK) ? 0 : 1, "It sits between tiles: nudge it square."))
	lamps += list(list("LINED UP", dock_core() ? 1 : 0, "Its centre must sit four metres straight out from a module's core."))
	var/turned = orbit_attitude_docking_refusal(orbit_station_party(src)) // orbit_attitude.dm
	lamps += list(list("STEADY", turned ? 0 : 1, turned || ""))
	var/blocked = dock_core() ? habitat_module_refusal(get_turf(src), user) : null
	lamps += list(list("CLEAR", blocked ? 0 : 1, blocked || ""))
	return lamps

/// Returns the units of propellant a pod's tank holds.
/proc/orbit_pod_tank()
	return ORBIT_POD_TANK

/// Returns the bump speed, in pixels a second, that buckles a pod's frame.
/proc/orbit_pod_ram_speed()
	return ORBIT_POD_RAM_SPEED

/// Returns the degrees one press of a thruster key turns a pod.
/proc/orbit_pod_key_turn()
	return ORBIT_POD_KEY_TURN

/// Returns the pixels a second one press of a thruster key pushes a pod.
/proc/orbit_pod_key_push()
	return ORBIT_POD_KEY_PUSH

// Unfolds into a module docked to the core it lines up with. Returns the core.
/// Unfolds the pod into a habitat module at its position. Returns the module, or null on failure.
/obj/structure/orbit_pod/proc/hard_dock(mob/user)
	var/turf/T = get_turf(src)
	if (orbit_body_drift)
		orbit_body_drift.stop_dead()
	loc = null
	var/obj/structure/habitat_core/C = habitat_unfold(T, kind, core_type, user ? user.dir : SOUTH, fresh, user)
	if (!C)
		loc = T
		return null
	if (!fresh)
		C.ledger = null
		C.air_oxygen = air_oxygen
		C.air_co2 = air_co2
		C.air_inert = air_inert
		C.air_temperature = air_temperature
	orbit_pod_unpack(src, C)
	log_game("Orbit pod: [user ? key_name(user) : "nobody"] docked a [kind] pod at [C.x],[C.y],[C.z].")
	orbit_attitude_knock_at(C, ORBIT_KNOCK_POD, "a pod hard docking")
	qdel(src)
	return C

// Lays a folded pod's contents out in its new module: furniture and machines
// one to a floor tile around the core, everything else on the core's tile.
/// Unpacks the contents of pod P into habitat core C.
/proc/orbit_pod_unpack(obj/structure/orbit_pod/P, obj/structure/habitat_core/C)
	var/list/slots = list()
	for (var/turf/T in C.interior())
		if (T != get_turf(C))
			slots += T
	var/turf/middle = get_turf(C)
	var/i = 0
	for (var/atom/movable/A in P.contents)
		if (istype(A, /obj/structure) && slots.len)
			A.forceMove(slots[(i % slots.len) + 1])
			i++
		else
			A.forceMove(middle)

/obj/structure/orbit_pod/attackby(obj/item/W, mob/user)
	if (space_transponder_fit(src, W, user)) // space_traffic/spacecraft_transponder.dm
		return
	if (is_tool(W, TOOL_SCREWDRIVER) && space_transponder_remove(src, user))
		return
	if (is_tool(W, TOOL_WRENCH))
		var/reason = dock_refusal(user)
		if (reason)
			to_chat(user, SPAN_WARNING(reason))
			return
		to_chat(user, SPAN_NOTICE("You latch the collars and start driving the docking bolts home..."))
		if (!do_after(user, ORBIT_POD_DOCK_DELAY, src))
			return
		reason = dock_refusal(user)
		if (reason)
			to_chat(user, SPAN_WARNING(reason))
			return
		var/obj/structure/habitat_core/C = hard_dock(user)
		if (C)
			user.visible_message(SPAN_NOTICE("[user] hard docks \the [C.kind] module. Open the hatch to equalise."))
		return
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		var/amount = min(ORBIT_POD_TANK - propellant, W.reagents.get_reagent_amount("rocket_propellant"))
		if (amount <= 0)
			to_chat(user, SPAN_WARNING(propellant >= ORBIT_POD_TANK ? "\The [src]'s tank is full." : "\The [src] takes only rocket propellant."))
			return
		W.reagents.remove_reagent("rocket_propellant", amount)
		propellant += amount
		to_chat(user, SPAN_NOTICE("You fill \the [src]'s RCS tank ([round(propellant)]/[ORBIT_POD_TANK])."))
		return
	if (istype(W, /obj/item/stack/material/steel))
		var/obj/item/stack/material/steel/S = W
		if (integrity >= 100)
			to_chat(user, SPAN_NOTICE("\The [src]'s frame is sound."))
			return
		if (!S.use(2))
			to_chat(user, SPAN_WARNING("You need two sheets of steel."))
			return
		integrity = min(100, integrity + 50)
		to_chat(user, SPAN_NOTICE("You brace \the [src]'s frame ([integrity]%)."))
		return
	return ..()

/obj/structure/orbit_pod/attack_hand(mob/living/human/user)
	if (!istype(user) || !user.client)
		return
	mfd_context_station_used(user, src) // context_mfd.dm: the context display follows the pod being worked
	if (user == buckled_mob)
		orbit_pod_steer(src, user)
		return
	if (orbit_magboots_on(user) && !buckled_mob)
		var/pick = WWinput(user, "Clamp onto \the [src]'s hull to ride it, or work its RCS from here?", name, "Cancel", list("Clamp on", "RCS", "Cancel"))
		if (pick == "Clamp on")
			clamp_on(user)
			return
		if (pick != "RCS")
			return
	orbit_pod_steer(src, user)

/obj/structure/orbit_pod/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("RCS propellant: [round(propellant)]/[ORBIT_POD_TANK]. Frame: [integrity]%."))
	if (space_transponder_box(src))
		to_chat(user, SPAN_NOTICE("Its transponder is [transponder_on ? "on" : "off"]."))
	to_chat(user, SPAN_NOTICE("It faces [orbit_heading] degrees ([orbit_heading_name(orbit_heading)])[under_way() ? " and is drifting [round(drift_speed())] px/s" : ""]."))
	if (buckled_mob)
		to_chat(user, SPAN_NOTICE("[buckled_mob] is clamped to its hull."))
	if (party)
		to_chat(user, SPAN_NOTICE("It answers to [party_train_party_name(party)]."))
	if (dock_core())
		to_chat(user, SPAN_NOTICE("It is lined up with a docking port. Hard dock it with a wrench."))

// The pod's thrusters, at the pod, a console or the steward: the docking view
// (docking_view.dm), with the readings and the thruster buttons in one
// window. anchor is the console or steward it is flown from.
/// Opens the docking view of pod P for user, or says why its thrusters cannot fire.
/proc/orbit_pod_steer(obj/structure/orbit_pod/P, mob/living/human/user, atom/anchor = null)
	var/reason = P.burn_refusal(user)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	docking_view_open(user, P, anchor)

// ---------------------------------------------------------------- release

// Where a kit held by user is released as a pod: a few tiles in front.
/// Returns the turf in front of user where a pod would be released.
/proc/orbit_pod_release_site(mob/user)
	var/turf/T = get_turf(user)
	for (var/i in 1 to ORBIT_POD_RELEASE_DISTANCE)
		T = T ? get_step(T, user.dir) : null
	return T

// Releases kit as a pod. Returns the pod, or null and tells user why not.
/// Releases the module kit K as a pod in front of user. Returns the pod, or null when blocked.
/proc/orbit_pod_release(obj/item/habitat_kit/K, mob/user)
	var/turf/T = orbit_pod_release_site(user)
	var/blocker = orbit_pod_blocker(T, null)
	if (blocker)
		to_chat(user, SPAN_WARNING(blocker == "edge" ? "There is no room before the edge of this stretch of space. Face open space." : "Something is in the way. Face open space with five clear tiles across, a few tiles out."))
		return null
	var/obj/structure/orbit_pod/P = new(T)
	P.set_kind(K.kind, K.core_type)
	P.party = party_train_party_of(user)
	log_game("Orbit pod: [key_name(user)] released a [K.kind] pod at [T.x],[T.y],[T.z].")
	orbit_attitude_knock_at(T, ORBIT_KNOCK_POD, "a pod release")
	user.visible_message(SPAN_NOTICE("[user] releases \a [P] into open space."))
	qdel(K)
	return P

// In orbit a kit can be unfolded where it is or released as a pod. TRUE when
// the choice was handled here.
/// Offers user to unfold kit K here or release it as a pod. Returns TRUE when the kit was handled.
/proc/orbit_kit_offer_pod(obj/item/habitat_kit/K, mob/user)
	if (!orbit_world() || !ishuman(user) || !isturf(user.loc))
		return FALSE
	var/choice = WWinput(user, "Unfold \the [K] where you stand, or release it as a pod to steer and dock?", "Module kit", "Cancel", list("Unfold here", "Release as a pod", "Cancel"))
	if (choice == "Unfold here")
		return FALSE
	if (choice == "Release as a pod" && !QDELETED(K) && K.loc == user)
		orbit_pod_release(K, user)
	return TRUE

// ---------------------------------------------------------------- folding

// Null when user may fold this module back into a pod, otherwise why not.
/// Returns a text reason user cannot fold this module back into a pod, or null.
/obj/structure/habitat_core/proc/fold_refusal(mob/user)
	if (!orbit_world())
		return "Modules only fold back into pods in orbit."
	. = orbit_pod_party_refusal(user, null, src)
	if (.)
		return
	if (persistence_save_active())
		return "The world is saving. Try again in a moment."
	// A module on the next deck out stands on this one (orbit_decks.dm).
	var/obj/structure/habitat_core/resting = deck_module_resting()
	if (resting)
		return "\The [resting.kind] module on the deck [storey_of(resting) > storey_fitting ? "above" : "below"] stands on this one. Fold it first."
	for (var/turf/T in ring())
		var/obj/structure/simple_door/habitat_hatch/H = hatch_at(T)
		if (H && !QDELETED(H) && H.is_open())
			return "Shut every hatch first."
		for (var/obj/structure/cable/cable in T) // any storey: on_module() asks about the deck
			if (on_module(cable))
				return "Take up the cables through the hull first."
	for (var/turf/T in interior())
		for (var/mob/living/M in T) // any storey: on_module() asks about the deck
			if (M != user && M.stat != DEAD && on_module(M))
				return "Everyone else must leave the module first."
		for (var/obj/O in T) // any storey: on_module() asks about the deck
			if (!on_module(O))
				continue
			if (istype(O, /obj/structure/cable))
				return "Take up the cables inside first."
			if (istype(O, /obj/structure/region_gate) || (O != src && istype(O, /obj/structure/habitat_core)))
				return "\The [O] is fixed here and cannot be packed."
			var/obj/structure/bed/B = O
			if (istype(B) && B.persistence_bed_owner_ckey)
				return "Someone keeps a bunk here as their home."
	return null

// Folds this module into a pod on its centre and opens its site to vacuum;
// a docked neighbour keeps the shared wall, sealed. Returns the pod.
/// Folds the module back into a pod, keeping its air. Done by user.
/obj/structure/habitat_core/proc/fold(mob/user)
	var/turf/centre = get_turf(src)
	store_air()
	var/obj/structure/orbit_pod/P = new(centre)
	P.set_kind(kind, type)
	P.fresh = FALSE
	P.air_oxygen = air_oxygen
	P.air_co2 = air_co2
	P.air_inert = air_inert
	P.air_temperature = air_temperature
	P.propellant = 0
	P.set_orbit_heading(0)
	P.party = orbit_station_party(src) || (user ? party_train_party_of(user) : null)
	for (var/turf/T in interior())
		for (var/obj/O in T) // any storey: on_module() asks about the deck
			if (O == src || O == P || istype(O, /obj/effect) || !on_module(O))
				continue
			O.forceMove(P)
	for (var/turf/T in ring())
		var/obj/structure/simple_door/habitat_hatch/H = hatch_at(T)
		var/obj/structure/habitat_core/N = neighbour_through(T)
		if (H)
			qdel(H)
		if (N || orbit_other_ring_core(T, src))
			T.ChangeTurf(/turf/wall/habitat_shell, FALSE, FALSE)
		else
			T.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
	for (var/turf/T in interior())
		T.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
	log_game("Orbit pod: [user ? key_name(user) : "nobody"] folded a [kind] module at [centre.x],[centre.y],[centre.z].")
	qdel(src)
	return P

// Another core whose hull ring T belongs to.
/// Returns another habitat core whose ring includes turf T, or null.
/// Only cores on self's storey count (the main deck when self is null).
/proc/orbit_other_ring_core(turf/T, obj/structure/habitat_core/self)
	var/storey = self ? self.storey_fitting : 0
	for (var/obj/structure/habitat_core/C in range(HABITAT_MODULE_RADIUS, T))
		if (C != self && !QDELETED(C) && C.storey_fitting == storey && max(abs(C.x - T.x), abs(C.y - T.y)) == HABITAT_MODULE_RADIUS)
			return C
	return null

/obj/structure/habitat_core/attackby(obj/item/W, mob/user)
	if (!is_tool(W, TOOL_WRENCH) || !orbit_world())
		return ..()
	var/reason = fold_refusal(user)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	// A module on a deck folds into its kit (orbit_decks.dm).
	if (storey_fitting)
		if (WWinput(user, "Fold this [kind] module back into its kit? Its furniture and machines are packed inside.", "Fold module", "Cancel", list("Fold", "Cancel")) != "Fold")
			return
		to_chat(user, SPAN_NOTICE("You start unbolting the module and packing it down..."))
		if (!do_after(user, ORBIT_POD_FOLD_DELAY, src))
			return
		reason = fold_refusal(user)
		if (reason)
			to_chat(user, SPAN_WARNING(reason))
			return
		var/obj/item/habitat_kit/K = deck_fold(user)
		user.visible_message(SPAN_NOTICE("[user] folds the module into \a [K]."))
		return
	var/warn = (user in breathers_list()) ? " You will be left in open space where you stand." : ""
	if (WWinput(user, "Fold this [kind] module back into a pod?[warn]", "Fold module", "Cancel", list("Fold", "Cancel")) != "Fold")
		return
	to_chat(user, SPAN_NOTICE("You start unbolting the module and packing it down..."))
	if (!do_after(user, ORBIT_POD_FOLD_DELAY, src))
		return
	reason = fold_refusal(user)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	var/obj/structure/orbit_pod/P = fold(user)
	user.visible_message(SPAN_NOTICE("[user] folds the module into \a [P]."))

/// Returns the living mobs inside the module.
/obj/structure/habitat_core/proc/breathers_list()
	var/list/found = list()
	for (var/turf/T in interior())
		for (var/mob/living/M in T) // any storey: on_module() asks about the deck
			if (on_module(M))
				found += M
	return found

// ---------------------------------------------------------------- console

// Pods near a console that it can steer, by name.
/// Returns a map of names to pods that user can steer from this console.
/obj/structure/orbit_console/proc/steerable_pods(mob/user)
	var/list/found = list()
	for (var/obj/structure/orbit_pod/P in orbit_pods)
		if (!QDELETED(P) && P.z == z && get_dist(P, src) <= ORBIT_POD_CONSOLE_RANGE && !P.burn_refusal(user))
			found["[P.name] ([P.x],[P.y])"] = P
	return found

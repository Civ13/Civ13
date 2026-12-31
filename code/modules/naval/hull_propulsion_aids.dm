// ============================================================
// Maritime docking & propulsion aids (PR #10906 backlog item 2b)
// ------------------------------------------------------------
// Three progressive naval propulsion and harbour-handling systems:
//
// 1. Maritime tug towing (/obj/structure/tug_winch, /datum/craft_tow):
//    A powered tug passes a steel hawser to an unpowered, disabled or larger
//    hull lying within NAVAL_TUG_TOW_MAX_GAP tiles. The tug's drives haul the
//    combined mass of both vessels, stepping the towed hull behind the tug
//    without hull-plank self-collision, and can slew a dead hull 90 degrees
//    port or starboard in confined harbour waters.
//
// 2. Azimuth thruster pods (/obj/structure/engine/internal/diesel/azimuth):
//    360-degree steerable diesel-drive pods (Cold War / Modern era). Provide
//    zero-speed yaw authority in open water without rudder way, full 1.0x
//    astern steering efficiency, and lateral crabbing to port or starboard
//    for precise berth approaches.
//
// 3. Small-craft waterjet drives (/obj/structure/engine/internal/turbine/waterjet):
//    Flush-intake marine pump-jets optimised for small craft and fast patrol
//    boats. Deliver high thrust-to-weight on light hulls, crisp high-speed
//    nozzle vectoring without high-speed rudder stiffening, a fast reverse
//    bucket (3.5x hydrodynamic braking and Half Astern capability), and
//    shallow-water intake protection against shoal wear.
// ============================================================

// ---- 1. Azimuth thruster pod & waterjet drive engines ----------------------

/obj/structure/engine/internal/diesel/azimuth
	name = "azimuth thruster pod"
	min_age = 7
	desc = "A 360-degree steerable marine diesel thruster pod. Turns a vessel in her own length without forward way, backs with full steering authority, and crabs her sideways onto a berth."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "diesel_static"
	engineclass = "diesel"
	maxpower = 95
	rated_rpm = 2400
	peak_torque_rpm = 1500
	torque_rise = 1.4
	fuelefficiency = 0.25
	fuels = list("diesel")

/obj/structure/engine/internal/turbine/waterjet
	name = "waterjet drive"
	min_age = 7
	desc = "A flush-intake marine pump-jet with a steering nozzle and reverse bucket. Built for fast small craft and shoal-water patrol boats: turns hard at full speed, stops in a boat's length, and draws clean water over sandbars."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "turbine_static"
	engineclass = "turbine"
	maxpower = 155
	rated_rpm = 6500
	peak_torque_rpm = 0
	torque_rise = 1.45
	fuelefficiency = 0.36
	fuels = ANY_ENGINE_FUELS

/obj/structure/engine/internal/turbine/waterjet/craft_push_factor(datum/craft/C)
	. = ..()
	if (!C || !C.body)
		return .
	var/tiles = C.body.tile_count()
	if (tiles <= HULL_SMALL_MAX_TILES)
		return . * 1.30
	if (tiles <= HULL_BOAT_MAX_TILES)
		return .
	// Pump-jets lose propulsive efficiency pushing heavy deep-displacement ships.
	return . * 0.35

/obj/structure/engine/internal/turbine/waterjet/craft_hop_wear(datum/craft/C)
	// Flush hull intake avoids shoal-water screw wear in shallow coastal water.
	if (C && C.body)
		var/turf/T = C.centre()
		if (istype(T, /turf/floor/beach/water) && !istype(T, /turf/floor/beach/water/deep))
			return
	..()

// ---- Runtime craft fields & propulsion queries -----------------------------

/datum/craft
	// Outgoing tow hawser when acting as the powered tug, or incoming tow when being hauled.
	var/tmp/datum/craft_tow/tow_out = null
	var/tmp/datum/craft_tow/tow_in = null
	// Partner craft whose hull cells may be vacated during a coupled tow transaction.
	var/tmp/datum/craft/tow_ignore_craft = null
	// Lateral crabbing order (-1 port, 0 off, 1 starboard) and water-relative lateral speed (tiles/s).
	var/tmp/crab_dir = 0
	var/tmp/v_crab = 0

/// Returns TRUE when at least one operational azimuth thruster pod is running aboard.
/datum/craft/proc/has_active_azimuth_thruster()
	for (var/datum/craft_drive/fitted/engine/D in drives)
		if (istype(D.source, /obj/structure/engine/internal/diesel/azimuth) && D.ready())
			return TRUE
	return FALSE

/// Returns total active push from running azimuth thruster pods aboard.
/datum/craft/proc/active_azimuth_push()
	. = 0
	for (var/datum/craft_drive/fitted/engine/D in drives)
		if (istype(D.source, /obj/structure/engine/internal/diesel/azimuth) && D.ready())
			. += D.push()

/// Returns TRUE when at least one operational waterjet drive is running aboard.
/datum/craft/proc/has_active_waterjet()
	for (var/datum/craft_drive/fitted/engine/D in drives)
		if (istype(D.source, /obj/structure/engine/internal/turbine/waterjet) && D.ready())
			return TRUE
	return FALSE

/// Returns the share (0..1) of total active mechanical push supplied by waterjet drives.
/datum/craft/proc/active_waterjet_share()
	var/jet = 0
	var/total = 0
	for (var/datum/craft_drive/fitted/D in drives)
		if (D.ready())
			var/p = D.push()
			total += p
			if (istype(D.source, /obj/structure/engine/internal/turbine/waterjet))
				jet += p
	return total > 0 ? clamp(jet / total, 0, 1) : 0

/// Returns the highest reverse telegraph step the craft's active drives support (Half Astern on waterjets, Slow Astern otherwise).
/datum/craft/proc/max_astern_speed()
	if (!can_go_astern())
		return VESSEL_SPEED_STOP
	if (has_active_waterjet() && active_waterjet_share() >= 0.5 && max_speed() >= VESSEL_SPEED_HALF)
		return VESSEL_SPEED_HALF
	return VESSEL_SPEED_SLOW

/// Returns TRUE when the craft is holding position but actively pivoting or crabbing on azimuth thrusters.
/datum/craft/proc/azimuth_maneuvering()
	if (anchored || !has_active_azimuth_thruster())
		return FALSE
	if (crab_dir != 0)
		return TRUE
	if (speed <= 0 && (rudder != 0 || isnum(steer_to)))
		return TRUE
	return FALSE

/// Commands lateral thruster crabbing (-1 port, 1 starboard, 0 stop). Returns null on success or a refusal reason.
/datum/craft/proc/set_crab_order(new_crab)
	if (!new_crab)
		crab_dir = 0
		if (speed <= 0 && abs(v_rel) < NAVAL_COAST_EPSILON && abs(v_crab) < NAVAL_COAST_EPSILON && !azimuth_maneuvering())
			v_crab = 0
			stop_sailing()
		return null
	if (!has_active_azimuth_thruster())
		return "She has no running azimuth thruster pod to crab sideways."
	if (anchored)
		return "Weigh anchor before crabbing her sideways."
	if (grapple)
		return grapple_refusal()
	if (tow_in)
		return "She is under tow from the [tow_in.tug ? tow_in.tug.name : "tug"]."
	crab_dir = new_crab > 0 ? 1 : -1
	dock_warping = FALSE
	start_sailing()
	return null

/// Returns the target lateral crabbing speed in tiles per second (+ starboard, - port).
/datum/craft/proc/commanded_crab_speed()
	if (anchored || !crab_dir || !has_active_azimuth_thruster())
		return 0
	var/pod_push = active_azimuth_push()
	var/eff_mass = max(1, effective_hull_mass())
	var/ratio = clamp(pod_push / (eff_mass * CRAFT_THRUST_HALF), 0.35, 1.25)
	return crab_dir * NAVAL_AZIMUTH_CRAB_SPEED * ratio

// ---- 2. Maritime tug towing (/obj/structure/tug_winch, /datum/craft_tow) ---

/datum/craft_tow
	var/tmp/datum/craft/tug
	var/tmp/datum/craft/towed
	var/tmp/obj/structure/tug_winch/winch // holder
	var/tmp/max_gap = NAVAL_TUG_TOW_MAX_GAP

/datum/craft_tow/Destroy()
	release(null)
	return ..()

/// Releases the towing hawser between tug and towed craft, optionally notifying both crews.
/datum/craft_tow/proc/release(reason = null)
	var/datum/craft/A = tug
	var/datum/craft/B = towed
	var/obj/structure/tug_winch/W = winch
	tug = null
	towed = null
	winch = null
	if (A && A.tow_out == src)
		A.tow_out = null
	if (B && B.tow_in == src)
		B.tow_in = null
	if (W && !QDELETED(W))
		if (W.active_tow == src)
			W.active_tow = null
		W.update_icon()
	if (reason)
		A?.crew_message(SPAN_WARNING(reason))
		B?.crew_message(SPAN_WARNING(reason))

/// Returns the minimum Chebyshev tile gap between any hull cell of A and any hull cell of B, or 999 when unplaced.
/proc/craft_hull_gap(datum/craft/A, datum/craft/B)
	if (!A?.body?.placed() || !B?.body?.placed())
		return 999
	var/list/cells_a = A.body.cells()
	var/list/cells_b = B.body.cells()
	var/turf/OA = A.body.origin()
	var/turf/OB = B.body.origin()
	if (!length(cells_a) || !length(cells_b) || !OA || !OB || OA.z != OB.z)
		return 999
	var/best = 999
	for (var/turf/TA in cells_a)
		for (var/turf/TB in cells_b)
			var/d = max(abs(TA.x - TB.x), abs(TA.y - TB.y))
			if (d < best)
				best = d
				if (best <= 1)
					return best
	return best

/// Returns the vessel's size class (HULL_CLASS_SMALL, HULL_CLASS_BOAT, or HULL_CLASS_SHIP).
/datum/craft/proc/craft_hull_class()
	if (ledger)
		return ledger.hull_class()
	var/tiles = body ? body.tile_count() : 0
	if (tiles <= HULL_SMALL_MAX_TILES)
		return HULL_CLASS_SMALL
	if (tiles <= HULL_BOAT_MAX_TILES)
		return HULL_CLASS_BOAT
	return HULL_CLASS_SHIP

/// Returns the effective mass the craft's drives must push, including any vessel currently under tow.
/datum/craft/proc/effective_hull_mass()
	. = mass()
	if (tow_out && tow_out.towed && tow_out.towed != src)
		. += tow_out.towed.mass()

/// Returns an operational bolted towing winch aboard this craft, or null.
/datum/craft/proc/fitted_tug_winch()
	if (!body || !body.placed())
		return null
	for (var/obj/structure/tug_winch/W in body.aboard())
		if (!QDELETED(W) && W.anchored && !W.broken)
			return W
	return null

/// Validates whether this craft can keep hauling its current tow; casts off with a crew warning if broken.
/datum/craft/proc/check_tow_integrity()
	if (!tow_out)
		return FALSE
	var/datum/craft/target = tow_out.towed
	var/obj/structure/tug_winch/W = tow_out.winch
	var/turf/my_origin = body?.origin()
	var/turf/target_origin = target?.body?.origin()
	if (!target || QDELETED(target) || !body?.placed() || !target.body?.placed() || !my_origin || !target_origin || my_origin.z != target_origin.z)
		tow_out.release("The towing hawser parts as contact with the tow is lost.")
		return FALSE
	if (!W || QDELETED(W) || !W.anchored || W.broken || !(W in body.aboard()))
		tow_out.release("The towing winch lets go and the hawser runs out.")
		return FALSE
	if (sea_dived() || target.sea_dived())
		tow_out.release("The towing hawser is slipped as one hull submerges.")
		return FALSE
	if (target.anchored && (!target.ledger || target.ledger.held()) && target.craft_hull_class() != HULL_CLASS_SMALL)
		tow_out.release("The [target.name] is fast at anchor: the hawser snubbs up tight and slips free.")
		return FALSE
	if (target.ledger?.grounded || target.ledger?.depth_disabled)
		tow_out.release("The [target.name] is hard aground and will not budge on the towline.")
		return FALSE
	var/gap = craft_hull_gap(src, target)
	if (gap > tow_out.max_gap + 2)
		tow_out.release("The [target.name] falls too far astern and the towing hawser parts!")
		return FALSE
	return TRUE

/// Evaluates whether turf D is occupied only by partner's currently placed hull floors/cargo during a coupled tow move.
/datum/craft_body/built/proc/tow_partner_occupies(turf/D)
	var/datum/craft/partner = craft?.tow_ignore_craft
	if (!partner || !partner.body || !partner.body.placed() || !D)
		return FALSE
	return partner.body.contains(D)

/// Steps the towed craft one tile to follow or clear the tug moving in move_dir. Returns TRUE if the coupled step is legal.
/datum/craft/proc/tug_step_with_tow(dest_x, dest_y, move_dir)
	if (!tow_out)
		return body.move_to(dest_x, dest_y, body.heading())
	if (!check_tow_integrity())
		return FALSE
	var/datum/craft/target = tow_out.towed
	var/datum/craft_body/built/tug_body = body
	var/datum/craft_body/built/tow_body = target?.body
	if (!istype(tug_body) || !istype(tow_body))
		return body.move_to(dest_x, dest_y, body.heading())

	var/turf/tow_orig = tow_body.origin()
	var/turf/tow_dest = tow_orig ? get_step(tow_orig, move_dir) : null
	if (!tow_dest)
		last_refusal = "the tow has no sea room"
		return FALSE

	var/gap_before = craft_hull_gap(src, target)
	// Determine whether the tug is moving toward the towed hull (pushing/closing) or pulling away from it.
	var/turf/c_tug = centre()
	var/turf/c_tow = target.centre()
	var/closing = FALSE
	if (c_tug && c_tow)
		var/turf/c_next = get_step(c_tug, move_dir)
		if (c_next && get_dist(c_next, c_tow) < get_dist(c_tug, c_tow))
			closing = TRUE

	// If pulling away while slack still remains (< 2 tiles gap), the tug can take up slack without dragging the tow yet.
	if (!closing && gap_before < 2)
		if (tug_body.can_move_to(dest_x, dest_y, tug_body.heading()))
			return tug_body.move_to(dest_x, dest_y, tug_body.heading())

	if (closing)
		// Pushing / backing toward the tow: advance the towed hull first so its vacated tiles clear for the tug.
		target.tow_ignore_craft = src
		var/tow_ok = tow_body.can_move_to(tow_dest.x, tow_dest.y, tow_body.heading())
		target.tow_ignore_craft = null
		if (!tow_ok)
			last_refusal = "her tow ([target.name]) is blocked: [tow_body.last_refusal]"
			return FALSE
		tow_body.glide_time = tug_body.glide_time
		var/tow_moved = tow_body.move_to(tow_dest.x, tow_dest.y, tow_body.heading())
		tow_body.glide_time = 0
		if (!tow_moved)
			last_refusal = "her tow ([target.name]) could not make way: [tow_body.last_refusal]"
			return FALSE
		var/tug_moved = tug_body.move_to(dest_x, dest_y, tug_body.heading())
		if (!tug_moved)
			last_refusal = tug_body.last_refusal
			return FALSE
		return TRUE

	// Pulling ahead: check that the towed hull will be able to follow into the tug's wake, then step tug -> tow.
	tow_ignore_craft = target
	var/tug_ok = tug_body.can_move_to(dest_x, dest_y, tug_body.heading())
	tow_ignore_craft = null
	if (!tug_ok)
		last_refusal = tug_body.last_refusal
		return FALSE

	target.tow_ignore_craft = src
	var/follow_ok = tow_body.can_move_to(tow_dest.x, tow_dest.y, tow_body.heading())
	target.tow_ignore_craft = null
	if (!follow_ok && gap_before >= tow_out.max_gap)
		last_refusal = "her tow ([target.name]) is held fast: [tow_body.last_refusal]"
		return FALSE

	var/moved_tug = tug_body.move_to(dest_x, dest_y, tug_body.heading())
	if (!moved_tug)
		last_refusal = tug_body.last_refusal
		return FALSE

	if (follow_ok)
		tow_body.glide_time = tug_body.glide_time
		tow_body.move_to(tow_dest.x, tow_dest.y, tow_body.heading())
		tow_body.glide_time = 0
	return TRUE

/// Slews (rotates) the towed hull 90 degrees port (-90) or starboard (+90) using the powered tug's thrust. Returns null on success or a refusal text.
/datum/craft/proc/tug_slew_tow(angle_deg, mob/living/human/actor = null)
	if (!tow_out || !check_tow_integrity())
		return "No vessel is fast on the towing hawser."
	fit_drives()
	if (!has_propulsion())
		return "Start the tug's engine before slewing the tow."
	if (anchored)
		return "Weigh the tug's anchor before slewing the tow."
	var/datum/craft/target = tow_out.towed
	if (!target || !target.body?.placed())
		return "The tow is not afloat."
	if (target.turning_to)
		return "The [target.name] is already swinging round."
	var/new_heading = turn(target.body.heading(), angle_deg > 0 ? -90 : 90)
	// Ignore the tug's own hull only where it does not overlap the rotated footprint!
	// (Do NOT set tow_ignore_craft here so the tow never rotates on top of the tug's deck.)
	if (!target.order_turn(new_heading, TRUE))
		return "The [target.name] has no room to swing [dir2text(new_heading)]: [target.last_refusal]."
	target.course_square()
	burn_drives()
	var/who = actor ? "[actor] on the [name]" : "The [name]"
	crew_message(SPAN_NOTICE("[who] slews the [target.name] round to face [dir2text(new_heading)]."))
	target.crew_message(SPAN_NOTICE("The tug [name] slews our bow round to the [dir2text(new_heading)]."))
	return null

/// Passes a towing hawser from this tug's winch W to nearby craft target. Returns null on success or a refusal string.
/datum/craft/proc/pass_tow_hawser(datum/craft/target, obj/structure/tug_winch/W = null, mob/living/human/actor = null)
	if (!W)
		W = fitted_tug_winch()
	if (!W || !W.anchored || W.broken)
		return "Fit and bolt a towing winch aboard first."
	if (tow_out)
		return "A towing hawser is already fast to the [tow_out.towed ? tow_out.towed.name : "tow"]."
	if (tow_in)
		return "She is already being towed by the [tow_in.tug ? tow_in.tug.name : "tug"]."
	if (grapple)
		return grapple_refusal()
	if (!target || target == src || !target.body?.placed() || !body?.placed())
		return "Bring a commissioned hull alongside within [NAVAL_TUG_TOW_MAX_GAP] tiles first."
	if (sea_dived() || target.sea_dived())
		return "A surface towing hawser cannot be passed while submerged."
	if (target.tow_in || target.tow_out)
		return "The [target.name] already has a towing hawser fast."
	if (target.grapple)
		return "Cast off the boarding grapples on the [target.name] before towing."
	if (target.anchored && (!target.ledger || target.ledger.held()) && target.craft_hull_class() != HULL_CLASS_SMALL)
		return "Have the [target.name] weigh anchor and cast off moorings before taking her in tow."
	if (target.ledger?.grounded || target.ledger?.depth_disabled)
		return "The [target.name] is hard aground or waterlogged; patch and refloat her first."
	var/gap = craft_hull_gap(src, target)
	if (gap > NAVAL_TUG_TOW_MAX_GAP)
		return "The [target.name] lies [gap] tiles off: bring her within [NAVAL_TUG_TOW_MAX_GAP] tiles to pass the hawser."
	// Stop any independent sailing on the towed vessel so the tug has sole charge of her way.
	if (target.speed > 0)
		target.set_speed(VESSEL_SPEED_STOP)
	var/datum/craft_tow/T = new
	T.tug = src
	T.towed = target
	T.winch = W
	tow_out = T
	target.tow_in = T
	W.active_tow = T
	W.update_icon()
	var/who = actor ? "[actor]" : "The crew"
	crew_message(SPAN_NOTICE("[who] makes the towing hawser fast to the [target.name]."))
	target.crew_message(SPAN_NOTICE("A towing hawser from the [name] is made fast aboard."))
	return null

/// Returns nearby commissioned crafts within NAVAL_TUG_TOW_MAX_GAP tiles eligible to receive a tow hawser.
/datum/craft/proc/nearby_tow_candidates()
	. = list()
	if (!body || !body.placed())
		return
	var/list/seen = list()
	seen[src] = TRUE
	for (var/turf/T in body.cells())
		for (var/turf/N in range(NAVAL_TUG_TOW_MAX_GAP, T))
			var/datum/craft/other = craft_at(N)
			if (!other || seen[other])
				continue
			seen[other] = TRUE
			if (craft_hull_gap(src, other) <= NAVAL_TUG_TOW_MAX_GAP)
				. += other

// ---- Towing winch deck structure -------------------------------------------

/obj/structure/tug_winch
	name = "towing winch"
	desc = "A heavy drum winch and towing bitt bolted to a tug's afterdeck. Passes a steel hawser to bring unpowered or larger ships under tow and slew them onto a berth."
	icon = 'icons/obj/naval_gear.dmi'
	icon_state = "sweep_reel"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/broken = FALSE
	var/tmp/datum/craft_tow/active_tow = null

/obj/structure/tug_winch/Destroy()
	if (active_tow)
		active_tow.release("The towing winch breaks loose and the hawser runs free!")
		active_tow = null
	return ..()

/obj/structure/tug_winch/persistence_runtime_var(key)
	if (key == "active_tow")
		return TRUE
	return ..()

/obj/structure/tug_winch/update_icon()
	icon_state = (active_tow && active_tow.towed) ? "sweep_reel_on" : "sweep_reel"

/obj/structure/tug_winch/examine(mob/user, distance)
	..(user, distance)
	if (!anchored)
		to_chat(user, SPAN_WARNING("It is unbolted from the deck; wrench it down before passing a hawser."))
	else if (active_tow && active_tow.towed)
		to_chat(user, SPAN_NOTICE("Its steel hawser stands taut to the [active_tow.towed.name]."))
	else
		to_chat(user, SPAN_NOTICE("Its hawser drum is coiled ready. Click it beside another hull to pass a towline."))

/obj/structure/tug_winch/attackby(obj/item/I, mob/user)
	if (is_tool(I, TOOL_WRENCH))
		if (active_tow)
			to_chat(user, SPAN_WARNING("Cast off the towing hawser before unbolting \the [src]."))
			return TRUE
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		anchored = !anchored
		to_chat(user, SPAN_NOTICE("You [anchored ? "bolt \the [src] fast to the deck" : "unbolt \the [src] from the deck"]."))
		return TRUE
	return ..()

/obj/structure/tug_winch/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (!anchored)
		to_chat(H, SPAN_WARNING("Bolt \the [src] to the deck with a wrench first."))
		return
	var/datum/craft/C = craft_at(get_turf(src))
	if (!C || !C.body?.placed())
		to_chat(H, SPAN_WARNING("\The [src] must stand on the deck of a commissioned vessel."))
		return
	tug_winch_menu(H, C)

/// Interactive menu for passing, slewing or casting off a towline from winch src aboard craft C.
/obj/structure/tug_winch/proc/tug_winch_menu(mob/living/human/H, datum/craft/C)
	if (C.tow_out)
		var/tow_name = C.tow_out.towed ? C.tow_out.towed.name : "vessel"
		var/act = WWinput(H, "Hawser fast to the [tow_name].", name, "Cancel", list("Slew tow to port", "Slew tow to starboard", "Cast off tow", "Cancel"))
		if (!act || act == "Cancel" || QDELETED(src) || !within_reach(H, src) || !C.tow_out)
			return
		switch (act)
			if ("Cast off tow")
				C.tow_out.release("[H] casts off the towing hawser from the [tow_name].")
			if ("Slew tow to port")
				var/why_p = C.tug_slew_tow(-90, H)
				if (why_p)
					to_chat(H, SPAN_WARNING(why_p))
			if ("Slew tow to starboard")
				var/why_s = C.tug_slew_tow(90, H)
				if (why_s)
					to_chat(H, SPAN_WARNING(why_s))
		return

	var/list/candidates = C.nearby_tow_candidates()
	if (!length(candidates))
		to_chat(H, SPAN_WARNING("No other commissioned vessel lies within [NAVAL_TUG_TOW_MAX_GAP] tiles of the hull."))
		return
	var/datum/craft/chosen = null
	if (candidates.len == 1)
		chosen = candidates[1]
	else
		var/list/by_label = list()
		var/list/labels = list()
		for (var/datum/craft/other in candidates)
			var/lbl = "[other.name] ([craft_hull_gap(C, other)] tiles)"
			by_label[lbl] = other
			labels += lbl
		labels += "Cancel"
		var/pick_lbl = WWinput(H, "Pass a towing hawser to which vessel?", name, "Cancel", labels)
		if (!pick_lbl || pick_lbl == "Cancel" || QDELETED(src) || !within_reach(H, src))
			return
		chosen = by_label[pick_lbl]
	if (!chosen)
		return
	var/err = C.pass_tow_hawser(chosen, src, H)
	if (err)
		to_chat(H, SPAN_WARNING(err))

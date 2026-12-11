// ============================================================
// Anti-submarine warfare (docs/anti-submarine-warfare.md)
// ------------------------------------------------------------
// A submerged submarine sits on the sea layer under the ocean, out of reach
// of everything on the surface. Two pieces of 1943 gear let a surface ship
// hunt her:
//
//   - The hydrophone set listens for her. A running boat is heard out to
//     HYDROPHONE_RANGE tiles, a stopped one only close by; the operator gets
//     a bearing and a rough range, never her name.
//   - The depth charge is rolled over the side onto open sea, by hand or
//     from a stern rack. It sinks and goes off DEPTH_CHARGE_FUSE later on the
//     sea layer straight below. A submerged boat with a hull section within
//     DEPTH_CHARGE_REACH tiles of the burst takes the same blow as a mine
//     under her keel (sprung frames and leaks); one right under it takes an
//     extra leak. Over shallows, with no sea layer below, it only throws up
//     a column of water.
//
// Both are Magnetic Mines & Degaussing research (1943). Nothing ticks: a
// charge is one timer, the hydrophone works only while someone listens.
// ============================================================

#define DEPTH_CHARGE_FUSE (4 SECONDS)
#define DEPTH_CHARGE_REACH 2
#define DEPTH_CHARGE_ROLL_TIME (1 SECONDS)
#define DEPTH_CHARGE_RACK_SLOTS 6
#define HYDROPHONE_RANGE 25
#define HYDROPHONE_QUIET_RANGE 6
#define HYDROPHONE_LISTEN_TIME (4 SECONDS)

// ---- The depth charge ----

/obj/item/depth_charge
	name = "depth charge"
	desc = "A steel drum of explosive with a hydrostatic pistol. Roll it over the side onto open sea: it sinks and goes off below the surface, where a submerged boat lies."
	icon = 'icons/obj/naval_asw.dmi'
	icon_state = "depth_charge"
	w_class = ITEM_SIZE_HUGE
	force = 8
	throwforce = 2
	throw_range = 1
	flags = CONDUCT

/obj/item/depth_charge/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Click a tile of open water next to you with it in hand to roll it over the side, or load it into a depth charge rack."))

// Why a charge cannot go into the water here, or null.
/// Returns the reason a depth charge cannot be dropped on T (not open water, or a hull is there), or null when it can.
/proc/depth_charge_drop_problem(turf/T)
	if (!T)
		return "There is nothing there."
	if (!is_liquid_water(T))
		return "A depth charge can only go over the side onto open water."
	if (torpedo_craft_on(T, 0))
		return "There is a hull there."
	for (var/atom/movable/M in T)
		if ((istype(M, /obj/covers) || istype(M, /obj/structure/vehicleparts/frame)) && !M.aloft_in)
			return "There is a hull there."
	return null

/obj/item/depth_charge/afterattack(atom/target, mob/user, proximity, params)
	if (!proximity || !ishuman(user))
		return ..()
	var/turf/T = get_turf(target)
	if (!T || T == get_turf(user))
		return ..()
	var/problem = depth_charge_drop_problem(T)
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return
	user.visible_message(SPAN_NOTICE("[user] heaves \the [src] towards the side."), SPAN_NOTICE("You heave \the [src] towards the side."))
	if (!do_after(user, DEPTH_CHARGE_ROLL_TIME, T) || QDELETED(src) || loc != user)
		return
	problem = depth_charge_drop_problem(T)
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return
	user.drop_from_inventory(src)
	qdel(src)
	depth_charge_sink(T)

// A charge splashes in at T and goes off below a few seconds later.
/// Drops a depth charge into the sea at T and returns the sinking charge effect. If timed is set it explodes on a timer.
/proc/depth_charge_sink(turf/T, timed = TRUE)
	if (!T)
		return null
	T.visible_message(SPAN_WARNING("A depth charge splashes into the sea and sinks."))
	playsound(T, 'sound/effects/watersplash.ogg', 50, TRUE)
	return new /obj/effect/depth_charge_sinking(T, timed)

// The sea layer cell straight under surface turf T, or null.
/// Returns the sea floor turf under T where a depth charge detonates, or null if there is none.
/proc/depth_charge_depth_turf(turf/T)
	if (!T)
		return null
	var/below_z = multiz_level_below(T.z)
	if (!below_z)
		return null
	var/turf/B = locate(T.x, T.y, below_z)
	return sea_layer_cell(B) ? B : null

// The sinking charge: nothing to see but where it went in. It is not saved;
// a charge in the water when the world stops never goes off.
/obj/effect/depth_charge_sinking
	name = "sinking depth charge"
	desc = "Bubbles where a depth charge went in."
	anchored = TRUE
	density = FALSE
	mouse_opacity = 0
	// Off for the probe, which sets it off itself.
	var/run_by_timer = TRUE
	var/tmp/fired = FALSE

/obj/effect/depth_charge_sinking/New(loc, timed = TRUE)
	..()
	run_by_timer = timed
	if (run_by_timer)
		addtimer(CALLBACK(src, PROC_REF(burst)), DEPTH_CHARGE_FUSE)

/obj/effect/depth_charge_sinking/craft_left_behind()
	return TRUE

// The charge goes off. Returns how many submerged boats it shook.
/// Sets off the sinking depth charge, blasting the water below. Does nothing if it already fired.
/obj/effect/depth_charge_sinking/proc/burst()
	. = 0
	if (fired)
		return
	fired = TRUE
	var/turf/T = get_turf(src)
	qdel(src)
	if (!T)
		return
	T.visible_message(SPAN_DANGER("The sea heaves and a great dome of white water bursts up!"))
	playsound(T, 'sound/effects/explosionfar.ogg', 80, TRUE)
	// Down the water storeys: it bursts in the water column under T (torpedo_storeys.dm).
	if (sea_storey_diving_on())
		return depth_charge_storey_burst(T, DEPTH_CHARGE_REACH)
	var/turf/B = depth_charge_depth_turf(T)
	if (!B)
		return
	for (var/obj/structure/vehicleparts/axis/ship/submarine/S in player_submarines.Copy())
		if (QDELETED(S) || !S.submerged)
			continue
		var/turf/here = S.boat_turf()
		if (!here || here.z != B.z || get_dist(here, B) > DEPTH_CHARGE_REACH + 4)
			continue
		var/turf/hit = null
		var/best = INFINITY
		for (var/obj/structure/vehicleparts/frame/F in S.frames())
			var/d = get_dist(F, B)
			if (d < best)
				best = d
				hit = get_turf(F)
		if (!hit || best > DEPTH_CHARGE_REACH)
			continue
		S.crew_message(SPAN_DANGER(best ? "A depth charge goes off close aboard! The whole hull rings." : "A depth charge goes off right against the hull!"))
		var/datum/craft/C = craft_of_axis(S)
		if (C && C.body)
			C.body.mine_damage(hit)
		else
			S.spring_leaks(2)
		if (!best)
			S.spring_leaks(1)
		.++
	blast_at(B)

// The burst stays under water: nothing on the surface is caught in it.
/// Explodes the depth charge at turf B.
/obj/effect/depth_charge_sinking/proc/blast_at(turf/B)
	explosion(B, -1, 0, 2, 0, z_transfer = 0, create_smoke = FALSE)

// ---- The stern rack ----

/obj/structure/depth_charge_rack
	name = "depth charge rack"
	desc = "An inclined steel rack bolted to a stern. Load it with depth charges and pull the release: it rolls one off the end onto the sea behind the ship."
	icon = 'icons/obj/naval_asw.dmi'
	icon_state = "depth_charge_rack"
	anchored = FALSE
	density = TRUE
	flags = CONDUCT
	dir = SOUTH
	var/charges = 0

/obj/structure/depth_charge_rack/update_icon()
	icon_state = charges ? "depth_charge_rack_loaded" : "depth_charge_rack"

// The tile it rolls onto: the first one past the rack's own hull along its
// line, or null.
/// Returns the turf where a charge from the rack would land, or null if it would not clear the ship.
/obj/structure/depth_charge_rack/proc/drop_turf()
	var/turf/T = get_turf(src)
	var/datum/craft/C = null
	if (T)
		C = torpedo_craft_at(T)
	for (var/i = 1, i <= 30 && T, i++)
		T = get_step(T, dir)
		if (!T)
			return null
		if (!C || !C.body || !C.body.contains(T))
			return T
	return null

// Why it cannot release a charge now, or null.
/// Returns the reason the rack cannot release a charge now, or null if it can.
/obj/structure/depth_charge_rack/proc/release_problem()
	if (!charges)
		return "\The [src] is empty."
	if (!anchored)
		return "Bolt \the [src] down first."
	var/turf/T = drop_turf()
	if (!T || !is_liquid_water(T) || torpedo_craft_at(T))
		return "\The [src] does not point out over open water."
	return null

// Rolls one charge off the end. Returns the turf it went in at, or null.
// timed is FALSE only for the probe, which sets charges off itself.
/// Releases a depth charge from the rack. Returns null and warns user if it cannot.
/obj/structure/depth_charge_rack/proc/release(mob/user, timed = TRUE)
	var/problem = release_problem()
	if (problem)
		if (user)
			to_chat(user, SPAN_WARNING(problem))
		return null
	var/turf/T = drop_turf()
	charges--
	update_icon()
	playsound(loc, 'sound/effects/clang.ogg', 40, TRUE)
	visible_message(SPAN_WARNING("\The [src] lets go and a depth charge rolls off the end!"))
	depth_charge_sink(T, timed)
	return T

/obj/structure/depth_charge_rack/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	if (!anchored)
		set_dir(turn(dir, -90))
		H.visible_message(SPAN_NOTICE("[H] swings \the [src] round to face [dir2text(dir)]."))
		return
	release(H)

/obj/structure/depth_charge_rack/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(user)
		return
	if (istype(W, /obj/item/depth_charge))
		if (charges >= DEPTH_CHARGE_RACK_SLOTS)
			to_chat(user, SPAN_WARNING("\The [src] is full."))
			return
		user.drop_from_inventory(W)
		qdel(W)
		charges++
		update_icon()
		user.visible_message(SPAN_NOTICE("[user] rolls a depth charge onto \the [src]."), SPAN_NOTICE("You roll a depth charge onto \the [src] ([charges]/[DEPTH_CHARGE_RACK_SLOTS])."))
		return
	return ..()

// Unloads a charge by hand.
/obj/structure/depth_charge_rack/AltClick(mob/living/human/user)
	if (!istype(user) || !user.Adjacent(src) || !charges)
		return ..()
	charges--
	update_icon()
	var/obj/item/depth_charge/D = new(get_turf(user))
	user.put_in_hands(D)
	to_chat(user, SPAN_NOTICE("You lift a depth charge off \the [src]."))

/obj/structure/depth_charge_rack/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("It faces [dir2text(dir)] and holds [charges] of [DEPTH_CHARGE_RACK_SLOTS] charges[anchored ? "" : ". It is not bolted down: click it to swing it round"]. Alt-click to lift a charge off."))

/obj/structure/depth_charge_rack/Destroy()
	if (charges && isturf(loc))
		for (var/i = 1, i <= charges, i++)
			new /obj/item/depth_charge(loc)
	charges = 0
	return ..()

// ---- The hydrophone ----

/obj/structure/hydrophone
	name = "hydrophone set"
	desc = "A listening set with a microphone slung over the side. Put on the headphones and listen: a submarine's screws carry a long way under water."
	icon = 'icons/obj/naval_asw.dmi'
	icon_state = "hydrophone"
	anchored = FALSE
	density = TRUE
	flags = CONDUCT
	var/tmp/listening = FALSE

// Why it hears nothing from here, or null.
/// Returns the reason the hydrophone cannot listen now, or null if it can.
/obj/structure/hydrophone/proc/listen_problem()
	var/turf/T = get_turf(src)
	if (!T)
		return "There is nothing to listen to here."
	if (!anchored)
		return "Bolt \the [src] down first."
	var/near_water = FALSE
	for (var/turf/N in range(1, T))
		if (is_liquid_water(N))
			near_water = TRUE
			break
	if (!near_water && !torpedo_craft_at(T))
		return "\The [src] must stand on a deck or beside the water to hang its microphone over the side."
	return null

// What it hears from where it stands: one line per submerged boat.
/// Returns text lines describing the submerged submarines the hydrophone can hear.
/obj/structure/hydrophone/proc/hydrophone_lines()
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	// Down the water storeys: boats dived on this level (torpedo_storeys.dm).
	if (sea_storey_diving_on())
		return hydrophone_storey_lines(here, HYDROPHONE_RANGE, HYDROPHONE_QUIET_RANGE)
	var/below_z = multiz_level_below(here.z)
	if (!below_z)
		return
	var/turf/under = locate(here.x, here.y, below_z)
	for (var/obj/structure/vehicleparts/axis/ship/submarine/S in player_submarines)
		if (QDELETED(S) || !S.submerged)
			continue
		var/turf/T = S.boat_turf()
		if (!T || T.z != below_z)
			continue
		var/d = get_dist(T, under)
		var/running = S.moving && S.engine && S.engine.on
		if (d > (running ? HYDROPHONE_RANGE : HYDROPHONE_QUIET_RANGE))
			continue
		var/range_text = d <= HYDROPHONE_QUIET_RANGE ? "close, about [max(1, d)] tiles" : "about [round(d, 5)] tiles"
		. += running ? "Screws: a submerged boat [submarine_bearing(under, T)], [range_text], running." : "Machinery: a stopped boat [submarine_bearing(under, T)], [range_text]."

/obj/structure/hydrophone/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	var/problem = listen_problem()
	if (problem)
		to_chat(H, SPAN_WARNING(problem))
		return
	if (listening)
		to_chat(H, SPAN_WARNING("Someone is already listening on \the [src]."))
		return
	listening = TRUE
	H.visible_message(SPAN_NOTICE("[H] puts on the headphones of \the [src] and listens."), SPAN_NOTICE("You put on the headphones and listen to the sea..."))
	var/ok = do_after(H, HYDROPHONE_LISTEN_TIME, src)
	listening = FALSE
	if (!ok || QDELETED(src))
		return
	var/list/lines = hydrophone_lines()
	if (!lines.len)
		to_chat(H, SPAN_NOTICE("Only the sea. No boat is running within [HYDROPHONE_RANGE] tiles."))
		return
	for (var/line in lines)
		to_chat(H, SPAN_NOTICE(line))

/obj/structure/hydrophone/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(user)
		return
	return ..()

/obj/structure/hydrophone/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Bolted to a deck or a quay over the sea, it hears a running submarine out to [HYDROPHONE_RANGE] tiles and a stopped one within [HYDROPHONE_QUIET_RANGE].[anchored ? "" : " It is not bolted down."]"))

#undef DEPTH_CHARGE_FUSE
#undef DEPTH_CHARGE_REACH
#undef DEPTH_CHARGE_ROLL_TIME
#undef DEPTH_CHARGE_RACK_SLOTS
#undef HYDROPHONE_RANGE
#undef HYDROPHONE_QUIET_RANGE
#undef HYDROPHONE_LISTEN_TIME

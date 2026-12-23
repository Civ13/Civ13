// ============================================================
// Riding a motorcycle, forklift or flying mop over a linked map edge
// (docs/edge-crossings.md, "Vehicles")
// ------------------------------------------------------------
// The rider of a running motorcycle or forklift, or of a flying mop, who
// meets a linked edge goes on as a walker does (region_edge.dm). The vehicle
// is recorded as they leave: type, health, name, paint, heading, gear, engine
// tune and state, and every reagent in the fuel tank. It is held in the gate
// until they are gone, then removed here, and built again under them on the
// far side with the rider back at the handles. A refused crossing puts it back
// and seats them again.
//
// Nothing rides along with it: a passenger, a structure on the rack, a load on
// the forks or anything stowed inside refuses the crossing with a reason, so
// nothing is ever left behind or lost.
// ============================================================

/obj/structure/vehicle/var/region_motorbike_id = null

/obj/structure/region_gate/land_edge/var/obj/structure/vehicle/motorbike = null
/obj/structure/region_gate/land_edge/var/turf/motorbike_from = null
/obj/structure/region_gate/land_edge/var/motorbike_held = FALSE

/// Returns TRUE for the ridden vehicles that cross a land edge by this way.
/proc/region_edge_ridden_ok(path)
	return ispath(path, /obj/structure/vehicle/motorcycle/m125) || ispath(path, /obj/structure/vehicle/motorcycle/forklift) || ispath(path, /obj/structure/vehicle/magic/mop)

/// Returns the reason V cannot carry its rider H over the edge, or null.
/proc/region_edge_ridden_refusal(obj/structure/vehicle/V, mob/living/human/H)
	if (!istype(V) || QDELETED(V) || !region_edge_ridden_ok(V.type) || !isturf(V.loc) || V.driver != H)
		return "You cannot ride that across."
	for (var/mob/M in V.ontop)
		if (M != H)
			return "\The [V] cannot carry [M] across. Have them get off and walk on."
	if (length(V.ontop_o))
		return "Unload what is on \the [V] before riding across."
	var/obj/structure/vehicle/motorcycle/forklift/F = V
	if (istype(F) && F.load)
		return "Set down \the [F.load] before driving \the [F] across."
	for (var/atom/movable/A in V)
		if (A != V.dwheel && A != V.engine && A != V.fueltank && !region_travel_ignorable(A))
			return "Take \the [A] out of \the [V] before riding across."
	if (V.engine && (!V.fueltank || !V.fueltank.reagents))
		return "\The [V] has no fuel tank."
	// Never let the rider go on without the vehicle: an unrecordable one stays with them.
	if (!region_edge_motorbike_record(V))
		return "\The [V] cannot be carried across in this state (too much or too many kinds of fuel, or an oversized engine)."
	return null

/// Puts H in the saddle of V with the controls in hand. Returns TRUE on success.
/proc/region_edge_ridden_mount(obj/structure/vehicle/V, mob/living/human/H)
	if (!istype(V) || !istype(H) || QDELETED(V) || V.driver || length(V.ontop) || H.buckled || H.driver || H.driver_vehicle || !isturf(V.loc) || !within_reach(V, H) || !V.dwheel)
		return FALSE
	if (!H.put_in_active_hand(V.dwheel) && !H.put_in_inactive_hand(V.dwheel))
		to_chat(H, SPAN_WARNING("You need a free hand for the controls of \the [V]."))
		return FALSE
	H.forceMove(get_turf(V))
	if (!V.buckle_mob(H))
		H.remove_from_mob(V.dwheel)
		V.dwheel.forceMove(V)
		return FALSE
	SET_LAZY_ON(V, driver, H)
	H.driver = TRUE
	SET_LAZY_ON(H, driver_vehicle, V)
	V.ontop |= H
	V.dir = H.dir
	V.update_overlay()
	V.update_icon()
	return TRUE

/// Takes H off V, leaving the controls on it.
/proc/region_edge_ridden_dismount(obj/structure/vehicle/V, mob/living/human/H)
	var/obj/structure/vehicle/magic/mop/M = V
	if (istype(M))
		M.dismount_driver(H)
		return
	if (V.dwheel)
		if (H.l_hand == V.dwheel || H.r_hand == V.dwheel)
			H.remove_from_mob(V.dwheel)
		V.dwheel.forceMove(V)
	H.release_carriage_glide()
	V.ontop -= H
	H.pixel_x = 0
	H.pixel_y = 0
	H.driver = FALSE
	V.unbuckle_mob()
	SET_LAZY_ON(H, driver_vehicle, null)
	SET_LAZY_ON(V, driver, null)
	H.update_icons()
	V.update_overlay()
	V.update_icon()

/// Returns the crossing id of V, creating it if needed.
/obj/structure/vehicle/proc/ensure_region_motorbike_id()
	if (!region_edge_bike_id_valid(region_motorbike_id))
		region_motorbike_id = md5("motorbike|[world.realtime]|[rand(1, 1000000000)]|\ref[src]")
	return region_motorbike_id

/proc/region_edge_motorbike_label(text, fallback)
	return (istext(text) && length(text) && length(text) <= 40 && !findtext(text, "<") && !findtext(text, "\"")) ? text : fallback

/// The record of V as its rider leaves, or null when it cannot cross.
/proc/region_edge_motorbike_record(obj/structure/vehicle/V)
	if (!istype(V) || QDELETED(V) || !region_edge_ridden_ok(V.type))
		return null
	var/list/R = list("type" = "[V.type]", "health" = clamp(round(V.health), 1, initial(V.health)), "name" = region_edge_motorbike_label(V.name, initial(V.name)), "dir" = (V.dir in cardinal) ? V.dir : SOUTH)
	if (istext(V.customcolor) && length(V.customcolor) <= 9 && copytext(V.customcolor, 1, 2) == "#")
		R["color"] = V.customcolor
	if (V.axis)
		R["speed"] = clamp(round(V.axis.currentspeed), 0, V.axis.speeds)
	var/obj/structure/vehicle/magic/mop/M = V
	if (istype(M))
		R["on"] = M.on ? 1 : 0
	if (V.engine)
		var/obj/structure/engine/internal/E = V.engine
		R["engine"] = list("on" = E.on ? 1 : 0, "broken" = E.broken ? 1 : 0, "size" = E.enginesize, "power" = E.maxpower, "efficiency" = E.fuelefficiency, "weight" = E.weight)
		var/list/fuel = list()
		if (V.fueltank && V.fueltank.reagents)
			for (var/datum/reagent/G in V.fueltank.reagents.reagent_list)
				if (G.volume > 0)
					fuel[G.id] = G.volume
		R["fuel"] = fuel
	var/list/upkeep = V.upkeep_record()
	if (length(upkeep))
		R["upkeep"] = upkeep
	return region_edge_motorbike_valid(R) ? R : null

/proc/region_edge_motorbike_valid(list/R)
	if (!islist(R) || !istext(R["type"]) || !isnum(R["health"]) || !istext(R["name"]) || !isnum(R["dir"]))
		return FALSE
	var/obj/structure/vehicle/path = text2path(R["type"])
	if (!region_edge_ridden_ok(path) || R["health"] < 1 || R["health"] > initial(path.health) || !(R["dir"] in cardinal))
		return FALSE
	if (!isnull(R["color"]) && !istext(R["color"]))
		return FALSE
	if (!isnull(R["speed"]) && (!isnum(R["speed"]) || R["speed"] < 0 || R["speed"] > 3))
		return FALSE
	if (!isnull(R["upkeep"]) && !upkeep_record_ok(R["upkeep"]))
		return FALSE
	var/list/E = R["engine"]
	if (!isnull(E))
		if (!islist(E) || !isnum(E["size"]) || !isnum(E["power"]) || !isnum(E["efficiency"]) || !isnum(E["weight"]) || E["size"] <= 0 || E["size"] > 10000 || E["power"] < 0 || E["power"] > 10000)
			return FALSE
		var/list/F = R["fuel"]
		if (!islist(F) || F.len > 10)
			return FALSE
		for (var/id in F)
			if (!istext(id) || !isnum(F[id]) || F[id] <= 0 || F[id] > 10000)
				return FALSE
	return TRUE

/// Builds the vehicle of record R on T. Sleeps while it finishes its own setup.
/proc/region_edge_motorbike_build(list/R, turf/T, id = null)
	if (!region_edge_motorbike_valid(R) || !istype(T))
		return null
	var/path = text2path(R["type"])
	var/obj/structure/vehicle/V = new path(T)
	if (istext(R["color"]))
		V.customcolor = R["color"]
	// A motorcycle tunes its engine and fits its tank a tick or two after New().
	sleep(4)
	if (QDELETED(V))
		return null
	V.health = R["health"]
	V.name = R["name"]
	V.dir = R["dir"]
	V.upkeep_apply(R["upkeep"])
	if (region_edge_bike_id_valid(id))
		V.region_motorbike_id = id
	var/list/E = R["engine"]
	if (islist(E) && V.engine)
		V.engine.enginesize = E["size"]
		V.engine.maxpower = E["power"]
		V.engine.fuelefficiency = E["efficiency"]
		V.engine.weight = E["weight"]
		V.engine.broken = !!E["broken"]
		if (V.fueltank && V.fueltank.reagents)
			V.fueltank.reagents.clear_reagents()
			var/list/F = R["fuel"]
			for (var/fuel in F)
				V.fueltank.reagents.add_reagent(fuel, F[fuel])
	var/obj/structure/vehicle/motorcycle/C = V
	if (istype(C))
		C.do_color(V.customcolor)
		C.update_customdesc()
	return V

/// Brings the engine, gear or magic of V back to how R left it, once H is aboard.
/proc/region_edge_motorbike_resume(obj/structure/vehicle/V, list/R, mob/living/human/H)
	var/obj/structure/vehicle/magic/mop/M = V
	if (istype(M))
		if (R["on"] && V.driver == H)
			M.toggle_power(H)
		return
	var/list/E = R["engine"]
	if (!islist(E) || !V.engine || !E["on"] || V.engine.broken || !V.fueltank || V.fueltank.reagents.total_volume <= 0)
		return
	V.engine.turn_on(H)
	if (!V.engine.on)
		return
	V.set_light(3)
	V.running_sound()
	if (V.axis && isnum(R["speed"]) && R["speed"] > 0)
		V.axis.currentspeed = R["speed"]
		var/spd = V.axis.get_speed()
		if (spd > 0)
			V.vehicle_m_delay = spd

// ---------------------------------------------------------------- the gate

/// Holds the ridden vehicle in the gate and returns its payload fields, or null.
/obj/structure/region_gate/land_edge/proc/pack_motorbike()
	if (!motorbike || QDELETED(motorbike) || !isturf(motorbike.loc) || motorbike.driver)
		return null
	var/list/R = region_edge_motorbike_record(motorbike)
	if (!R)
		return null
	motorbike_from = get_turf(motorbike)
	motorbike.forceMove(src)
	motorbike_held = TRUE
	return list("motorbike" = R, "motorbike_id" = motorbike.ensure_region_motorbike_id())

/obj/structure/region_gate/land_edge/proc/release_motorbike()
	if (motorbike_held && motorbike && !QDELETED(motorbike) && motorbike.loc == src)
		motorbike.forceMove(motorbike_from || get_turf(src))
	motorbike_held = FALSE

// ---------------------------------------------------------------- arriving

/// Builds the vehicle a traveller rode over and seats them on it.
/proc/region_edge_motorbike_arrived(mob/living/human/H, list/P)
	set waitfor = FALSE
	if (!istype(H) || !islist(P) || !islist(P["motorbike"]))
		return
	var/list/R = P["motorbike"]
	var/obj/structure/vehicle/V = region_edge_motorbike_build(R, get_turf(H), P["motorbike_id"])
	if (!V || QDELETED(H))
		return
	V.dir = H.dir
	if (region_edge_ridden_mount(V, H))
		to_chat(H, SPAN_NOTICE("You ride \the [V] across."))
		region_edge_motorbike_resume(V, R, H)
	else
		to_chat(H, SPAN_NOTICE("You bring \the [V] across."))

/// A departure replayed after a reload: only the recorded vehicle leaves again.
/proc/region_edge_motorbike_replayed(mob/living/human/H, list/R, id)
	if (!region_edge_motorbike_valid(R) || !region_edge_bike_id_valid(id))
		return
	var/obj/structure/vehicle/match = null
	for (var/obj/structure/vehicle/V in world)
		if (QDELETED(V) || V.region_motorbike_id != id)
			continue
		if (match)
			log_game("Region travel: skipped ridden vehicle departure cleanup for [id]; duplicate ID.")
			return
		match = V
	if (!match || match.type != text2path(R["type"]) || !isturf(match.loc) || (match.driver && match.driver != H) || (!H && match.driver))
		log_game("Region travel: skipped ridden vehicle departure cleanup for [id]; no eligible checkpoint match.")
		return
	if (match.driver)
		region_edge_ridden_dismount(match, match.driver)
	if (length(match.ontop) || length(match.ontop_o))
		return
	log_game("Region travel: replayed the crossing of [match.name] ([id]); it leaves again.")
	qdel(match)

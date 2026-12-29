// ---- taking down walls and supports that hold nothing up ----------------------
//
// A built wall, pillar or buttress comes down with a hammer (not on harm intent,
// which strikes it instead) as long as nothing rests on it. Before the work
// starts and again when it ends, building_load_held() lifts the part out of the
// world for a moment and counts the roofs, beside it and on every storey above,
// that stand now and would not stand without it. A part that holds anything up
// is refused with that count, so load-bearing walls and pillars stay put until
// another support is put up. A wall taken down intact returns its construction
// inputs. Older or mapped walls fall back to the existing capped recipe salvage.

// How long a wall takes to come down, by material, before strength.
#define WALL_DISMANTLE_WOOD 60
#define WALL_DISMANTLE_STONE 120
#define WALL_DISMANTLE_METAL 160

// How many standing roofs would lose their support without S. Roofs within
// radius of center on S's own level are checked, and on each storey above the
// search widens, since an upper slab can rest on a pillar that rests on a slab
// that S holds.
/// Returns the load of roofs standing on structure S within radius of center, counted as support load.
/proc/building_load_held(atom/movable/S, turf/center = null, radius = 3)
	. = 0
	var/turf/T = get_turf(S)
	if (!T)
		return
	if (!center)
		center = T
	var/list/standing = list()
	for (var/obj/roof/R in range(radius, center))
		if (!QDELETED(R) && R.is_supported())
			standing += R
	var/z = building_upper_z(center.z)
	var/levels = 0
	while (z && levels++ < 32)
		var/turf/U = locate(center.x, center.y, z)
		if (!U)
			break
		for (var/obj/roof/R in range(min(radius * (levels + 1), radius * 3), U))
			if (!QDELETED(R) && R.is_supported())
				standing |= R
		z = building_upper_z(z)
	if (!standing.len)
		return
	S.loc = null
	try
		for (var/obj/roof/R in standing)
			if (!R.is_supported())
				.++
	catch (var/exception/E)
		S.loc = T
		throw E
	S.loc = T

/// The refusal shown for a part that holds held roofs up.
/proc/building_load_refusal(atom/A, held, what = "another support or a wall")
	return "\The [A] is holding up the roof: [held == 1 ? "a stretch of roof" : "[held] stretches of roof"] would fall without it. Put up [what] nearby first."

// ---- walls --------------------------------------------------------------------

/// Returns TRUE when tool W used by user can dismantle this wall.
/obj/covers/proc/wall_dismantle_tool(obj/item/W, mob/user)
	if (!wall || incomplete || !user || user.a_intent == I_HARM || !is_tool(W, TOOL_HAMMER))
		return FALSE
	// Map-only hull plating and windscreens cannot be broken at all; hull
	// walls of a commissioned ship and storey slabs come up their own ways.
	if (initial(health) >= 10000 || afloat || building_slab_face())
		return FALSE
	return TRUE

/// Returns the time to take this wall down, by its material and the user's skill.
/obj/covers/proc/wall_dismantle_time(mob/user)
	. = WALL_DISMANTLE_WOOD
	switch (lowertext(material))
		if ("stone", "clay", "concrete")
			. = WALL_DISMANTLE_STONE
		if ("steel", "iron", "metal")
			. = WALL_DISMANTLE_METAL
	if (ishuman(user))
		var/mob/living/human/H = user
		. /= H.getStatCoeff("strength")

/// Returns TRUE when nothing relies on this wall, otherwise tells user what it holds up.
/obj/covers/proc/wall_dismantle_check(mob/user)
	var/held = building_load_held(src)
	if (!held)
		return TRUE
	to_chat(user, SPAN_WARNING(building_load_refusal(src, held, "a pillar or another wall")))
	return FALSE

/obj/covers/proc/wall_record_material(path, units = 1)
	if (!wall_build_materials)
		wall_build_materials = list()
	wall_build_materials["[path]"] += units

/obj/covers/proc/wall_pay_course(obj/item/material, mob/user)
	if (QDELETED(src) || QDELETED(material) || material.loc != user)
		return FALSE
	var/path = material.type
	if (!material.loose_pile_use(1))
		return FALSE
	wall_record_material(path)
	return TRUE

/proc/wall_lay_foundation(obj/item/material, mob/user, wall_type)
	if (QDELETED(material) || material.loc != user)
		return
	var/path = material.type
	if (material.loose_pile_use(1))
		if (storey_wall_target(user, wall_type)) // multiz/storey_walls.dm: a wall on an upper floor
			return storey_wall_raise(wall_type, get_turf(user), user.loft_floor.storey, list("[path]" = 1), user.dir)
		var/obj/covers/foundation = new wall_type(user.loc)
		foundation.wall_record_material(path)
		return foundation

/obj/covers/proc/wall_dismantle_materials()
	if (wall_build_materials)
		return wall_build_materials
	var/units = min(amount, crafted_refund_units(type))
	var/path = crafted_refund_stack(type)
	if (units > 0 && ispath(path, /obj/item/stack))
		return list("[path]" = units)
	return null

/proc/wall_drop_materials(turf/site, list/materials)
	for (var/item_type in materials)
		var/path = text2path(item_type)
		var/units = materials[item_type]
		if (!ispath(path, /obj/item) || units <= 0)
			continue
		if (ispath(path, /obj/item/stack))
			var/obj/item/stack/definition = path
			while (units > 0)
				var/count = min(units, max(1, initial(definition.max_amount)))
				new path(site, count)
				units -= count
			continue
		loose_pile_spawn(path, site, units)

/// Takes this wall down with tool W after a delay by user. Returns TRUE when it was dismantled.
/obj/covers/proc/wall_dismantle(obj/item/W, mob/user)
	var/turf/site = loc
	if (!istype(site) || !wall_dismantle_tool(W, user) || !wall_dismantle_check(user))
		return FALSE
	playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
	user.visible_message(SPAN_NOTICE("[user] starts taking \the [src] down."), SPAN_NOTICE("You start taking \the [src] down. Nothing rests on it."))
	if (!do_after(user, wall_dismantle_time(user), src) || QDELETED(src) || QDELETED(W) || W.loc != user || loc != site || !wall_dismantle_tool(W, user) || !wall_dismantle_check(user))
		return FALSE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		to_chat(user, SPAN_WARNING("Wait for the world to finish saving or loading before taking the wall down."))
		return FALSE
	var/list/materials = wall_dismantle_materials()
	user.visible_message(SPAN_NOTICE("[user] takes \the [src] down."), SPAN_NOTICE("You take \the [src] down."))
	log_game("[user.name] ([user.ckey]) took down [name] at ([x],[y],[z])")
	qdel(src)
	if (!QDELETED(src))
		return FALSE
	wall_drop_materials(site, materials)
	return TRUE

// ---- buttresses and corbels ---------------------------------------------------

/// A brace comes down like any built structure (structures.dm), but not while
/// a roof stands only because it braces its wall.
/obj/structure/building_brace/proc/brace_dismantle_check(mob/user)
	var/atom/W = building_brace_wall()
	if (!W)
		return TRUE
	var/held = building_load_held(src, get_turf(W), 4)
	if (!held)
		return TRUE
	to_chat(user, SPAN_WARNING(building_load_refusal(src, held, "a pillar or another wall")))
	return FALSE

#undef WALL_DISMANTLE_WOOD
#undef WALL_DISMANTLE_STONE
#undef WALL_DISMANTLE_METAL

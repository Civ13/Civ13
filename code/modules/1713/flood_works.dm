// Culverts and flood walls (docs/river-flood.md, "Culverts and flood walls").
//
// - A culvert is a pipe laid under the ground from a hollow out to lower
//   ground. Each river tick it lets the hollow's pooled water run out, down to
//   the culvert's own level, unless the river outside stands higher; then,
//   without a flap gate on its tile, the river runs back in through it. Silt
//   chokes it now and then; a shovel clears it.
// - A flood wall is a built wall that holds a river back higher than any
//   half-wall: brick 2 levels, cast concrete 2.5. A demountable barrier holds
//   2 while its stop-logs are fitted and nothing while they are taken down, so
//   a street or a quay can stay open between floods.
//
// Walls mark the flood window like half-walls (flood_ground.dm); culverts run
// at the end of drain_hollows() (sewers.dm). Nothing else ticks.

#define CULVERT_STONE_RATE 2
#define CULVERT_IRON_RATE 6
#define FLOOD_WALL_STONE_CREST 2
#define FLOOD_WALL_CONCRETE_CREST 2.5
#define FLOOD_BARRIER_CREST 2

var/global/list/flood_culverts = null

// ---- culverts ----------------------------------------------------------------

/obj/structure/culvert
	name = "stone culvert"
	desc = "A stone-lined pipe laid under the ground, with a headwall at its mouth. Laid in a hollow that floods, it carries the pooled water away under the rim to lower ground, down to the level of its own mouth: lay it at the lowest point to empty the hollow."
	icon = 'icons/obj/flood_works.dmi'
	icon_state = "culvert_stone"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.03
	not_movable = TRUE
	not_disassemblable = FALSE
	var/state_prefix = "culvert_stone"
	// Tile-levels of hollow water it carries a minute.
	var/rate = CULVERT_STONE_RATE
	// Percent chance a minute of running chokes it with silt.
	var/clog_chance = 0.5
	var/clogged = FALSE
	var/tmp/hollow_id = null

/obj/structure/culvert/persistence_runtime_var(key)
	return key == "hollow_id" || ..()

/obj/structure/culvert/New()
	..()
	if (!flood_culverts)
		flood_culverts = list()
	flood_culverts |= src
	culvert_update_icon()

/obj/structure/culvert/Destroy()
	if (flood_culverts)
		flood_culverts -= src
	return ..()

/// Updates the culvert icon to match whether it is clogged.
/obj/structure/culvert/proc/culvert_update_icon()
	icon_state = clogged ? "[state_prefix]_clogged" : state_prefix

/// Sets whether the culvert is clogged and updates its icon.
/obj/structure/culvert/proc/set_clogged(state)
	if (clogged == state)
		return
	clogged = state
	culvert_update_icon()

/// Returns the flap gate on the culvert's tile, or null.
/obj/structure/culvert/proc/flap_gate()
	return storey_locate(/obj/structure/sewer_flap_gate, get_turf(src), src)

// The hollow it drains, or 0.
/// Returns the id of the flood hollow the culvert drains, or zero.
/obj/structure/culvert/proc/culvert_hollow(datum/river_flood/F)
	var/turf/T = loc
	if (!isturf(T) || !F || T.z != F.z_level || !F.hollow_count)
		return 0
	if (isnull(hollow_id))
		hollow_id = F.hollow_at(T.x, T.y)
	return hollow_id

// The level its mouth lets water out at: its own ground.
/// Returns the terrain height at the culvert's invert.
/obj/structure/culvert/proc/invert()
	return terrain_height_at(get_turf(src))

// The level the river stands at outside, or null when it is below the mouth.
/// Returns the river level outside the culvert when above its invert, otherwise null.
/obj/structure/culvert/proc/river_outside(datum/river_flood/F)
	var/turf/T = loc
	var/r = F.reach_at(T.x, T.y)
	if (!r)
		return null
	var/s = F.stage[r]
	return s > invert() ? s : null

// One minute: what it carried out (negative when the river ran back in).
/// Runs one minute of culvert flow between the hollow and the river.
/obj/structure/culvert/proc/culvert_minute(datum/river_flood/F)
	. = 0
	var/h = culvert_hollow(F)
	if (!h || clogged)
		return
	var/level = F.hollow_level[h]
	var/river = river_outside(F)
	if (!isnull(river) && river > level)
		// The river backs up the pipe, unless a flap gate shuts it.
		if (flap_gate())
			return
		var/room = F.hollow_volume_for(h, min(river, F.hollow_spill[h])) - F.hollow_volume[h]
		var/gain = min(rate, room)
		if (gain > 0)
			F.hollow_volume[h] += gain
			. = -gain
		return
	var/low = max(invert(), isnull(river) ? -INFINITY : river)
	if (level <= low)
		return
	var/above = F.hollow_volume[h] - F.hollow_volume_for(h, low)
	var/taken = min(rate, above)
	if (taken <= 0)
		return
	F.hollow_volume[h] -= taken
	if (F.hollow_volume[h] < 0.01)
		F.hollow_volume[h] = 0
	if (prob(clog_chance))
		set_clogged(TRUE)
	return taken

/obj/structure/culvert/attackby(obj/item/I, mob/living/user)
	if (!clogged || !is_tool(I, TOOL_SHOVEL))
		return ..()
	user.visible_message(SPAN_NOTICE("[user] starts digging the silt out of \the [src]."), SPAN_NOTICE("You start digging the silt out of \the [src]."))
	playsound(src, 'sound/effects/shovelling.ogg', 100, TRUE)
	if (!do_after(user, 50, src) || !clogged)
		return
	set_clogged(FALSE)
	to_chat(user, SPAN_NOTICE("You clear \the [src]."))

/obj/structure/culvert/examine(mob/user, distance = -1)
	. = ..()
	if (!user || !within_reach(src, user, 2))
		return
	if (clogged)
		to_chat(user, SPAN_WARNING("Silt and brush choke its mouth. Dig it clear with a shovel."))
		return
	var/datum/river_flood/F = map && map.river_flood()
	if (!culvert_hollow(F))
		to_chat(user, SPAN_NOTICE("No water pools here for it to carry away. Lay it in a hollow that floods."))
		return
	var/river = river_outside(F)
	if (!isnull(river) && river > F.hollow_level[hollow_id])
		to_chat(user, flap_gate() ? SPAN_NOTICE("The river stands higher outside; its flap gate holds it shut.") : SPAN_WARNING("The river stands higher outside and runs back in through it. A flap gate would hold it shut."))
	else if (F.hollow_level[hollow_id] > invert())
		to_chat(user, SPAN_NOTICE("Water runs out through it."))
	else
		to_chat(user, SPAN_NOTICE("It is dry: the water here stands no higher than its mouth."))

/obj/structure/culvert/iron
	name = "corrugated iron culvert"
	desc = "A ribbed iron pipe laid under the ground, set in a stone face at its mouth. Laid in a hollow that floods, it carries the pooled water away under the rim three times as fast as a stone culvert, down to the level of its own mouth, and rarely silts up."
	icon_state = "culvert_iron"
	state_prefix = "culvert_iron"
	rate = CULVERT_IRON_RATE
	clog_chance = 0.2

/// Once a minute lets the culverts move water between hollows and applies the changes.
/datum/river_flood/proc/culverts_minute()
	if (!flood_culverts || !hollow_count)
		return
	var/list/changed = list()
	for (var/obj/structure/culvert/C in flood_culverts)
		if (C.z != z_level)
			continue
		if (C.culvert_minute(src))
			changed |= C.hollow_id
	for (var/h in changed)
		hollow_level[h] = hollow_level_for(h, hollow_volume[h])

// The water hollow h holds when it stands at level (the inverse of hollow_level_for).
/// Returns the water volume of hollow h at the given level.
/datum/river_flood/proc/hollow_volume_for(h, level)
	. = 0
	var/list/hist = hollow_hist[h]
	var/at = hollow_bottom[h]
	var/wet = 0
	for (var/k in 1 to hist.len)
		wet += hist[k]
		if (level <= at + 0.5)
			return . + wet * max(0, level - at)
		. += wet * 0.5
		at += 0.5

// ---- flood walls ---------------------------------------------------------------

/obj/structure/flood_wall
	name = "brick flood wall"
	desc = "A thick mortared wall of brick and stone, built along a river to hold its floods back. It stands two levels above the ground it is built on; anything lower behind an unbroken line of it stays dry until the river tops it."
	icon = 'icons/obj/flood_works.dmi'
	icon_state = "flood_wall_stone0"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	climbable = TRUE
	layer = 3.1
	not_movable = TRUE
	not_disassemblable = FALSE
	var/state_prefix = "flood_wall_stone"
	var/flood_crest = FLOOD_WALL_STONE_CREST

/obj/structure/flood_wall/New()
	..()
	flood_wall_changed()

/obj/structure/flood_wall/on_runtime_spawn()
	..()
	flood_wall_changed()

/obj/structure/flood_wall/Destroy()
	var/turf/T = loc
	. = ..()
	if (isturf(T))
		flood_ground_changed(T)
		for (var/d in cardinal)
			for (var/obj/structure/flood_wall/W in storey_contents(get_step(T, d), src))
				W.flood_wall_update_icon()

/// Refreshes flood ground and the icons of this wall and its neighbours after it changed.
/obj/structure/flood_wall/proc/flood_wall_changed()
	if (!isturf(loc))
		return
	flood_ground_changed(loc)
	flood_wall_update_icon()
	for (var/d in cardinal)
		for (var/obj/structure/flood_wall/W in storey_contents(get_step(loc, d), src))
			W.flood_wall_update_icon()

// Joins up with the flood walls and barriers beside it (N=1, S=2, E=4, W=8).
/// Updates the wall icon to join neighbouring flood walls.
/obj/structure/flood_wall/proc/flood_wall_update_icon()
	var/junction = 0
	if (isturf(loc))
		for (var/d in cardinal)
			var/obj/structure/flood_wall/W = storey_locate(/obj/structure/flood_wall, get_step(loc, d), src)
			if (W && !QDELETED(W))
				junction |= d
	icon_state = "[state_prefix][junction]"

// The height it holds water back on its tile.
/// Returns the flood crest height this wall provides.
/obj/structure/flood_wall/proc/crest()
	return flood_crest

/obj/structure/flood_wall/examine(mob/user, distance = -1)
	. = ..()
	if (user && within_reach(src, user, 2))
		var/c = crest()
		to_chat(user, SPAN_NOTICE(c > 0 ? "It holds a flood back until the river rises [c] levels above the ground here." : "Its stop-logs are taken down: water and people pass."))

/obj/structure/flood_wall/concrete
	name = "concrete flood wall"
	desc = "A cast concrete wall on deep footings, built along a river to hold its floods back. It stands two and a half levels above the ground it is built on, higher than any river but the worst floods."
	icon_state = "flood_wall_concrete0"
	state_prefix = "flood_wall_concrete"
	flood_crest = FLOOD_WALL_CONCRETE_CREST

// A demountable barrier: steel posts in sockets with stop-logs slotted between.
/obj/structure/flood_wall/barrier
	name = "demountable flood barrier"
	desc = "Steel posts set in sockets in the ground, with aluminium stop-logs slotted between them. Fitted, it holds a flood back two levels high; taken down, it leaves only the sockets, so a street or a quay stays open between floods."
	icon_state = "flood_barrier0"
	state_prefix = "flood_barrier"
	flood_crest = FLOOD_BARRIER_CREST
	var/fitted = TRUE

/obj/structure/flood_wall/barrier/New()
	..()
	barrier_update()

/// Updates density, climbability and layer of the barrier to match whether it is fitted.
/obj/structure/flood_wall/barrier/proc/barrier_update()
	density = fitted
	climbable = fitted
	layer = fitted ? 3.1 : 2.03

/obj/structure/flood_wall/barrier/crest()
	return fitted ? flood_crest : 0

/obj/structure/flood_wall/barrier/flood_wall_update_icon()
	if (!fitted)
		icon_state = "flood_barrier_stowed"
		return
	..()

/// Fits or removes the barrier according to state. Returns TRUE when it changed.
/obj/structure/flood_wall/barrier/proc/set_fitted(state)
	if (fitted == state)
		return FALSE
	fitted = state
	barrier_update()
	flood_wall_changed()
	return TRUE

/obj/structure/flood_wall/barrier/attack_hand(mob/living/user)
	if (!istype(user))
		return ..()
	var/what = fitted ? "taking down" : "fitting"
	user.visible_message(SPAN_NOTICE("[user] starts [what] the stop-logs of \the [src]."), SPAN_NOTICE("You start [what] the stop-logs of \the [src]."))
	if (!do_after(user, 50, src))
		return
	if (!fitted)
		for (var/atom/movable/A in storey_contents(loc, src))
			if (A != src && A.density)
				to_chat(user, SPAN_WARNING("Something is in the way."))
				return
	set_fitted(!fitted)
	user.visible_message(SPAN_NOTICE("[user] [fitted ? "fits" : "takes down"] \the [src]."), SPAN_NOTICE("You [fitted ? "fit \the [src]. It holds the river back." : "take down \the [src]. The way is open."]"))

#undef CULVERT_STONE_RATE
#undef CULVERT_IRON_RATE
#undef FLOOD_WALL_STONE_CREST
#undef FLOOD_WALL_CONCRETE_CREST
#undef FLOOD_BARRIER_CREST

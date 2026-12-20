// ============================================================
// Large asteroids in orbit (encounter sites, orbit_sites.dm)
// ------------------------------------------------------------
// A large asteroid is a body of bare rock some twenty metres across, a site
// on the orbit chart like a derelict or an asteroid field. Nothing of it
// exists until a spacecraft reaches it: then its rock is laid out in a lot
// of its own, and some minutes after the last ship and the last person have
// left it is taken away again and its lot goes back to vacuum.
//
// - Its ground is a handhold everywhere (it is not vacuum, orbit_eva.dm),
//   so a crew in pressure suits can walk all over it. There is no air and
//   it is as cold as open space.
// - Ore veins show in the rock: iron, copper, water ice and now and then
//   silver or gold. A pickaxe or jackhammer works a vein until it runs out.
//   A regolith drill rig set up on the rock brings up the barren-ground ore
//   table (surface_mining.dm) for as long as it has power.
// - Its shape comes from the site's seed, so it is the same rock on every
//   visit; its veins are fresh each time it is loaded.
//
// The ground and edge art are the old space-station asteroid sprites in
// icons/turf/floors.dmi, and the veins are the old mineral overlays in
// icons/obj/mining.dmi. Nothing here stores world.time.
// ============================================================

#define ORBIT_ROCK_MINE_DELAY 30
// A large asteroid's radius in tiles, before its edge is roughened.
#define ORBIT_ROCK_RADIUS_MIN 6
#define ORBIT_ROCK_RADIUS_MAX 9
// How far the rock's middle lies from the lot's middle, past its radius,
// so a ship reaching it lies close beside it rather than on it.
#define ORBIT_ROCK_STANDOFF 8

// kind = list(vein overlay state, weight)
/// Returns the table of vein kinds a large asteroid can hold, with their overlay states and weights.
/proc/orbit_rock_vein_table()
	return list(
	"iron" = list("rock_iron", 5),
	"ice" = list("rock_diamond", 4),
	"copper" = list("rock_uranium", 3),
	"silver" = list("rock_silver", 1),
	"gold" = list("rock_gold", 1))

/decl/flooring/asteroid
	name = "asteroid rock"
	desc = "Grey grit over the bare rock of an asteroid. Nothing to breathe, but solid to hold on to."
	icon = 'icons/turf/floors.dmi'
	icon_base = "asteroid"
	has_base_range = 0
	damage_temperature = T0C+3000
	// Its rim against open space is drawn by the turf itself.
	flags = 0
	tier = 4

/turf/floor/dirt/dust/regolith/asteroid
	name = /decl/flooring/asteroid::name
	desc = /decl/flooring/asteroid::desc
	icon = 'icons/turf/floors.dmi'
	icon_state = "asteroid"
	color = null
	is_diggable = FALSE
	available_dirt = 0
	initial_flooring = /decl/flooring/asteroid
	map_storage_saved_vars = "icon_state;name;vein;vein_left"
	// The ore vein showing here ("iron", "ice", ...), or null.
	var/vein = null
	// Lumps of ore left in the vein.
	var/vein_left = 0

/turf/floor/dirt/dust/regolith/asteroid/outside_ambient_c()
	return orbit_ambient_c()

/turf/floor/dirt/dust/regolith/asteroid/update_icon(update_neighbors)
	..()
	// A pebble or two on about one tile in three, the same each time.
	var/scatter = (x * 7919 + y * 4253 + x * y * 31) % 97
	if (scatter % 3 == 0)
		overlays += image('icons/turf/floors.dmi', "asteroid[scatter % 10]")
	// A broken rim wherever the rock meets open space.
	for (var/step_dir in cardinal)
		if (istype(get_step(src, step_dir), /turf/floor/space/orbit))
			overlays += image('icons/turf/floors.dmi', "asteroid_edge_[copytext(dir2text(step_dir), 1, 2)]")
	if (vein)
		var/list/info = orbit_rock_vein_table()[vein]
		if (info)
			overlays += image('icons/obj/mining.dmi', info[1])

/turf/floor/dirt/dust/regolith/asteroid/examine(mob/user)
	..()
	if (vein && vein_left > 0)
		to_chat(user, SPAN_NOTICE("A vein of [orbit_rock_vein_name(vein)] shows in the rock. Work it with a pickaxe or jackhammer."))

/// Returns the name of what vein kind holds, for messages.
/proc/orbit_rock_vein_name(kind)
	return kind == "ice" ? "water ice" : "[kind] ore"

/turf/floor/dirt/dust/regolith/asteroid/attackby(obj/item/C, mob/user)
	if (is_tool(C, TOOL_PICKAXE))
		if (!vein || vein_left <= 0)
			to_chat(user, SPAN_WARNING("The rock under the grit is solid. Only the ore veins are worth working."))
			return
		user.visible_message(SPAN_NOTICE("[user] starts chipping at the vein of [orbit_rock_vein_name(vein)]."))
		playsound(src, 'sound/effects/pickaxe.ogg', 100, TRUE)
		var/datum/resource_work_animation/work_animation = user.prepare_resource_work_animation(C, src, ORBIT_ROCK_MINE_DELAY)
		var/done = do_after(user, ORBIT_ROCK_MINE_DELAY, src)
		if (work_animation)
			work_animation.stop()
		if (!done)
			return
		var/got = mine_vein(get_turf(user))
		to_chat(user, got ? SPAN_NOTICE("You break off [got].") : SPAN_WARNING("Nothing comes loose."))
		return
	if (is_tool(C, TOOL_SHOVEL))
		to_chat(user, SPAN_WARNING("There is nothing to dig: the grit is a thin skin over solid rock."))
		return
	return ..()

// Breaks off one swing's worth of the vein at T. Returns what came loose,
// as text, or null. A worked-out vein leaves plain rock.
/// Mines one batch of ore from this tile's vein, dropping it at T. Returns a description of what was mined, or null when there is no vein.
/turf/floor/dirt/dust/regolith/asteroid/proc/mine_vein(turf/T)
	if (!vein || vein_left <= 0)
		return null
	var/list/info = orbit_asteroid_ores[vein]
	if (!info)
		return null
	var/kind = vein
	var/n = min(vein_left, rand(1, 3))
	vein_left -= n
	var/path = info[1]
	new path(T || src, n)
	. = "[n] lump\s of [orbit_rock_vein_name(kind)]"
	if (vein_left <= 0)
		vein = null
		vein_left = 0
		visible_message(SPAN_NOTICE("The vein of [orbit_rock_vein_name(kind)] is worked out."))
	update_icon()

/// Returns the large asteroid ground turfs in lot.
/proc/orbit_rock_turfs(lot)
	. = list()
	var/turf/first = orbit_lot_turf(lot, 1, 1)
	var/turf/last = orbit_lot_turf(lot, orbit_lot_size(), orbit_lot_size())
	if (!first || !last)
		return
	for (var/turf/floor/dirt/dust/regolith/asteroid/T in block(first, last))
		. += T

// ---------------------------------------------------------------- the site

var/global/list/orbit_rock_names = list("Vesper", "Cairn", "Old Flint", "Grey Widow", "Hob", "Lantern", "Mote", "Ironhead", "Tallow", "Whetstone")

/datum/chart_site/orbit/rock

// Lays the rock out in lot: its shape from the seed, its veins fresh.
/datum/chart_site/orbit/rock/build(lot)
	var/turf/middle = orbit_lot_centre(lot)
	if (!middle)
		return
	var/datum/sea_dice/shape = new(seed)
	var/radius = ORBIT_ROCK_RADIUS_MIN + shape.cast(ORBIT_ROCK_RADIUS_MAX - ORBIT_ROCK_RADIUS_MIN + 1) - 1
	// Its middle lies off to one side of the lot's, toward a corner.
	var/away = radius + ORBIT_ROCK_STANDOFF
	var/list/corners = list(list(1, 1), list(1, -1), list(-1, 1), list(-1, -1))
	var/list/corner = corners[shape.cast(corners.len)]
	var/rx = middle.x + corner[1] * round(away * 0.7)
	var/ry = middle.y + corner[2] * round(away * 0.7)
	// A rough edge: each of twelve directions reaches a little more or less,
	// blended smoothly between them.
	var/list/bumps = list()
	for (var/i = 1, i <= 12, i++)
		bumps += (shape.cast(7) - 4) / 2
	var/list/want = list()
	var/reach = radius + 2
	for (var/dx = -reach, dx <= reach, dx++)
		for (var/dy = -reach, dy <= reach, dy++)
			var/edge = radius
			if (dx || dy)
				var/along = ((arctan(dx, dy) + 360) % 360) / 30
				var/i = round(along)
				var/part = along - i
				edge += bumps[(i % 12) + 1] * (1 - part) + bumps[((i + 1) % 12) + 1] * part
			if (dx * dx + dy * dy > edge * edge + 1)
				continue
			var/turf/T = locate(rx + dx, ry + dy, middle.z)
			if (!orbit_lot_inside(T, lot, 2) || !istype(T, /turf/floor/space/orbit) || length(T.contents))
				continue
			want[T] = TRUE
	// No lone spurs: a tile with fewer than two rock neighbours is left out.
	var/list/ground = list()
	for (var/turf/T in want)
		var/sides = 0
		for (var/step_dir in cardinal)
			if (want[get_step(T, step_dir)])
				sides++
		if (sides >= 2)
			ground += T
	for (var/i = 1, i <= ground.len, i++)
		var/turf/T = ground[i]
		ground[i] = T.ChangeTurf(/turf/floor/dirt/dust/regolith/asteroid, FALSE, FALSE)
	// Veins away from the rim.
	var/list/inner = list()
	for (var/turf/floor/dirt/dust/regolith/asteroid/A in ground)
		var/rim = FALSE
		for (var/step_dir in cardinal)
			if (!istype(get_step(A, step_dir), /turf/floor/dirt/dust/regolith/asteroid))
				rim = TRUE
				break
		if (!rim)
			inner += A
	var/list/weights = list()
	var/list/table = orbit_rock_vein_table()
	for (var/kind in table)
		weights[kind] = table[kind][2]
	for (var/n = rand(6, 10), n > 0 && inner.len, n--)
		var/turf/floor/dirt/dust/regolith/asteroid/A = pick_n_take(inner)
		A.vein = pickweight(weights)
		A.vein_left = rand(6, 12)
	for (var/turf/floor/dirt/dust/regolith/asteroid/A in ground)
		A.update_icon()

#undef ORBIT_ROCK_MINE_DELAY
#undef ORBIT_ROCK_RADIUS_MIN
#undef ORBIT_ROCK_RADIUS_MAX
#undef ORBIT_ROCK_STANDOFF

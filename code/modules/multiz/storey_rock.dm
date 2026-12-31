// Rock storeys: the solid rock under a land, dug storey by storey with no
// z-level (docs/rock-storeys.md, phase 1 of the underground storeys plan).
//
// Under the earth of the cellar storeys (-1 and -2, storey_cellars.dm) lies
// rock, from storey -3 down to the deepest storey there is (storey_hide_level).
// Undug rock is not there at all: nothing exists for it, and it costs nothing.
// It shows up only where it is needed:
//
// - a rock face (/obj/structure/rock_face) is made on an undug tile beside a
//   dug one, on that storey, the moment its neighbour is dug out;
// - what the face holds is rolled then from the land's seed for its tile and
//   storey, so the same rock always holds the same thing, and a dug-out tile
//   never fills in again;
// - breaking a face with a pickaxe gives its stone and ore, turns it into the
//   gallery's floor and makes faces on its own undug neighbours.
//
// So a gallery is its floor tiles and the ring of faces around them. A face is
// a fitting of its storey (storey_fittings.dm): drawn and solid only there, and
// never opaque, since an opaque object would blind every storey of its tile.
// A face is rolled from the seed, so a save keeps only the faces that differ
// from what the seed makes (fallen rock, rock_face_kept); after the world
// loads, rock_faces_restore_all makes the rest again round every dug tile.
// Someone down in the rock sees only the gallery and its faces; every tile past
// them is blanked out for them alone (loft_walls_hidden_turfs, loft_storeys.dm).
//
// Unlike a cellar, rock is dug under anything: a road, a house, a field. Only
// water or lava over the tile stops it (the sea and lakes go down storeys of
// their own in a later phase), and a tunnel to the levels below (no gallery
// through a shaft; tunnels start from a tile's lowest storey as before).
//
// How deep a storey lies sets what its rock holds, in four bands that stand in
// for the four underground levels (underground_ores.dm): storeys -3 to -8 are
// depth 1, -9 to -16 depth 2, -17 to -24 depth 3, and -25 and deeper depth 4.
//
// Rock floors never move, so they are filed by map cell (rock_floor_cells)
// instead of on the world's list of loft pieces, which stays short for the
// checks that walk it. While any rock floor exists, one marker stands for them
// all on that list, so every check that asks whether the world has storeys
// (length(loft_pieces)) still says yes.
//
// tests/storey_rock/probe.dm checks the faces, the seeded veins, the mining and
// the steps down.

#define ROCK_FACE_MINE_TIME 240 // a pickaxe on a cave rock tile, before the worker and tool
#define ROCK_STEPS_TIME 400
#define ROCK_FACE_STONE_MIN 8
#define ROCK_FACE_STONE_MAX 12
#define ROCK_BARREN_STONE_MIN 12
#define ROCK_BARREN_STONE_MAX 18
#define ROCK_STEPS_STONE 6
#define ROCK_FLOOR_CELL 16 // tiles on a side of one cell of the rock floor index

/// Returns TRUE when storey lies in the rock, under the earth of the cellars.
/proc/rock_storey(storey)
	return isnum(storey) && storey <= ROCK_STOREY_TOP

/// Returns the underground depth (1 to 4) whose ores the rock of storey holds, or 0 above the rock.
/proc/rock_storey_depth(storey)
	if (!rock_storey(storey))
		return 0
	var/down = -storey
	if (down <= 8)
		return 1
	if (down <= 16)
		return 2
	if (down <= 24)
		return 3
	return 4

//////// The rock floor index ////////

// Map cell key = the rock floors in it. Null until the first one is laid.
var/global/list/rock_floor_cells = null
var/global/rock_floor_count = null
// What stands for every rock floor on the list of loft pieces (not a loft piece itself).
var/global/datum/rock_floor_marker = null

/// Returns the rock floor index key of the cell holding x, y on z.
/proc/rock_floor_cell_key(z, x, y)
	return "[z]:[round((x - 1) / ROCK_FLOOR_CELL)]:[round((y - 1) / ROCK_FLOOR_CELL)]"

/// Files this rock floor in the index of its cell.
/proc/rock_floor_index_add(obj/structure/loft/cellar/rock/R)
	if (!R || !isturf(R.loc) || R.indexed_at)
		return
	if (!rock_floor_cells)
		rock_floor_cells = list()
	var/key = rock_floor_cell_key(R.z, R.x, R.y)
	var/list/cell = rock_floor_cells[key]
	if (!cell)
		cell = list()
		rock_floor_cells[key] = cell
	cell += R
	R.indexed_at = key
	rock_floor_count = (rock_floor_count || 0) + 1
	if (!rock_floor_marker)
		rock_floor_marker = new /datum
	LAZYDISTINCTADD(loft_pieces, rock_floor_marker)

/// Takes this rock floor out of the index.
/proc/rock_floor_index_remove(obj/structure/loft/cellar/rock/R)
	if (!R || !R.indexed_at || !rock_floor_cells)
		return
	var/list/cell = rock_floor_cells[R.indexed_at]
	if (cell)
		cell -= R
		if (!cell.len)
			rock_floor_cells -= R.indexed_at
	R.indexed_at = null
	rock_floor_count = max(0, (rock_floor_count || 0) - 1)
	if (!rock_floor_count && rock_floor_marker)
		LAZYREMOVE(loft_pieces, rock_floor_marker)

/// Returns TRUE when a rock floor lies on z within the box.
/proc/rock_floor_near(z, minx, maxx, miny, maxy)
	if (!rock_floor_count || !rock_floor_cells)
		return FALSE
	for (var/cx in round((minx - 1) / ROCK_FLOOR_CELL) to round((maxx - 1) / ROCK_FLOOR_CELL))
		for (var/cy in round((miny - 1) / ROCK_FLOOR_CELL) to round((maxy - 1) / ROCK_FLOOR_CELL))
			var/list/cell = rock_floor_cells["[z]:[cx]:[cy]"]
			if (!cell)
				continue
			for (var/obj/structure/loft/cellar/rock/R in cell)
				if (R.x >= minx && R.x <= maxx && R.y >= miny && R.y <= maxy)
					return TRUE
	return FALSE

//////// The gallery floor ////////

/obj/structure/loft/cellar/rock
	name = "gallery floor"
	desc = "Bare rock, cut level by the miners who dug this gallery."
	color = "#7d756d"
	step_volume = 25
	label_text = "In the rock - take the steps to climb out"
	climb_text = "You go down the steps into the rock."
	edge_text = "Solid rock. Break the face with a pickaxe."
	reach_out_text = "You can't reach up there from down in the rock."
	reach_in_text = "You can't reach down into the rock."
	var/tmp/indexed_at = null

/obj/structure/loft/cellar/rock/persistence_runtime_var(key)
	return key == "indexed_at" || ..()

/obj/structure/loft/cellar/rock/loft_register()
	rock_floor_index_add(src)
	if (isturf(loc))
		rock_index_dug(loc, storey, TRUE)
	storey_plan_changed()

/obj/structure/loft/cellar/rock/loft_unregister()
	rock_floor_index_remove(src)
	if (isturf(loc))
		rock_index_dug(loc, storey, FALSE)
	storey_plan_changed()

/// Puts this new gallery floor on storey: drawn for that storey only, and marked dug for sight (storey_rock_index.dm).
/obj/structure/loft/cellar/rock/proc/rock_floor_on(new_storey)
	if (isturf(loc) && storey != new_storey)
		rock_index_dug(loc, storey, FALSE)
	storey = new_storey
	hide_level = storey_hide_level(storey)
	invisibility = hide_level
	if (isturf(loc))
		rock_index_dug(loc, storey, TRUE)

/obj/structure/loft/cellar/rock/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("[rock_storey_depth_text(storey)]"))

/// Returns a line saying how deep storey lies.
/proc/rock_storey_depth_text(storey)
	return "This is [-storey] storeys under the ground."

// Steps cut down into the rock.
/obj/structure/loft_stairs/cellar/rock
	name = "rock steps"
	desc = "Steps cut down into the rock. Walk onto them the way they go down."
	no_floor_text = "They lead down into solid rock."

//////// Rock faces ////////

// How many faces rock_face_make has made (rock_faces_restore counts with it).
var/global/rock_faces_made = null
// Faces read back from a save, until rock_faces_restore_all checks whether each still needs saving.
var/global/list/rock_faces_loaded = null

/obj/structure/rock_face
	name = "rock"
	desc = "Solid rock."
	icon = 'icons/turf/walls.dmi'
	icon_state = "rock"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	// A face as the seed makes it is not saved: it is made again after load
	// (rock_faces_restore). rock_face_kept_update turns this on for a face that differs.
	should_save = FALSE
	// The resource its vein holds ("copper", "coal"...), or null for bare stone.
	var/vein = null
	// The map's edge: nothing digs past it.
	var/bedrock = FALSE
	// FALSE for the walls of a buried place (persistence/buried_sites.dm): they show none of the signs of living rock.
	var/natural = TRUE
	var/tmp/mining = FALSE

// Its look (and the ore streak, whose picture would carry the whole icon file
// into the save) is drawn again by rock_face_look on load.
/obj/structure/rock_face/persistence_runtime_var(key)
	return key == "mining" || key == "overlays" || ..()

/obj/structure/rock_face/after_load()
	..()
	if (isturf(loc))
		rock_index_face(loc, storey_fitting, TRUE)
	rock_face_look()
	// Whether it still needs saving is worked out once the land's era is restored (rock_faces_restore_all).
	LAZYADD(rock_faces_loaded, src)

/// TRUE when this face is not what the land's seed makes there now (fallen rock, or a vein the rock no longer rolls), so a save must keep it.
/obj/structure/rock_face/proc/rock_face_kept()
	var/turf/T = get_turf(src)
	if (!T || rubble)
		return TRUE
	var/edge = T.x <= 1 || T.y <= 1 || T.x >= world.maxx || T.y >= world.maxy
	if (bedrock != edge)
		return TRUE
	return !bedrock && vein != rock_face_vein_at(T, storey_fitting)

/// Marks this face for the next world save (should_save) only when it differs from what the seed makes (rock_face_kept); saves nothing itself. Call after changing its vein, bedrock or rubble.
/obj/structure/rock_face/proc/rock_face_kept_update()
	should_save = rock_face_kept()

/obj/structure/rock_face/storey_fitting_put(storey)
	if (isturf(loc) && storey_fitting)
		rock_index_face(loc, storey_fitting, FALSE)
	..()
	if (isturf(loc))
		rock_index_face(loc, storey_fitting, TRUE)

/obj/structure/rock_face/Destroy()
	if (isturf(loc))
		rock_index_face(loc, storey_fitting, FALSE)
	return ..()

/// Draws this face: bare rock, bedrock or a vein showing in it.
/obj/structure/rock_face/proc/rock_face_look()
	overlays.Cut()
	if (bedrock)
		name = "bedrock"
		desc = "Solid bedrock. Nothing can dig through it."
		return
	// Fallen in from an unpropped roof (storey_rock_props.dm).
	if (rubble)
		name = "fallen rock"
		desc = "Rock that fell from the roof. It breaks out quickly."
		color = null
		return
	// The bed it lies in (storey_rock_strata.dm) names and tints it.
	var/list/bed = rock_strata_kind(get_turf(src), storey_fitting)
	var/stone = bed ? bed[1] : "rock"
	color = bed ? bed[2] : null
	var/list/kind = rock_face_vein_kinds()[vein]
	if (!kind)
		name = stone
		desc = "Solid [stone]."
		return
	var/obj/item/ore = kind[1]
	name = "[stone] with [kind[4]]"
	desc = "Solid [stone] with [kind[4]] showing in it."
	var/image/streak = image(initial(ore.icon), initial(ore.icon_state))
	streak.appearance_flags = RESET_COLOR
	overlays += streak

/obj/structure/rock_face/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("[rock_storey_depth_text(storey_fitting)]"))
	if (!natural)
		return
	// Hot ground below (geothermal_ground.dm).
	var/heat_word = bedrock ? null : geothermal_heat_word(geothermal_heat_at(get_turf(src)))
	if (heat_word)
		to_chat(user, SPAN_NOTICE("The rock is [heat_word] to the touch."))
	// The sea or a lake behind it (storey_sea_columns.dm).
	if (!bedrock && sea_face_weeps(get_turf(src), storey_fitting))
		to_chat(user, SPAN_WARNING(sea_column_salt(get_turf(src)) ? "Cold salt water weeps through this rock. The open sea lies behind it." : "Cold water weeps through this rock. A lake or river lies behind it."))
	// The sign of a flooded passage behind it (storey_rock_floods.dm).
	if (!bedrock && rock_flood_seeps(get_turf(src), storey_fitting))
		to_chat(user, SPAN_WARNING("Water weeps from cracks in this rock: there is standing water behind it."))
	// The sign of molten rock behind it (1713/liquids/liquid_feeds.dm).
	if (!bedrock && liquid_lava_behind(get_turf(src), storey_fitting))
		to_chat(user, SPAN_WARNING("This rock is too hot to lean on: there is molten rock behind it."))
	// A soft bed warns of roof falls (storey_rock_props.dm).
	var/roof_warning = bedrock || rubble ? null : rock_roof_warning(get_turf(src), storey_fitting)
	if (roof_warning)
		to_chat(user, SPAN_NOTICE(roof_warning))
	// Gas hisses from a pocket behind it (storey_rock_gas.dm).
	if (!bedrock && rock_gas_cell(get_turf(src), storey_fitting))
		to_chat(user, SPAN_WARNING("A faint hiss of gas leaks from cracks in this rock. Keep open flames away when you break it."))
	// Oil seeps from the rock of a reservoir's depth (land_oil_fields.dm).
	if (!bedrock && land_oil_reservoir_storey(get_turf(src), storey_fitting))
		to_chat(user, SPAN_NOTICE("Dark oil seeps from the rock here. An oil field lies at about this depth under this ground: bore for it from the surface."))

/obj/structure/rock_face/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_PICKAXE) && ishuman(user))
		rock_face_mine(user, W)
		return TRUE
	if (is_tool(W, TOOL_SHOVEL))
		to_chat(user, SPAN_WARNING("This is solid rock: break it with a pickaxe."))
		return TRUE
	return ..()

/obj/structure/rock_face/ex_act(severity)
	return

/// Returns the rock face on storey at T, or null.
/proc/rock_face_at(turf/T, storey)
	if (!T)
		return null
	// No face bit: no face, without walking the tile (storey_rock_index.dm).
	if (!rock_face_here(T, storey))
		return null
	for (var/obj/structure/rock_face/F in T) // any storey: the storey is checked below
		if (!QDELETED(F) && F.storey_fitting == storey)
			return F
	return null

// Resource = ore type, least and most it gives, and what the face shows.
/// Returns the table of veins a rock face may hold.
/proc/rock_face_vein_kinds()
	var/static/list/kinds = rock_face_vein_kinds_table()
	return kinds

/// Builds the table of veins a rock face may hold.
/proc/rock_face_vein_kinds_table()
	return list(
		"copper" = list(/obj/item/stack/ore/copper, 12, 24, "copper ore"),
		"tin" = list(/obj/item/stack/ore/tin, 12, 24, "tin ore"),
		"iron" = list(/obj/item/stack/ore/iron, 12, 24, "iron ore"),
		"zinc" = list(/obj/item/stack/ore/zinc, 12, 24, "calamine"),
		"coal" = list(/obj/item/stack/ore/coal, 24, 32, "a coal seam"),
		"saltpeter" = list(/obj/item/stack/ore/saltpeter, 8, 8, "saltpeter"),
		"sulphur" = list(/obj/item/stack/ore/sulphur, 8, 8, "sulphur"),
		"lead" = list(/obj/item/stack/ore/lead, 8, 8, "lead ore"),
		"uranium" = list(/obj/item/stack/ore/uranium, 1, 2, "pitchblende"),
		"silver" = list(/obj/item/stack/ore/silver, 4, 4, "silver ore"),
		"gold" = list(/obj/item/stack/ore/gold, 4, 4, "gold ore"),
		"diamond" = list(/obj/item/stack/ore/diamond, 4, 4, "raw diamonds"),
		"bauxite" = list(/obj/item/stack/ore/bauxite, 24, 36, "bauxite"),
		"rocksalt" = list(/obj/item/weapon/reagent_containers/food/condiment/saltpile/rock, 2, 4, "lumps of rock salt"),
		"obsidian" = list(/obj/item/stack/ore/obsidian, 4, 8, "obsidian"),
	)

// The chance, in percent, of each vein in the rock of depth under surface.
// These are the rates a pickaxe finds breaking cave rock (mining_proc in
// floor_attackby.dm), with the land's era gates and continent rates and the
// ore factors of the depth: change both together.
/// Returns each vein's weight (out of 100, scaled down when they add to more) in the rock under surface at depth.
/proc/rock_face_vein_chances(turf/surface, depth)
	. = list()
	if (!surface || !map)
		return
	var/area/area_above = get_area(surface)
	var/iron_chance = map.ordinal_age >= 1 ? 32 : 0
	var/zinc_chance = map.ordinal_age >= 1 ? 6 : 0
	var/fuel_chance = map.ordinal_age >= 2 && map.ID != MAP_ANTARCTICA ? 3 : 0
	var/legacy_remaining = 80 - iron_chance
	if (fuel_chance)
		legacy_remaining *= 0.75
	var/uranium_chance = (map.persistence ? (depth >= 2) : (map.ordinal_age >= 6)) ? legacy_remaining * 0.05 : 0
	legacy_remaining -= uranium_chance
	var/silver_chance = legacy_remaining * 0.05
	legacy_remaining -= silver_chance
	var/gold_chance = legacy_remaining * 0.02
	legacy_remaining -= gold_chance
	var/diamond_chance = legacy_remaining * 0.01
	.["copper"] = 12 * continent_ore_factor("copper", surface, depth)
	.["tin"] = 8 * continent_ore_factor("tin", surface, depth)
	.["iron"] = iron_chance * continent_ore_factor("iron", surface, depth)
	.["zinc"] = zinc_chance * continent_ore_factor("zinc", surface, depth)
	.["coal"] = 2 * fuel_chance * continent_ore_factor("coal", surface, depth)
	.["saltpeter"] = fuel_chance * continent_ore_factor("saltpeter", surface, depth)
	.["sulphur"] = fuel_chance * continent_ore_factor("sulphur", surface, depth)
	.["lead"] = fuel_chance * continent_ore_factor("lead", surface, depth)
	.["uranium"] = uranium_chance * continent_ore_factor("uranium", surface, depth)
	.["silver"] = silver_chance * continent_ore_factor("silver", surface, depth)
	.["gold"] = gold_chance * continent_ore_factor("gold", surface, depth)
	.["diamond"] = diamond_chance * continent_ore_factor("diamond", surface, depth)
	.["bauxite"] = mining_bauxite_chance(area_above) * continent_ore_factor("bauxite", surface, depth)
	.["rocksalt"] = salt_rock_chance(surface, depth) // salt_ground.dm

/// Returns a repeatable value from 0 to 1 for the rock of storey at x, y.
/proc/rock_face_roll(x, y, storey)
	var/hash = md5("[dug_underground_seed()]:rock:[storey]:[x]:[y]")
	return text2num(copytext(hash, 1, 7), 16) / 16777216

// One roll per face, against the chances laid end to end: the same rock always
// holds the same vein, and a face holds one vein at most.
/// Returns the vein the rock of storey at T holds, or null for bare stone.
/proc/rock_face_vein_at(turf/T, storey)
	if (!T)
		return null
	var/list/chances = rock_face_vein_chances(T, rock_storey_depth(storey))
	rock_strata_vein_factors(chances, rock_strata_at(T, storey)) // storey_rock_strata.dm
	return rock_face_vein_pick(chances, rock_face_roll(T.x, T.y, storey))

// The chances are weights: under 100 in all, the rest is bare rock; over 100
// (rich ground at depth) they are scaled down so every vein can still come up.
/// Returns the vein that roll (0 to 1) picks from chances (resource = weight), or null for bare rock.
/proc/rock_face_vein_pick(list/chances, roll)
	var/sum = 0
	for (var/resource in chances)
		sum += max(0, chances[resource])
	roll *= max(100, sum)
	var/total = 0
	for (var/resource in chances)
		total += max(0, chances[resource])
		if (roll < total)
			return resource
	return null

/// Makes the rock face of storey on T, if it has none. Returns it.
/proc/rock_face_make(turf/T, storey)
	if (!T || !rock_storey(storey))
		return null
	var/obj/structure/rock_face/F = rock_face_at(T, storey)
	if (F)
		return F
	F = new(T)
	if (T.x <= 1 || T.y <= 1 || T.x >= world.maxx || T.y >= world.maxy)
		F.bedrock = TRUE
	else
		F.vein = rock_face_vein_at(T, storey)
	F.storey_fitting_put(storey)
	F.rock_face_look()
	rock_faces_made = (rock_faces_made || 0) + 1
	return F

/// Makes rock faces on storey round T wherever the rock there is not dug.
/proc/rock_faces_around(turf/T, storey)
	if (!T)
		return
	for (var/turf/N in orange(1, T))
		if (loft_at(N, storey))
			continue
		// A natural cavern opens whole when it is reached (storey_rock_caverns.dm).
		if (!rock_cavern_opening && rock_cavern_open(N, storey))
			continue
		rock_face_make(N, storey)

// Faces the seed makes are not saved, so after the world loads they are made
// again round every dug tile of the rock storeys: gallery and cavern floors,
// and old cellars dug down into the rock. A face the save kept (fallen rock) is
// already there and is left as it is. Caverns stay shut: their faces close them
// in as before, and they open when someone breaks in for real. It runs once the
// land's era is restored (ticker.loadmap), since the era gates the veins.

/// After the world loads: sorts the faces the save held and makes the rest again on every level. Returns the faces made.
/proc/rock_faces_restore_all()
	// A save from before faces were left out holds every face: the ones the seed makes again stop being saved.
	var/list/loaded = rock_faces_loaded
	rock_faces_loaded = null
	for (var/obj/structure/rock_face/F in loaded)
		if (!QDELETED(F))
			F.rock_face_kept_update()
	. = 0
	for (var/z in 1 to world.maxz)
		. += rock_faces_restore(z)

/// Makes again the rock faces round every dug tile of the rock storeys on z. Returns the faces made.
/proc/rock_faces_restore(z)
	. = 0
	var/list/dug = list()
	if (rock_floor_cells)
		var/prefix = "[z]:"
		for (var/key in rock_floor_cells)
			if (copytext(key, 1, length(prefix) + 1) != prefix)
				continue
			for (var/obj/structure/loft/cellar/rock/R in rock_floor_cells[key])
				dug += R
	for (var/obj/structure/loft/L in loft_pieces)
		if (L.earth_bound && L.z == z && rock_storey(L.storey) && !istype(L, /obj/structure/loft/cellar/rock))
			dug += L
	for (var/obj/structure/loft/L in dug)
		if (QDELETED(L) || !isturf(L.loc))
			continue
		var/was_opening = rock_cavern_opening
		var/before = rock_faces_made || 0
		rock_cavern_opening = TRUE
		try
			rock_faces_around(L.loc, L.storey)
		catch (var/exception/e)
			rock_cavern_opening = was_opening
			throw e
		rock_cavern_opening = was_opening
		. += (rock_faces_made || 0) - before
		TICK_CHECK

//////// Digging ////////

/// Returns why the rock of storey on T can't be dug out, or null.
/proc/rock_storey_dig_refusal(turf/T, storey)
	if (!T || !rock_storey(storey))
		return "There is nothing to dig there."
	if (!storey_hide_level(storey))
		return "The rock can't be dug any deeper here."
	if (T.x <= 1 || T.y <= 1 || T.x >= world.maxx || T.y >= world.maxy)
		return "That is bedrock. Nothing digs through it."
	// Sight in the rock can't yet see past a wall standing on the land above.
	if (T.opacity)
		return "Walls stand over that rock. Dig where the land above is open."
	if (istype(T, /turf/floor/lava))
		return "Molten rock wells up there. It can't be dug."
	// Under deep water the rock starts below the bottom (storey_sea_columns.dm).
	if (sea_storey_is_water(T, storey))
		return sea_column_salt(T) ? "That is the open sea beyond the rock. Breaking through would let it in." : "Water stands beyond the rock there. Breaking through would let it in."
	if (istype(T, /turf/floor/beach/water) && !sea_seabed_storey(T))
		return "Water seeps through the rock there. It can't be dug."
	if (below_deck_hull_at(T))
		return "You can't dig into a ship."
	if (storey_tunnel_at(T))
		return "A tunnel shaft goes down there. Fill it in first."
	if (loft_at(T, storey))
		return "That is already dug out."
	// An open buried place holds its own rock (persistence/buried_sites.dm).
	if (buried_site_at(T, storey))
		return "Old masonry lies behind that rock and holds up the roof of something."
	return null

/// Opens the rock of storey on T into gallery: lays its floor, takes its face away and makes faces round it. Returns the floor.
/proc/rock_storey_open(turf/T, storey)
	var/obj/structure/rock_face/F = rock_face_at(T, storey)
	if (F)
		qdel(F)
	var/obj/structure/loft/cellar/rock/R = loft_at(T, storey)
	if (!istype(R))
		R = new(T)
		R.rock_floor_on(storey)
	rock_faces_around(T, storey)
	// New faces round the gallery: sight near it is worked out again.
	rock_sight_bump(T)
	// Cave water and molten rock beside it run in (1713/liquids/liquid_feeds.dm).
	liquid_ground_changed(T, storey)
	return R

/// Puts a new stack of path, amount, on storey at T (never merged into what lies on another storey).
/proc/rock_storey_drop(turf/T, storey, path, amount)
	if (!T || !path || amount <= 0)
		return null
	// Things that are not stacks (lumps of rock salt) come out one by one.
	if (!ispath(path, /obj/item/stack))
		var/obj/item/O = null
		for (var/i = 1 to amount)
			O = new path(T)
			O.loft_item_put_up(storey)
		return O
	var/obj/item/stack/S = new path(T, amount, FALSE)
	if (!QDELETED(S))
		S.amount = amount
		S.update_icon()
		S.loft_item_put_up(storey)
	return S

/// Breaks this face with pickaxe P: user gets its stone and any ore, and the gallery opens onto it. Returns TRUE when broken.
/obj/structure/rock_face/proc/rock_face_mine(mob/living/human/H, obj/item/P)
	var/storey = storey_fitting
	var/turf/T = get_turf(src)
	if (bedrock)
		to_chat(H, SPAN_WARNING("This is bedrock. Nothing digs through it."))
		return FALSE
	var/why = rock_storey_dig_refusal(T, storey)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return FALSE
	if (storey_of(H) != storey)
		to_chat(H, SPAN_WARNING("You can't reach that rock from here."))
		return FALSE
	// No one swings a pick under water (storey_rock_floods.dm).
	if (rock_flood_share(get_turf(H), storey) >= STOREY_WATER_WET)
		to_chat(H, SPAN_WARNING("You can't swing a pick under water. Drain the passage first."))
		return FALSE
	var/coop_key = coop_mining_site_key("rock_face", src)
	if ((mining && !coop_mining_active(coop_key, src)) || !coop_mining_can_join(coop_key, H, src))
		if (coop_mining_has_actor(coop_key, H, src))
			to_chat(H, SPAN_WARNING("You are already breaking this rock."))
		return FALSE
	var/joining = coop_mining_active(coop_key, src)
	mining = TRUE
	if (joining)
		H.visible_message(SPAN_NOTICE("[H] joins in to break the rock with \the [P]."), SPAN_NOTICE("You join in to break the rock faster with \the [P]."))
	else
		H.visible_message(SPAN_NOTICE("[H] starts to break the rock with \the [P]."), SPAN_NOTICE("You start to break the rock with \the [P]."))
	playsound(T, 'sound/effects/pickaxe.ogg', 100, TRUE)
	var/list/bed = rock_strata_kind(T, storey) // storey_rock_strata.dm: soft beds break faster, hard ones slower
	var/delay = resource_power_delay(H, work_delay(H, ROCK_FACE_MINE_TIME * (rubble ? 0.3 : (bed ? bed[4] : 1)), WORK_MINE, P), 6)
	var/datum/pickaxe_mining_action/coop/coop = coop_mining_join(coop_key, H, P, src, delay, FALSE)
	var/done = do_after(H, delay, src, needhand = FALSE, mining_context = coop)
	if (!coop.finish_wait(done) || QDELETED(src))
		coop.release()
		if (!QDELETED(src) && !coop_mining_active(coop_key, src))
			mining = FALSE
		return FALSE
	var/crew_steel_pick = coop.crew_has_steel_pick
	var/crew_uranium_sight = coop.crew_recognizes_uranium
	mining = FALSE
	why = rock_storey_dig_refusal(T, storey)
	if (why || storey_of(H) != storey)
		coop.release()
		if (why)
			to_chat(H, SPAN_WARNING(why))
		return FALSE
	coop.reward_helpers("the [name]")
	coop.release()
	var/held = vein
	var/was_rubble = rubble
	H.adaptStat("strength", 1)
	tool_apply_work_wear(P, 1, H)
	resource_work_finished(H)
	rock_cavern_opened = 0
	rock_storey_open(T, storey)
	rock_gas_release(T, storey, H, held == "coal") // storey_rock_gas.dm
	if (rock_cavern_opened)
		H.visible_message(SPAN_NOTICE("The rock gives way into a natural cavern!"), SPAN_NOTICE("The rock gives way into a natural cavern!"))
	// An unpropped roof in a soft bed may come down (storey_rock_props.dm); what broke out lands at the miner's feet.
	else if (!was_rubble && rock_roof_fall(T, storey, H))
		T = get_turf(H)
	// The roof held: a wide unpropped working close under the land may move the ground over it (storey_rock_subsidence.dm).
	else if (!was_rubble)
		rock_subsidence_roll(T, storey)
	var/list/kind = rock_face_vein_kinds()[held]
	if (held == "uranium" && map && map.persistence)
		if (rock_storey_depth(storey) >= 2 && (crew_steel_pick || is_steel_or_better_pickaxe(P)))
			var/u_amt = rand(1, 2)
			if (crew_uranium_sight || uranium_miner_recognizes(H))
				rock_storey_drop(T, storey, /obj/item/stack/ore/uranium, u_amt)
				rock_storey_drop(T, storey, (bed && bed[3]) || /obj/item/stack/material/stone, rand(ROCK_FACE_STONE_MIN, ROCK_FACE_STONE_MAX))
				note_field_work(H, "mining") // Natural Science field work (natural_science_work.dm).
				to_chat(H, SPAN_GREEN_BOLD("You break out pitchblende with the stone!"))
			else
				rock_storey_drop(T, storey, /obj/item/stack/ore/heavy_black_ore, u_amt)
				rock_storey_drop(T, storey, (bed && bed[3]) || /obj/item/stack/material/stone, rand(ROCK_FACE_STONE_MIN, ROCK_FACE_STONE_MAX))
				note_field_work(H, "mining")
				to_chat(H, SPAN_NOTICE("You break out heavy black ore with the stone."))
		else
			rock_storey_drop(T, storey, (bed && bed[3]) || /obj/item/stack/material/stone, rand(ROCK_BARREN_STONE_MIN, ROCK_BARREN_STONE_MAX))
			to_chat(H, SPAN_NOTICE("The hard dark seam resists \the [P] and breaks into ordinary stone."))
	else if (kind)
		rock_storey_drop(T, storey, kind[1], rand(kind[2], kind[3]))
		rock_storey_drop(T, storey, (bed && bed[3]) || /obj/item/stack/material/stone, rand(ROCK_FACE_STONE_MIN, ROCK_FACE_STONE_MAX))
		note_field_work(H, "mining") // Natural Science field work (natural_science_work.dm).
		to_chat(H, SPAN_GREEN_BOLD("You break out [kind[4]] with the stone!"))
	else
		rock_storey_drop(T, storey, (bed && bed[3]) || /obj/item/stack/material/stone, rand(ROCK_BARREN_STONE_MIN, ROCK_BARREN_STONE_MAX))
		to_chat(H, SPAN_NOTICE("You break the [bed ? bed[1] : "rock"] out into usable [bed && bed[3] ? bed[1] : "stone"]."))
	// Port all 6 surface-mining side-rolls into deep rock faces (depth-scaled)
	// and move any newly spawned items from ground storey 0 to the miner's storey.
	var/list/before_side = T.contents.Copy()
	var/depth_here = rock_storey_depth(storey)
	T.mining_flint_nodules(H, get_area(T))
	if (depth_here >= 1 && (!map || !map.persistence || map.ordinal_age >= 2))
		T.mining_cinnabar(H)
	if (depth_here >= 2)
		T.mining_lode(H)
		if (depth_here >= 3 && prob(50))
			T.mining_gem_pocket(H)
		T.mining_gem_pocket(H)
		T.mining_alloy_ores(H)
		T.mining_feedstock_ores(H)
	for (var/obj/item/side_item in T.contents) // any storey: move newly spawned side-roll items onto miner storey
		if (!(side_item in before_side))
			side_item.loft_item_put_up(storey)
	return TRUE

//////// Steps down into the rock ////////

/// Returns why user cannot cut rock steps down from where they stand, facing the way they face, or null.
/proc/rock_steps_refusal(mob/living/human/user)
	if (!istype(user) || !isturf(user.loc))
		return "You can't dig here."
	var/from = storey_of(user)
	if (!rock_storey(from - 1))
		return "There is no rock under you yet: dig cellar steps down with a shovel first."
	if (!user.loft_floor || !user.loft_floor.earth_bound)
		return "Cut steps down from the floor of a cellar or a gallery."
	var/turf/here = user.loc
	var/turf/ahead = get_step(here, user.dir)
	if (!ahead || !(user.dir in cardinal))
		return "Face the way the steps should go down."
	if (storey_tunnel_at(here))
		return "A tunnel goes down here. Fill it in first."
	if (buried_site_at(here, from) || buried_site_at(ahead, from - 1))
		return "Old masonry is in the way. Cut steps somewhere else."
	for (var/obj/structure/loft_stairs/S in here) // any storey: the storey is checked below
		if (S.from_storey == from || S.storey == from)
			return "There are already steps here."
	if (loft_at(ahead, from - 1))
		return storey_tunnel_at(ahead) ? "A tunnel goes down there. Fill it in first." : null
	return rock_storey_dig_refusal(ahead, from - 1)

/// Cuts steps down into the rock from where user stands, toward the way they face. Returns TRUE when cut.
/proc/rock_steps_cut(mob/living/human/user, obj/item/P)
	var/why = rock_steps_refusal(user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	var/turf/here = user.loc
	var/face = user.dir
	var/from = storey_of(user)
	var/coop_key = coop_mining_site_key("rock_steps", here, "[from]:[face]")
	if (!coop_mining_can_join(coop_key, user, here))
		return FALSE
	if (coop_mining_active(coop_key, here))
		user.visible_message(SPAN_NOTICE("[user] joins in to cut steps down into the rock."), SPAN_NOTICE("You join in to cut steps down into the rock faster."))
	else
		user.visible_message(SPAN_NOTICE("[user] starts cutting steps down into the rock."), SPAN_NOTICE("You start cutting steps down into the rock."))
	playsound(here, 'sound/effects/pickaxe.ogg', 100, TRUE)
	var/delay = resource_power_delay(user, work_delay(user, ROCK_STEPS_TIME, WORK_MINE, P), 6)
	var/datum/pickaxe_mining_action/coop/coop = coop_mining_join(coop_key, user, P, here, delay, FALSE, TRUE)
	var/done = do_after(user, delay, here, needhand = FALSE, mining_context = coop)
	if (!coop.finish_wait(done) || user.loc != here || user.dir != face)
		coop.release()
		return FALSE
	why = rock_steps_refusal(user)
	if (why)
		coop.release()
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	coop.reward_helpers("the rock steps", FALSE)
	coop.release()
	rock_steps_make(here, face, from)
	user.adaptStat("strength", 1)
	resource_work_finished(user)
	rock_storey_drop(here, from, rock_storey_spoil_type(get_step(here, face), from - 1), ROCK_STEPS_STONE)
	to_chat(user, SPAN_NOTICE("You finish the steps down into the rock."))
	return TRUE

/// Cuts rock steps on here from storey from down toward face, opening the rock of the storey under the tile ahead. Returns the steps.
/proc/rock_steps_make(turf/here, face, from)
	var/turf/ahead = get_step(here, face)
	rock_storey_open(ahead, from - 1)
	var/obj/structure/loft_stairs/cellar/rock/S = new(here)
	S.dir = face
	S.from_storey = from
	S.storey = from - 1
	if (from < 0)
		S.storey_fitting_put(from)
	return S

// A pickaxe used in hand down in a cellar or gallery offers to cut steps down;
// in the deepest rock, to sink the head of a deep shaft instead (mine_heads.dm).
/obj/item/weapon/material/pickaxe/attack_self(mob/user)
	if (ishuman(user) && user.loft_floor && user.loft_floor.earth_bound && rock_storey(storey_of(user) - 1))
		if (mine_head_offer_here(user))
			if (!mine_head_dig_offer(user, "Cut steps"))
				rock_steps_cut(user, src)
			return
		if (WWinput(user, "Cut steps down into the rock, toward the way you face?", "Rock steps", "Cut", list("Cut", "Cancel")) == "Cut")
			rock_steps_cut(user, src)
		return
	return ..()

#undef ROCK_FACE_MINE_TIME
#undef ROCK_STEPS_TIME
#undef ROCK_FACE_STONE_MIN
#undef ROCK_FACE_STONE_MAX
#undef ROCK_BARREN_STONE_MIN
#undef ROCK_BARREN_STONE_MAX
#undef ROCK_STEPS_STONE
#undef ROCK_FLOOR_CELL

// ISOLATED TEST PROBE. Underground floors beside building levels: a map with a
// compiled first floor under its ground (as a mine's first floor is compiled,
// persistence/mine_world.dm) that also opts into building levels, so the floors
// added under it and the open-air levels coexist in either order. Built with
// CAVE_PROBE_CAVE_FIRST the second floor is dug before the standing level is
// added; otherwise after it. Lands have no underground levels any more (their
// underground is rock storeys): first a land with a retired compiled cave is
// checked to keep that level out of reach.
/world
	maxx = 10
	maxy = 10
	maxz = 2
	// The production native fill: an added floor, and the compiled one here,
	// is unformed rock.
	turf = /turf/sky/building
	area = /area/caribbean
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

// Gaia, Desert, Jungle and Mars: a compiled cave at z 1 under a z 2 surface,
// retired (multiz/dug_underground.dm).
/obj/map_metadata/retired_cave_tester
	retired_cave_z = 1
	building_levels = 0

/obj/map_metadata/retired_cave_tester/New()
	return

/obj/map_metadata/cave_level_tester
	building_levels = 10
	building_level_standing = TRUE
	underground_compiled_z = 1
	underground_depth = 4

/obj/map_metadata/cave_level_tester/New()
	return

/proc/cave_assert(condition, message)
	if (!condition)
		throw EXCEPTION(message)

/world/New()
	OpenPort("none")
	try
		for (var/turf/T in block(locate(1, 1, 2), locate(world.maxx, world.maxy, 2)))
			new /turf/floor/dirt(T)
		world_z_budget = new /datum/world_z_budget/fixture_admission
		// The production admission rules, asked directly: the fixture budget
		// above admits everything so the allocator paths can run.
		var/datum/world_z_budget/rules = new
		var/compiled = 1
		var/base = world.maxz
		ticker = new /datum/controller/gameticker
		ticker.current_state = GAME_STATE_PLAYING
		// A land with a retired compiled cave: nothing reaches z 1, so the
		// Tunnel and ant digs (multiz_level_below/above) find no level to dig to.
		map = new /obj/map_metadata/retired_cave_tester
		cave_assert(underground_retired_level(compiled) && !underground_retired_level(base), "the land's compiled cave is retired")
		cave_assert(!(compiled in multiz_column()) && multiz_column().len == 1, "the retired cave is out of the column")
		cave_assert(!multiz_level_below(base) && !multiz_level_above(base) && !multiz_level_above(compiled) && !multiz_level_below(compiled), "nothing is dug down into the retired cave")
		cave_assert(!underground_levels().len && !underground_depth_limit() && underground_surface_z() == base && !underground_depth_of(compiled), "a land has no underground level")
		cave_assert(underground_dig_error(1) && !underground_create(1) && world.maxz == base, "digging down makes no level")
		cave_assert(!dug_underground_unformed(locate(5, 5, compiled)) && level_report_name(compiled) == "retired cave (compiled)", "the retired cave is not unformed rock to form")
		// The map with its underground floors.
		map = new /obj/map_metadata/cave_level_tester
		cave_assert(underground_depth_limit() == 4 && underground_levels().len == 1 && underground_z_at(1) == compiled, "the compiled floor is depth one of four")
		cave_assert(building_standing_wanted(), "a map with underground floors still wants its standing level")
		cave_assert(rules.underground_admitted(base + 1) && rules.building_admitted(base + 1), "either level may come first")
		cave_assert(rules.building_admitted(base + 13) && !rules.building_admitted(base + 14), "ten building levels and three added floors are the cap")
		var/deep2
		var/air
		#ifdef CAVE_PROBE_CAVE_FIRST
		cave_assert(underground_create(2), "the second floor is dug before any building level")
		deep2 = underground_z_at(2)
		cave_assert(deep2 == base + 1 && !building_levels_built() && !building_standing_present(), "a floor is not the standing level")
		cave_assert(building_standing_try() && world.maxz == base + 2, "the standing level is added over a dug floor")
		air = base + 2
		#else
		cave_assert(building_standing_try() && world.maxz == base + 1, "the standing level is added first")
		air = base + 1
		cave_assert(rules.underground_admitted(base + 2) && !rules.underground_admitted(base + 1), "the second floor is the next level")
		cave_assert(underground_create(2), "the second floor is dug with the standing level present")
		deep2 = underground_z_at(2)
		cave_assert(deep2 == base + 2, "the second floor is appended above the open air")
		#endif
		cave_assert(istype(locate(1, 1, deep2), /turf/wall/rockwall/bedrock) && istype(locate(1, 1, air), /turf/sky/building), "bedrock rim and open air")
		cave_assert(building_levels_built() == 1 && building_standing_present(), "one building level stands")
		cave_assert(multiz_level_below(compiled) == deep2 && multiz_level_above(deep2) == compiled && !multiz_level_below(deep2), "the second floor lies under the first")
		cave_assert(multiz_level_above(base) == air && multiz_level_below(air) == base && !multiz_level_above(air), "the open air lies over the surface")
		cave_assert(multiz_level_below(base) == compiled && multiz_level_above(compiled) == base, "the first floor lies under the ground")
		cave_assert(multiz_top_z() == base, "the surface stays the top ground level")
		cave_assert(!building_upper_z(deep2) && building_upper_z(base) == air, "roofs never pair with an added floor")
		cave_assert(map_storage.sparse_level_kind(deep2) == "building" && map_storage.sparse_level_kind(air) == "building" && map_storage.sparse_level_kind(compiled) == "ground", "the added floor and the air save sparsely")
		// Unformed rock: the floors are native fill, an added one except its bedrock marker.
		var/turf/inner = locate(5, 5, compiled)
		cave_assert(dug_underground_unformed(inner) && dug_underground_unformed(locate(5, 5, deep2)) && building_cell_asleep(locate(5, 5, deep2)) && !dug_underground_unformed(locate(5, 5, air)), "the floors start unformed, the added one asleep")
		cave_assert(!inner.Enter(new /obj/item(locate(5, 5, base))), "nothing enters unformed rock")
		var/turf/opened = dug_underground_form(inner)
		cave_assert(!dug_underground_unformed(opened) && dug_underground_form(opened) == opened, "a cell forms once")
		opened = opened.ChangeTurf(/turf/floor/dirt)
		for (var/d in alldirs)
			cave_assert(!dug_underground_unformed(get_step(opened, d)), "an opened cell forms its neighbours ([d])")
		cave_assert(dug_underground_unformed(locate(8, 8, compiled)), "cells beyond the opening stay unformed")
		var/turf/blasted = locate(8, 2, compiled)
		blasted.ex_act(3)
		cave_assert(!dug_underground_unformed(locate(8, 2, compiled)), "an explosion forms the rock it reaches")
		cave_assert(dug_underground_cell(5, 5, base) == dug_underground_cell(5, 5, base) && dug_underground_cell(1, 4, base) == /turf/wall/rockwall/bedrock, "the generator is repeatable and rims the level")
		// Water above: the ground over a first-floor cell picks its rock.
		locate(3, 3, base).ChangeTurf(/turf/floor/beach/water/deep)
		locate(3, 4, base).ChangeTurf(/turf/floor/beach/water/deep/saltwater)
		locate(3, 5, base).ChangeTurf(/turf/floor/beach/water)
		locate(3, 6, base).ChangeTurf(/turf/floor/beach/water/swamp)
		cave_assert(dug_underground_cell(3, 3, base) == /turf/floor/dirt/underground/wet, "a lake forms wet rock below")
		cave_assert(dug_underground_cell(3, 4, base) == /turf/wall/rockwall, "the sea forms seabed rock below")
		cave_assert(dug_underground_cell(3, 5, base) == /turf/floor/dirt/underground/mud && dug_underground_cell(3, 6, base) == /turf/floor/dirt/underground/mud, "shallows and swamp form wet earth below")
		var/turf/wet = dug_underground_form(locate(3, 3, compiled))
		cave_assert(istype(wet, /turf/floor/dirt/underground/wet) && !(wet in tunnel_breaches), "wet rock holds until it is broken")
		wet = wet.ChangeTurf(/turf/floor/dirt)
		cave_assert(wet in tunnel_breaches, "breaking wet rock lets the lake in")
		tunnel_breaches.Cut()
		cave_assert(underground_breach_scan(compiled) == 1 && (wet in tunnel_breaches), "a load finds the breach again")
		var/turf/hot = dug_underground_form(locate(7, 3, compiled)).ChangeTurf(/turf/floor/dirt/underground/hot)
		cave_assert(!hot.is_mineable && underground_excavation_problem(hot), "hot rock cannot be dug")
		cave_assert(!building_grows_from(base) && !building_grows_from(compiled) && !building_grows_from(deep2) && building_grows_from(air), "growth starts from the highest building level")
		// Nine more storeys: the added floor does not use up one of the ten.
		for (var/storey = 2 to 10)
			var/target = world.maxz + 1
			cave_assert(!world_z_budget.error(target, "roof"), "storey [storey] is within the roof limit")
			cave_assert(building_allocate_level(target) && world.maxz == target, "storey [storey] is admitted")
			cave_assert(building_levels_built() == storey, "storey [storey] is counted")
		cave_assert(world.maxz == base + 11 && underground_z_at(2) == deep2, "eleven added levels, one of them the second floor")
		var/second = air + 1 == deep2 ? air + 2 : air + 1
		cave_assert(multiz_level_above(air) == second && multiz_level_below(second) == air, "the second storey stands on the first, over the added floor")
		cave_assert(multiz_level_below(world.maxz) == world.maxz - 1 && !multiz_level_above(world.maxz), "upper storeys stack plainly")
		cave_assert(!building_grows_from(world.maxz) && world_z_budget.error(world.maxz + 1, "roof"), "the map's cap stops growth")
		cave_assert(multiz_top_z() == base, "the surface is still the top ground level")
		// Deeper floors: two more under the second, each appended above the
		// open air but lying under the one before.
		cave_assert(underground_depth_of(compiled) == 1 && underground_depth_of(deep2) == 2 && !underground_depth_of(air), "the floors are depths one and two of four")
		cave_assert(!underground_create(4) && underground_dig_error(4), "a floor is dug only under the deepest one")
		var/list/deep = list(compiled, deep2)
		for (var/depth = 3 to 4)
			cave_assert(rules.underground_admitted(world.maxz + 1) && !building_grows_from(world.maxz), "depth [depth] is admitted, no more storeys")
			cave_assert(!world_z_budget.error(world.maxz + 1, "underground"), "depth [depth] fits the level ceiling")
			cave_assert(underground_create(depth) && world.maxz == base + 9 + depth, "depth [depth] is dug")
			var/z = world.maxz
			deep += z
			cave_assert(underground_depth_of(z) == depth && underground_z_at(depth) == z && underground_added(z), "depth [depth] is recognised")
			cave_assert(multiz_level_below(deep[depth - 1]) == z && multiz_level_above(z) == deep[depth - 1] && !multiz_level_below(z), "depth [depth] lies under depth [depth - 1]")
			cave_assert(istype(locate(1, 1, z), /turf/wall/rockwall/bedrock) && dug_underground_unformed(locate(5, 5, z)), "depth [depth] starts unformed")
			cave_assert(map_storage.sparse_level_kind(z) == "building", "depth [depth] saves sparsely")
			cave_assert(!building_upper_z(z) && !building_stack_room(z) && !building_level_lazy(z), "depth [depth] is never a building level")
		cave_assert(building_levels_built() == 10 && underground_added_count() == 3 && underground_levels().len == 4, "ten storeys, four floors")
		cave_assert(!rules.underground_admitted(world.maxz + 1) && underground_dig_error(5) && !rules.building_admitted(world.maxz + 1), "nothing more is admitted")
		cave_assert(multiz_top_z() == base && underground_surface_z() == base && multiz_level_above(air) == second, "the surface and the storeys keep their places")
		// The deep floors form from their own seed and feel only sea and lava.
		var/turf/deep_cell = dug_underground_form(locate(3, 3, deep[2]))
		cave_assert(!istype(deep_cell, /turf/floor/dirt/underground/wet) && !underground_above_cell(deep_cell), "a lake does not wet the second floor")
		cave_assert(dug_underground_cell(3, 4, base, 2) == /turf/wall/rockwall, "the sea floor reaches every depth")
		var/turf/deep_open = dug_underground_form(locate(6, 6, deep[3])).ChangeTurf(/turf/floor/dirt)
		for (var/d in alldirs)
			cave_assert(!dug_underground_unformed(get_step(deep_open, d)), "an opened deep cell forms its neighbours ([d])")
		cave_assert(dug_underground_unformed(locate(6, 6, deep[4])) && dug_underground_unformed(locate(6, 6, deep[2])), "other depths stay unformed")
		cave_assert(underground_breach_scan(deep[2]) == 0, "only the first floor takes water from above")
		cave_assert(level_report_name(deep[2]) == "mine floor 2 (added)", "the level report names the depth")
		// Each depth has its own ore table (underground_ores.dm).
		cave_assert(underground_ore_factor("gold", locate(3, 3, base)) == 1 && underground_ore_factor("gold", locate(3, 3, compiled)) == 1, "the ground and the first floor keep today's ores")
		cave_assert(underground_ore_factor("coal", locate(3, 3, deep[2])) == 2 && underground_ore_factor("gold", locate(3, 3, deep[3])) == 2.5 && underground_ore_factor("diamond", locate(3, 3, deep[4])) == 4, "each depth has its own riches")
		cave_assert(underground_ore_factor("flint", locate(3, 3, deep[3])) == 0 && underground_ore_factor("bauxite", locate(3, 3, deep[4])) == 0.25 && underground_ore_factor("unknown", locate(3, 3, deep[4])) == 1, "shallow ores thin out with depth")
		cave_assert(continent_ore_factor("gold", locate(3, 3, deep[4])) == 3 * continent_ore_factor("gold", locate(3, 3, base)), "the depth multiplies the land's own rate")
		cave_assert(underground_surface_over(locate(3, 3, deep[4])) == locate(3, 3, base) && !underground_surface_over(locate(3, 3, base)), "a deep cell finds the ground above")
		// A restore cannot see its floors yet: it counts every floor the map may add.
		cave_assert(rules.free_planes(world.maxz, "restore") == 3 && rules.free_planes(world.maxz, "roof") == 3 && rules.ground_planes() == rules.base_z + 3, "a restore counts every added floor")
		underground_levels_refresh()
		cave_assert(underground_depth_of(deep[4]) == 4 && multiz_level_below(deep[3]) == deep[4], "the floors are found again from their markers")
		var/list/report = level_report_counts(compiled)
		cave_assert(level_report_name(compiled) == "mine floor 1 (compiled)" && level_report_name(air) == "open air" && level_report_name(base) == "ground" && report[1] > 1 && report[2] >= 1, "the level report counts the dug floor")
		text2file("PASS: cave with building levels", "result.txt")
	catch (var/exception/E)
		world.log << "CAVE exception: [E] at [E.file]:[E.line]"
		text2file("FAIL: [E.name]", "result.txt")
	shutdown()

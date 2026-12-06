// Land oil field fixture; ordinary game startup is disabled by the launcher.
// The whole world is desert sand with no map loaded, so the fields use land
// tier 1 and the desert odds. It checks layout, the shared reserve, spending,
// migration to a new cell, recovery and the spring claim.
/world
	hub = ""
	hub_password = ""
	maxx = 160
	maxy = 160
	maxz = 1
	turf = /turf/floor/beach/sand/desert
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/land_failures = 0
var/land_runtime_error = FALSE
/proc/land_check(condition, label)
	if (!condition)
		land_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	land_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new /decl/observ/moved
		GLOB.dir_set_event = new /decl/observ/dir_set
		GLOB.destroyed_event = new /decl/observ/destroyed
		movementMachine = new
		populate_material_list()
		land_check(!world.port, "fixture has no listening port")
		land_check(!land_oil_enabled(), "without a continent map springs keep the old endless rule")
		land_check(land_oil_cell_ground(0, 0) == 3 && land_oil_land_tier() == 1, "desert ground on a tier one land")

		// Layout: desert cells on a tier one land hold a field about 8% of the time.
		var/fields = 0
		var/fx = -1
		var/fy = -1
		var/empty_x = -1
		var/empty_y = -1
		for (var/cx in 0 to 19)
			for (var/cy in 0 to 19)
				var/r = land_oil_layout_richness(cx, cy, 0)
				if (r)
					fields++
					if (fx < 0 && cx >= 4 && cx <= 15 && cy >= 4 && cy <= 15)
						fx = cx
						fy = cy
				else if (empty_x < 0)
					empty_x = cx
					empty_y = cy
		land_check(fields >= 10 && fields <= 60, "a few desert cells hold fields ([fields] of 400)")
		land_check(fx >= 0 && empty_x >= 0, "the fixture found a field and an empty cell")
		land_check(land_oil_layout_richness(fx, fy, 0) == land_oil_layout_richness(fx, fy, 0), "layout is stable")

		// The shared reserve.
		var/turf/T = locate(1 + fx * 8 + 2, 1 + fy * 8 + 2, 1)
		var/turf/T2 = locate(1 + fx * 8 + 6, 1 + fy * 8 + 5, 1)
		var/richness = land_oil_richness_at(T)
		var/full = richness * 10000
		land_check(richness >= 1 && land_oil_remaining_at(T) == full, "an untouched field reports its whole reserve")
		land_check(land_oil_draw(T, 20) == 20 && land_oil_remaining_at(T2) == full - 20, "two spots in one cell share the reserve")
		var/obj/structure/land_oil_field/F = land_oil_record(fx, fy)
		land_check(F && F.loc == locate(1 + fx * 8, 1 + fy * 8, 1), "the record sits at the cell anchor")

		// Spending and migration.
		var/drawn = land_oil_draw(T2, full)
		land_check(drawn == full - 20, "the last draw takes only what is left ([drawn])")
		land_check(!land_oil_richness_at(T) && F.spent_at && F.generation == 1, "a pumped-out field is spent")
		land_check(!land_oil_draw(T, 10), "a spent field gives nothing")
		var/obj/structure/land_oil_field/moved = null
		for (var/obj/structure/land_oil_field/N in world)
			if (N != F && N.richness == richness && N.petroleum_remaining == full)
				moved = N
		land_check(moved, "a new field of the same richness formed")
		if (moved)
			var/mx = land_oil_cell(moved.x)
			var/my = land_oil_cell(moved.y)
			var/dist = abs(mx - fx) + abs(my - fy)
			land_check(dist >= 4 && dist <= 12, "the new field is 4 to 12 cells away ([dist])")
			land_check(land_oil_cell_richness(mx, my) == richness, "the new field reads live")

		// Recovery after four days lays the cell out again from the next generation.
		F.spent_at = world.realtime - 3456001
		var/expected = land_oil_layout_richness(fx, fy, 1)
		land_check(land_oil_richness_at(T) == expected && !F.spent_at && F.petroleum_remaining == expected * 10000, "spent ground is laid out again after the recovery time ([expected])")

		// A spring over a cell with no field gets a thin one once.
		var/turf/S = locate(1 + empty_x * 8 + 3, 1 + empty_y * 8 + 3, 1)
		land_check(!land_oil_richness_at(S), "the empty cell has no field")
		land_oil_claim_spring(S)
		land_check(land_oil_richness_at(S) == 1 && land_oil_remaining_at(S) == 10000, "a spring claims a thin field")
		land_oil_draw(S, 10000)
		land_oil_claim_spring(S)
		land_check(!land_oil_richness_at(S), "a spent spring field is not claimed again")

		// Prospecting reports the field and points at better oil.
		var/turf/P = locate(1 + empty_x * 8 + 4, 1 + empty_y * 8 + 4, 1)
		var/report = prospect_report(P)
		land_check(findtext(report, "no oil worth drilling"), "the kit reports an empty cell ([report])")
		var/turf/Q = locate(1 + moved.x + 2, moved.y + 2, 1)
		var/report2 = prospect_report(Q)
		land_check(findtext(report2, "oil field, about"), "the kit reports a live field ([report2])")
		land_check(!land_oil_seep_at(Q), "no seeps off the continents")
		var/obj/item/weapon/prospector_kit/K = new(P)
		land_check(K.icon_state == "prospector_kit" && ("prospector_kit" in icon_states(K.icon)), "the kit has its sprite")

		// Only changed fields are saved, so give every field a value first.
		F.spent_at = 1
		F.richness = 2
		F.petroleum_remaining = 5
		var/list/saved = F.get_saved_vars()
		land_check(("petroleum_remaining" in saved) && ("spent_at" in saved) && ("generation" in saved) && ("richness" in saved), "the record saves its state")
	catch (var/exception/e)
		land_failures++
		world.log << "FAIL: exception [e] [e.file]:[e.line]"
	land_check(!land_runtime_error, "no runtime errors")
	world.log << "land oil probe failures: [land_failures]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = land_failures, "runtime_error" = land_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

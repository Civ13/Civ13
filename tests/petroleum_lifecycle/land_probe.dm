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

/obj/map_metadata/land_probe
	ID = MAP_NOMADS_GAIA
/obj/map_metadata/land_probe/New()
	return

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
		var/survey = seismic_survey_report(Q)
		land_check(findtext(survey, "field under you"), "the seismic survey lists the field underfoot ([survey])")
		var/obj/item/weapon/seismic_survey_set/SS = new(P)
		land_check(SS.icon_state == "seismic_survey_set" && ("seismic_survey_set" in icon_states(SS.icon)), "the seismic set has its sprite")

		var/mob/living/human/surveyor = new(P)
		var/turf/near = get_step(P, EAST)
		land_check(land_oil_surface_reachable(P, surveyor, 0) && land_oil_surface_reachable(near, surveyor), "surface ground at and beside the surveyor is reachable")
		land_check(!land_oil_surface_reachable(get_step(near, EAST), surveyor), "kit cannot sample beyond its reach")
		var/obj/structure/loft/boards = new(P)
		surveyor.loft_floor = boards
		land_check(!land_oil_surface_reachable(P, surveyor, 0) && !land_oil_surface_reachable(near, surveyor), "loft cannot sample the surface below it")
		surveyor.loft_floor = null
		land_check(land_oil_surface_reachable(P, surveyor, 0), "returning to ground restores access to the same tile")
		qdel(boards)
		qdel(surveyor)

		// Only changed fields are saved, so give every field a value first.
		F.spent_at = 1
		F.richness = 2
		F.petroleum_remaining = 5
		var/list/saved = F.get_saved_vars()
		land_check(("petroleum_remaining" in saved) && ("spent_at" in saved) && ("generation" in saved) && ("richness" in saved), "the record saves its state")

		// Drilling on a continent (Gaia, tier two).
		map = new /obj/map_metadata/land_probe
		land_check(land_oil_enabled() && land_oil_land_tier() == 2, "Gaia uses land fields")
		var/list/live = list()
		var/list/rich_cells = list()
		var/list/dry_cells = list()
		for (var/cx in 0 to 19)
			for (var/cy in 0 to 19)
				if (land_oil_record(cx, cy))
					continue
				var/r = land_oil_cell_richness(cx, cy)
				if (r == 3)
					rich_cells += list(list(cx, cy))
				else if (r)
					live += list(list(cx, cy))
				else
					dry_cells += list(list(cx, cy))
		land_check(live.len && rich_cells.len && dry_cells.len, "found live, rich and dry cells ([live.len], [rich_cells.len], [dry_cells.len])")
		var/list/c = dry_cells[1]
		var/turf/DT = locate(1 + c[1] * 8 + 4, 1 + c[2] * 8 + 4, 1)
		var/obj/structure/oil_derrick/D = new(DT)
		land_check(!D.bore_refusal(), "a derrick can bore open desert")
		D.finish_bore()
		land_check(!(locate(/obj/structure/oil_spring) in DT) && D.bore_refusal(), "a dry hole leaves no wellhead and the bore is done")
		c = live[1]
		var/turf/LT = locate(1 + c[1] * 8 + 4, 1 + c[2] * 8 + 4, 1)
		var/obj/structure/oil_derrick/D2 = new(LT)
		D2.finish_bore()
		var/obj/structure/oil_spring/wellhead/W = locate() in LT
		land_check(W && W.flows() && !W.gushing, "striking a field leaves a flowing wellhead")
		qdel(D2)
		var/obj/structure/oilwell/well = new(LT)
		land_check(well.base == W && well.has_source(), "a wooden well builds on the wellhead")
		var/before = land_oil_remaining_at(LT)
		well.base.counter = 1
		var/obj/item/weapon/reagent_containers/glass/barrel/WB = new(well)
		well.work_barrel = WB
		well.pump_batch()
		land_check(WB.reagents.get_reagent_amount("petroleum") == 20 && land_oil_remaining_at(LT) == before - 20, "the well pumps from the wellhead's field")
		c = rich_cells[1]
		var/turf/RT = locate(1 + c[1] * 8 + 4, 1 + c[2] * 8 + 4, 1)
		var/obj/structure/oil_derrick/D3 = new(RT)
		D3.finish_bore()
		var/obj/structure/oil_spring/wellhead/G = locate() in RT
		land_check(G && G.gushing && G.icon_state == "wellhead_gusher" && land_oil_remaining_at(RT) == 29000, "a rich strike gushes and loses oil")
		land_check(("cable_derrick_working" in icon_states(D3.icon)) && ("wellhead" in icon_states(G.icon)), "derrick and wellhead sprites exist")
		// Rotary rig: faster, and a cased bore does not gush.
		var/obj/structure/oil_derrick/rotary/RR = new(locate(1 + c[1] * 8 + 1, 1 + c[2] * 8 + 1, 1))
		land_check(RR.stroke_gain == 3 * D.stroke_gain && RR.gusher_risk(), "the rotary rig bores three times as fast and an uncased bore can gush")
		RR.cased = TRUE
		land_check(!RR.gusher_risk(), "a cased bore does not gush")
		// Reservoirs at depth: richer fields lie deeper; a derrick reaches 12 storeys, a rotary rig 33.
		var/depths_ok = TRUE
		for (var/list/L in live + rich_cells)
			var/r = land_oil_cell_richness(L[1], L[2])
			var/d = land_oil_cell_depth(L[1], L[2])
			if ((r == 1 && (d < 4 || d > 12)) || (r == 2 && (d < 8 || d > 20)) || (r == 3 && (d < 14 || d > 30)))
				depths_ok = FALSE
		var/list/dc = dry_cells[1]
		land_check(depths_ok && !land_oil_cell_depth(dc[1], dc[2]), "fields lie at seeded depths by richness, none under dry ground")
		var/turf/deep = locate(1 + c[1] * 8 + 6, 1 + c[2] * 8 + 6, 1)
		var/deep_depth = land_oil_depth_at(deep)
		var/obj/structure/oil_derrick/D4 = new(deep)
		D4.bore_aim()
		land_check(D4.bore_depth == 12 && D4.bore_needed == 1800, "a derrick over a deep field bores as far as it reaches")
		D4.finish_bore()
		land_check(!(locate(/obj/structure/oil_spring) in deep), "a derrick that can't reach the reservoir strikes nothing")
		qdel(D4)
		var/obj/structure/oil_derrick/rotary/RR2 = new(deep)
		RR2.bore_aim()
		land_check(RR2.bore_depth == deep_depth && RR2.bore_needed == deep_depth * 150, "a rotary rig bores down to the reservoir ([deep_depth])")
		RR2.cased = TRUE
		RR2.finish_bore()
		land_check(locate(/obj/structure/oil_spring/wellhead) in deep, "the rotary rig strikes the deep reservoir")
		qdel(RR2)
		land_check(land_oil_reservoir_storey(deep, -deep_depth) && !land_oil_reservoir_storey(deep, -(deep_depth + 3)) && !land_oil_reservoir_storey(deep, 0), "oil seeps from the rock at the reservoir's depth only")
		land_check(findtext(seismic_survey_report(deep), "storeys down"), "the seismic survey reads the depth")
		var/obj/structure/oilwell/pump_jack/PJ = new(locate(1 + c[1] * 8 + 1, 1 + c[2] * 8 + 1, 1))
		var/obj/item/weapon/reagent_containers/glass/barrel/PB = new(PJ)
		PJ.work_barrel = PB
		PJ.pump_batch()
		land_check(!PB.reagents.total_volume && findtext(PJ.field_examine_text(), "no cable power"), "a pump jack without power pumps nothing and says why")
		land_check(PJ.batch_amount == 30 && ("pump_jack_working" in icon_states(PJ.icon)) && ("rotary_rig" in icon_states(RR.icon)), "pump jack rate and sprites")
	catch (var/exception/e)
		land_failures++
		world.log << "FAIL: exception [e] [e.file]:[e.line]"
	land_check(!land_runtime_error, "the fixture ran without engine faults")
	world.log << "land oil probe failures: [land_failures]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = land_failures, "runtime_error" = land_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

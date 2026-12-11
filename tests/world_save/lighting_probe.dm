// Actual production lighting constructors, saver and loader. No scheduler/client.
/obj/map_metadata/persistence_lighting_probe/New()
	map = src
/obj/map_metadata/persistence_lighting_probe
	ID = "LIGHTING_FIXTURE"
/area/persistence_stained_glass_room
	location = AREA_INSIDE
/obj/item/persistence_light_container
	var/list/legacy_runtime_refs
	var/datum/light_source/indirect_source
	var/datum/lighting_corner/indirect_corner
	var/atom/movable/lighting_overlay/indirect_overlay
/obj/item/persistence_custom_light
/obj/item/persistence_clear_fixture
/obj/item/persistence_opaque_fixture
	opacity = TRUE
/mob/living/human/persistence_fire_drill_operator/New()
	return
/obj/item/persistence_default_light
	light_range = 2
	light_power = 1
	light_color = "#112233"

// Exercise the actual propagation procedures on the unused second level.
// No replacement for recalc_corner, native view(), or corner luminosity updates.
/proc/lighting_corner_snapshot(list/corners)
	var/list/result = list()
	for(var/datum/lighting_corner/C in corners)
		result += C.lum_r
		result += C.lum_g
		result += C.lum_b
	return result

/proc/lighting_corner_parity(list/before, list/after)
	durable_world_check(before.len == after.len, "corner snapshot dimensions differ")
	for(var/i = 1, i <= before.len, i++)
		durable_world_check(abs(before[i] - after[i]) < 0.000001, "corner propagation RGB differs")

/proc/lighting_probe_drain()
	var/process/lighting_sources/P = new
	P.run_time_tick_usage_allowance = 10
	for(var/attempt = 1, attempt <= 20 && lighting_update_lights.len, attempt++)
		P.run_time_tick_usage = world.tick_usage
		P.fire()
		sleep(1)
	durable_world_check(!lighting_update_lights.len, "lighting queue failed to drain")

/proc/lighting_graph_snapshot(datum/light_source/custom, datum/light_source/default_source)
	var/list/result = list()
	for(var/turf/T in block(locate(1,1,1), locate(8,8,1)))
		for(var/datum/lighting_corner/C in T.corner_list())
			if(!C) continue
			var/key = "[C.x],[C.y],1"
			// Owners are the custom and default fixture lights, independent of refs.
			result[key] = list(C.lum_r, C.lum_g, C.lum_b, C.affecting ? C.affecting.len : 0, (custom in C.affecting), (default_source in C.affecting), isnull(custom.effect_str[C]) ? 0 : custom.effect_str[C], isnull(default_source.effect_str[C]) ? 0 : default_source.effect_str[C])
	return result

/proc/lighting_graph_parity(list/before, list/after)
	durable_world_check(before.len > 2 && before.len == after.len, "reconstructed corner graph dimensions differ")
	for(var/key in before)
		durable_world_check(islist(after[key]), "reconstructed corner coordinates differ")
		lighting_corner_parity(before[key], after[key])

/proc/lighting_corner_allocation_probe()
	var/list/corners = list()
	for(var/turf/T in block(locate(1,1,2), locate(8,8,2)))
		for(var/i = 1, i <= 4, i++)
			if(!T.get_corner(i))
				T.set_corner(i, new /datum/lighting_corner(T, LIGHTING_CORNER_DIAGONAL[i], TRUE))
			var/datum/lighting_corner/C = T.get_corner(i)
			C.active = FALSE
			corners |= C
	var/initial_lists = 0
	for(var/datum/lighting_corner/C in corners)
		if(islist(C.affecting)) initial_lists++
	text2file(json_encode(list("corners" = corners.len, "initial_lists" = initial_lists)), "lighting-allocation-initial.json")
	durable_world_check(corners.len > 2 && initial_lists == 0, "untouched corners allocated affecting lists")
	var/obj/item/persistence_custom_light/first = new(locate(2,2,2))
	var/obj/item/persistence_custom_light/second = new(locate(8,8,2))
	first.set_light(2, 1, "#ff0000")
	second.set_light(2, 1, "#0000ff")
	var/datum/light_source/A = first.light
	var/datum/light_source/B = second.light
	A.check()
	B.check()
	// Start B normally while corners are inactive, then let visibility activate it.
	B.apply_lum()
	for(var/datum/lighting_corner/C in corners)
		C.active = TRUE
	A.apply_lum()
	B.smart_vis_update()
	durable_world_check(A.effect_str.len && B.effect_str.len, "both corner insertion paths were not exercised")
	var/datum/lighting_corner/one = A.effect_str[1]
	var/datum/lighting_corner/two = B.effect_str[1]
	durable_world_check(one != two && islist(one.affecting) && islist(two.affecting) && one.affecting != two.affecting, "corners share mutable affecting list")
	for(var/datum/lighting_corner/C in A.effect_str)
		durable_world_check((A in C.affecting) && !(B in C.affecting), "apply registration leaked across corners")
	for(var/datum/lighting_corner/C in B.effect_str)
		durable_world_check((B in C.affecting) && !(A in C.affecting), "smart registration leaked across corners")
	var/list/retained = one.affecting
	var/list/before = lighting_corner_snapshot(corners)
	var/list/original_position = before.Copy()
	A.remove_lum()
	durable_world_check(one.affecting == retained && !retained.len, "remove discarded affecting list identity")
	A.smart_vis_update()
	durable_world_check(one.affecting == retained && (A in retained), "re-add replaced affecting list identity")
	lighting_corner_parity(before, lighting_corner_snapshot(corners))
	// Visibility removal through native range, then actual movement and reapplication.
	A.source_turf = locate(8,8,1)
	A.smart_vis_update()
	durable_world_check(!A.effect_str.len && one.affecting == retained && !retained.len, "smart removal retained source or replaced list")
	durable_world_check(first.forceMove(locate(4,2,2)), "allocation light movement refused")
	first.light_range = 3
	A.check()
	durable_world_check(A.source_turf == locate(4,2,2), "moved source turf did not follow owner")
	A.apply_lum()
	before = lighting_corner_snapshot(corners)
	durable_world_check(json_encode(before) != json_encode(original_position), "movement did not change corner illumination")
	A.remove_lum()
	A.smart_vis_update()
	lighting_corner_parity(before, lighting_corner_snapshot(corners))
	// Compare smart occlusion updates with complete remove/apply on the same scene.
	// One blocked tile can leave all four corners visible through its neighbors.
	// A complete column supplies a real occlusion boundary for shared corners.
	var/list/blockers = list()
	for(var/y = 1, y <= 8, y++)
		var/turf/T = locate(5,y,2)
		var/obj/item/persistence_clear_fixture/blocker = new(T)
		blockers += blocker
		blocker.set_opacity(TRUE)
		// set_opacity queues reconsideration; this production helper rebuilds cache.
		T.recalc_atom_opacity()
		durable_world_check(blocker.opacity && T.has_opaque_atom && !T.get_corners(0), "blocker column failed to become opaque")
	A.smart_vis_update()
	durable_world_check(json_encode(before) != json_encode(lighting_corner_snapshot(corners)), "opaque blocker did not change corner illumination")
	before = lighting_corner_snapshot(corners)
	A.remove_lum()
	A.apply_lum()
	lighting_corner_parity(before, lighting_corner_snapshot(corners))
	for(var/obj/item/persistence_clear_fixture/blocker in blockers)
		var/turf/T = get_turf(blocker)
		blocker.set_opacity(FALSE)
		T.recalc_atom_opacity()
		durable_world_check(!blocker.opacity && !T.has_opaque_atom && T.get_corners(0), "blocker column failed to reopen")
	A.smart_vis_update()
	durable_world_check(json_encode(before) != json_encode(lighting_corner_snapshot(corners)), "cleared blocker did not change corner illumination")
	before = lighting_corner_snapshot(corners)
	A.remove_lum()
	A.apply_lum()
	lighting_corner_parity(before, lighting_corner_snapshot(corners))
	A.remove_lum()
	B.remove_lum()
	first.set_light(0)
	second.set_light(0)
	qdel(first)
	qdel(second)
	for(var/obj/item/persistence_clear_fixture/blocker in blockers)
		qdel(blocker)
	var/list/identities = list()
	var/allocated = 0
	for(var/datum/lighting_corner/C in corners)
		if(islist(C.affecting))
			allocated++
			identities["\ref[C.affecting]"] = TRUE
			durable_world_check(!C.affecting.len, "removed light retained corner membership")
	durable_world_check(allocated > 1 && identities.len == allocated, "allocated corners do not own independent lists")
	text2file(json_encode(list("corners" = corners.len, "initial_lists" = initial_lists, "allocated_lists" = allocated, "distinct_lists" = identities.len)), "lighting-allocation.json")

/proc/lighting_probe_strike_fire_drill(obj/item/weapon/flame/fire_drill/drill, turf/T)
	var/mob/living/human/persistence_fire_drill_operator/operator = new
	operator.loc = T
	operator.may_do_after = TRUE
	drill.loc = operator
	operator.r_hand = drill
	operator.hand = FALSE
	drill.attack_self(operator)
	operator.r_hand = null
	drill.forceMove(T)
	operator.loc = null
	durable_world_check(drill.lit && isflamesource(drill) && drill.light && length(drill.active_timers), "striking a held fire drill did not start its timed ember")

/proc/lighting_probe_strike_fire_striker(obj/item/weapon/flame/lighter/striker/striker, turf/T)
	var/mob/living/human/persistence_fire_drill_operator/operator = new
	operator.loc = T
	operator.r_hand = striker
	operator.l_hand = new /obj/item/weapon/flint(operator)
	operator.hand = FALSE
	striker.loc = operator
	striker.spark_chance = 100
	striker.attack_self(operator)
	operator.r_hand = null
	striker.forceMove(T)
	operator.loc = null
	durable_world_check(striker.lit && isflamesource(striker) && striker.light && length(striker.active_timers), "striking a held fire striker against flint did not start timed sparks")

/proc/lighting_saved_ref(savefile/F, wanted_type)
	F.cd = "/entries"
	var/list/shards = F.dir.Copy()
	for(var/shard in shards)
		F.cd = "/entries/[shard]"
		var/list/entries = F.dir.Copy()
		for(var/ref in entries)
			if(F["[map_storage.entry_path(F, ref)]/type"] == wanted_type)
				return ref
	return null

/world/OpenPort(port)
	if(port != "none") return FALSE
	return ..()
/world/IsBanned(key, address, computer_id, type)
	return list("reason" = "Offline lighting fixture")
/world/New()
	text2file("lighting world-New entered", "probe-progress.log")
	world.OpenPort("none")
	try
		durable_world_check(!world.port && !world.OpenPort(0) && !world.OpenPort(18465) && !world.port, "lighting fixture opened a listener")
		text2file(json_encode(list("port" = world.port)), "lighting-port-ready.json")
		sleep(20)
		config = new
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
		ticker = new
		ticker.current_state = GAME_STATE_PREGAME
		game_id = "lighting-disk-round"
		// Startup is isolated; initialize the real observation hooks used by forceMove.
		if(!GLOB) GLOB = new /datum/controller/global_vars
		GLOB.gvars_datum_init_order = list()
		GLOB.InitGlobalall_observable_events()
		GLOB.InitGlobalmoved_event()
		GLOB.InitGlobaldir_set_event()
		text2file("lighting fixture globals ready", "probe-progress.log")
		map = new /obj/map_metadata/persistence_lighting_probe(locate(1,1,1))
		lighting_corner_allocation_probe()
		for(var/turf/T in block(locate(1,1,1), locate(8,8,1)))
			for(var/i = 1, i <= 4, i++)
				if(!T.get_corner(i))
					T.set_corner(i, new /datum/lighting_corner(T, LIGHTING_CORNER_DIAGONAL[i], TRUE))
			if(!T.lighting_overlay) new /atom/movable/lighting_overlay(T, TRUE)
			for(var/datum/lighting_corner/C in T.corner_list())
				C.active = TRUE
		var/obj/structure/metal_detector/original_off_detector = new(locate(1,5,1))
		var/obj/structure/metal_detector/original_ready_detector = new(locate(2,5,1))
		var/mob/living/human/persistence_fire_drill_operator/detector_operator = new(locate(1,4,1))
		detector_operator.may_do_after = TRUE
		durable_world_check(original_off_detector.on && original_off_detector.light?.source_atom == original_off_detector && original_off_detector.icon_state == "metal_detector1", "metal detector did not start ready")
		original_off_detector.attack_hand(detector_operator)
		detector_operator.loc = null
		durable_world_check(!original_off_detector.on && !original_off_detector.light && !original_off_detector.light_range && original_off_detector.icon_state == "metal_detector", "ordinary hand interaction did not switch the metal detector off")
		var/obj/item/persistence_light_container/carrier = new(locate(3,3,1))
		var/obj/item/persistence_custom_light/lamp = new(carrier)
		lamp.set_light(5, 2, "#224466")
		var/obj/item/persistence_default_light/default_lamp = new(locate(4,3,1))
		var/obj/item/persistence_clear_fixture/opaque_item = new(locate(3,4,1))
		opaque_item.set_opacity(TRUE)
		var/obj/item/persistence_opaque_fixture/clear_item = new(locate(4,4,1))
		clear_item.set_opacity(FALSE)
		// Establish the same obstruction caches that disk recovery reconstructs.
		var/turf/initial_opaque_turf = get_turf(opaque_item)
		var/turf/initial_clear_turf = get_turf(clear_item)
		initial_opaque_turf.recalc_atom_opacity()
		initial_clear_turf.recalc_atom_opacity()
		durable_world_check(initial_opaque_turf.has_opaque_atom && !initial_clear_turf.has_opaque_atom, "initial obstruction caches stale")
		var/datum/light_source/original_source = lamp.light
		durable_world_check(original_source && original_source.source_atom == lamp && original_source.top_atom == carrier, "real custom light constructor binding failed")
		durable_world_check(default_lamp.light && default_lamp.light.source_atom == default_lamp, "real default light constructor failed")
		durable_world_check(carrier.light_sources.len == 1 && lamp.light_sources.len == 1, "initial source registered more than once")
		var/turf/rag_turf = locate(7,7,1)
		var/obj/item/weapon/reagent_containers/glass/rag/rag = new(rag_turf)
		rag.reagents.add_reagent("ethanol", 10)
		rag.ignite()
		durable_world_check(rag.on_fire && rag.light && (rag in processing_objects), "ignited rag did not start burning")
		rag.burn_time = 1
		new /obj/item/weapon/reagent_containers/glass/rag(locate(8,7,1))
		var/turf/cigarette_turf = locate(7,8,1)
		var/obj/item/clothing/mask/smokable/cigarette/cigarette = new(cigarette_turf)
		cigarette.light("The cigarette is lit.")
		cigarette.smoketime = 2
		durable_world_check(cigarette.lit && cigarette.light && (cigarette in processing_objects), "cigarette did not start burning")
		new /obj/item/clothing/mask/smokable/cigarette(locate(8,8,1))
		var/obj/item/device/uv_light/original_uv = new(locate(1,7,1))
		original_uv.attack_self(null)
		durable_world_check(original_uv.on && original_uv.light && (original_uv in processing_objects), "UV light did not start scanning")
		new /obj/item/device/uv_light(locate(1,8,1))
		var/obj/structure/oven/fireplace/original_fire = new(locate(3,6,1))
		var/starting_fuel = original_fire.fuel
		original_fire.on = TRUE
		original_fire.keep_fire_on(++original_fire.fire_epoch)
		var/saved_fire_fuel = original_fire.fuel
		durable_world_check(original_fire.light && saved_fire_fuel == starting_fuel - original_fire.fuel_per_cycle, "campfire ignition did not spend one fuel interval")
		new /obj/structure/oven/fireplace(locate(4,6,1))
		var/obj/structure/oven/fireplace/pit/original_pit = new(locate(5,6,1))
		original_pit.on = TRUE
		original_pit.keep_fire_on(++original_pit.fire_epoch)
		var/saved_pit_fuel = original_pit.fuel
		var/saved_pit_range = original_pit.light_range
		durable_world_check(original_pit.light && saved_pit_range < original_fire.light_range, "fire pit fixture did not start with its own light range")
		var/area/persistence_stained_glass_room/stained_room = new
		stained_room.contents += locate(7,1,1)
		time_of_day = "Night"
		var/saved_phase = time_of_day
		var/obj/structure/window/classic/stained/original_window = new(locate(7,2,1))
		var/obj/item/canvas/stained_glass/design = new(original_window)
		design.small = ""
		for (var/i = 1, i <= 25, i++)
			design.small += "f00"
		design.finished = TRUE
		original_window.daylight_glow()
		durable_world_check(!original_window.light, "stained glass glowed before saving at night")
		var/turf/graph_turf = locate(3,3,1)
		var/datum/lighting_corner/corner = graph_turf.corner_ne
		var/atom/movable/lighting_overlay/overlay = graph_turf.lighting_overlay
		carrier.indirect_source = original_source
		carrier.indirect_corner = corner
		carrier.indirect_overlay = overlay
		durable_world_check(!original_source.should_save && !corner.should_save, "derived lighting datums are exportable")
		durable_world_check(!overlay.should_save, "derived overlay is exportable")
		var/obj/structure/floodlight/on/original_floodlight = new(locate(2,1,1))
		var/obj/structure/floodlight/on/lit_floodlight = new(locate(3,1,1))
		var/mob/living/human/persistence_fire_drill_operator/floodlight_operator = new(locate(2,2,1))
		durable_world_check(original_floodlight.floodlighton && original_floodlight.light && original_floodlight.light_range == 8 && original_floodlight.icon_state == "floodlight_on", "map-start floodlight did not start lit")
		original_floodlight.attack_hand(floodlight_operator)
		floodlight_operator.loc = null
		durable_world_check(!original_floodlight.floodlighton && !original_floodlight.light && !original_floodlight.light_range && original_floodlight.icon_state == "floodlight", "map-start floodlight did not switch off by hand")
		lighting_probe_drain()
		var/list/saved_graph = lighting_graph_snapshot(lamp.light, default_lamp.light)
		text2file(json_encode(saved_graph), "lighting-graph-before.json")
		var/turf/drill_turf = locate(6,7,1)
		var/obj/item/weapon/flame/fire_drill/original_drill = new(drill_turf)
		new /obj/item/weapon/flame/fire_drill(locate(6,8,1))
		lighting_probe_strike_fire_drill(original_drill, drill_turf)
		var/turf/striker_turf = locate(5,7,1)
		var/obj/item/weapon/flame/lighter/striker/original_striker = new(striker_turf)
		new /obj/item/weapon/flame/lighter/striker(locate(5,8,1))
		lighting_probe_strike_fire_striker(original_striker, striker_turf)
		var/turf/brazier_turf = locate(2,7,1)
		var/obj/structure/brazier/loaded/original_brazier = new(brazier_turf)
		var/mob/brazier_user = new(locate(2,8,1))
		durable_world_check(original_brazier.on && original_brazier.light && original_brazier.fuel > 0, "map-loaded brazier did not start lit and fueled")
		original_brazier.attack_hand(brazier_user)
		var/brazier_fuel = original_brazier.fuel
		durable_world_check(!original_brazier.on && !original_brazier.light && original_brazier.icon_state == "brazier0", "ordinary brazier click did not extinguish the map light")
		brazier_user.loc = null
		durable_world_check(map_storage.Save_World(), "lighting world save failed")
		var/savefile/F = new("map_saves/1.sav")
		var/lamp_ref = lighting_saved_ref(F, /obj/item/persistence_custom_light)
		var/carrier_ref = lighting_saved_ref(F, /obj/item/persistence_light_container)
		var/opaque_ref = lighting_saved_ref(F, /obj/item/persistence_clear_fixture)
		var/clear_ref = lighting_saved_ref(F, /obj/item/persistence_opaque_fixture)
		var/opaque_saved = persistence_saved_scalar(F["[map_storage.entry_path(F, opaque_ref)]/opacity"])
		var/clear_saved = persistence_saved_scalar(F["[map_storage.entry_path(F, clear_ref)]/opacity"])
		durable_world_check(isnum(opaque_saved) && isnum(clear_saved) && opaque_saved && !clear_saved, "obstruction fixture values not exported")
		durable_world_check(lamp_ref && carrier_ref, "saved light or container missing")
		F.cd = map_storage.entry_path(F, lamp_ref)
		durable_world_check(!("light" in F.dir) && !("light_sources" in F.dir), "runtime atom lighting fields exported")
		F.cd = map_storage.entry_path(F, carrier_ref)
		durable_world_check(!("light_sources" in F.dir), "container source registry exported")
		durable_world_check(!lighting_saved_ref(F, /datum/light_source) && !lighting_saved_ref(F, /datum/lighting_corner) && !lighting_saved_ref(F, /atom/movable/lighting_overlay), "indirect lighting graph exported")
		// Preserve the shape of historical runtime graphs, including indirect refs.
		var/list/runtime_types = list(/datum/light_source, /datum/lighting_corner, /atom/movable/lighting_overlay)
		for(var/i = 1, i <= runtime_types.len, i++)
			var/ref = "[900 + i]"
			F["[map_storage.entry_path(F, ref)]/type"] << runtime_types[i]
			F["/lists/900/[i]/key"] << list("kind" = "entry", "ref" = ref)
			F["/lists/900/[i]/value"] << list("kind" = "value", "value" = null)
		F["/lists/900/length"] << 3
		F["[map_storage.entry_path(F, carrier_ref)]/legacy_runtime_refs"] << list("kind" = "list", "ref" = "900")
		F["[map_storage.entry_path(F, lamp_ref)]/light"] << list("kind" = "entry", "ref" = "901")
		F["[map_storage.entry_path(F, lamp_ref)]/light_sources"] << list("kind" = "list", "ref" = "900")
		durable_world_check(map_storage.validate_world_save(), "legacy lighting save preflight rejected")
		var/mob/dview/runtime_view = dview_mob
		var/mob/ordinary_mob = new(locate(6,6,1))
		map_storage.ClearMap()
		durable_world_check(dview_mob == runtime_view && dview_mob && !dview_mob.gcDestroyed && !dview_mob.gc_destroyed, "map clearing retired runtime view helper")
		durable_world_check(!ordinary_mob || ordinary_mob.gcDestroyed || ordinary_mob.gc_destroyed, "map clearing retained ordinary mob")
		// Objects recover with startup daylight, before the round restores its saved phase.
		time_of_day = "Morning"
		durable_world_check(map_storage.Load_World(), "legacy lighting graph prevented import")
		var/obj/structure/metal_detector/restored_off_detector = locate(/obj/structure/metal_detector) in locate(1,5,1)
		var/obj/structure/metal_detector/restored_ready_detector = locate(/obj/structure/metal_detector) in locate(2,5,1)
		durable_world_check(restored_off_detector && restored_off_detector != original_off_detector && !restored_off_detector.on, "switched-off metal detector did not restore its saved power state")
		durable_world_check(!restored_off_detector.light && !restored_off_detector.light_range && restored_off_detector.icon_state == "metal_detector", "switched-off metal detector looked active after reload (on=[restored_off_detector.on], light range=[restored_off_detector.light_range], sprite=[restored_off_detector.icon_state])")
		durable_world_check(restored_ready_detector && restored_ready_detector != original_ready_detector && restored_ready_detector.on && restored_ready_detector.light?.source_atom == restored_ready_detector && restored_ready_detector.light_range == 2 && restored_ready_detector.light_color == "#62cc53" && restored_ready_detector.icon_state == "metal_detector1", "powered metal detector did not restore its ready light")
		var/obj/structure/floodlight/on/restored_floodlight = locate(/obj/structure/floodlight/on) in locate(2,1,1)
		durable_world_check(restored_floodlight && restored_floodlight != original_floodlight, "switched-off map floodlight did not round trip")
		durable_world_check(!restored_floodlight.floodlighton && !restored_floodlight.light && !restored_floodlight.light_range && restored_floodlight.icon_state == "floodlight", "switched-off map floodlight relit after reload (on=[restored_floodlight.floodlighton], light range=[restored_floodlight.light_range], sprite=[restored_floodlight.icon_state])")
		var/obj/structure/floodlight/on/restored_lit_floodlight = locate(/obj/structure/floodlight/on) in locate(3,1,1)
		durable_world_check(restored_lit_floodlight && restored_lit_floodlight != lit_floodlight && restored_lit_floodlight.floodlighton && restored_lit_floodlight.light?.source_atom == restored_lit_floodlight && restored_lit_floodlight.light_range == 8 && restored_lit_floodlight.icon_state == "floodlight_on", "lit map floodlight lost its light after reload")
		var/obj/structure/brazier/loaded/restored_brazier = locate(/obj/structure/brazier/loaded) in locate(2,7,1)
		durable_world_check(restored_brazier && restored_brazier != original_brazier, "extinguished map brazier did not round trip")
		durable_world_check(!restored_brazier.on && !restored_brazier.light && !restored_brazier.light_range && restored_brazier.icon_state == "brazier0", "extinguished map brazier reignited after reload (on=[restored_brazier.on], light range=[restored_brazier.light_range], sprite=[restored_brazier.icon_state])")
		durable_world_check(restored_brazier.fuel == brazier_fuel, "extinguished map brazier changed saved fuel from [brazier_fuel] to [restored_brazier.fuel]")
		var/obj/item/weapon/flame/fire_drill/restored_drill = locate(/obj/item/weapon/flame/fire_drill) in locate(6,7,1)
		var/obj/item/weapon/flame/fire_drill/unlit_drill = locate(/obj/item/weapon/flame/fire_drill) in locate(6,8,1)
		durable_world_check(restored_drill && restored_drill != original_drill, "lit fire drill did not round trip")
		durable_world_check(!restored_drill.lit && !isflamesource(restored_drill) && !restored_drill.light && !restored_drill.light_range, "saved fire drill retained its short-lived ember after loading")
		durable_world_check(unlit_drill && !unlit_drill.lit && !unlit_drill.light, "unlit fire drill ignited on load")
		var/obj/item/weapon/flame/lighter/striker/restored_striker = locate(/obj/item/weapon/flame/lighter/striker) in locate(5,7,1)
		var/obj/item/weapon/flame/lighter/striker/off_striker = locate(/obj/item/weapon/flame/lighter/striker) in locate(5,8,1)
		durable_world_check(restored_striker && restored_striker != original_striker, "lit fire striker did not round trip")
		var/striker_glows = restored_striker.lit || isflamesource(restored_striker) || restored_striker.light || restored_striker.light_range
		var/striker_queued = (restored_striker in processing_objects)
		if(striker_queued)
			// This fixture has no scheduler. Run the inherited fuel tick if restore queued it.
			restored_striker.process_interval(2)
		durable_world_check(!striker_glows && !striker_queued && restored_striker.icon_state == restored_striker.base_state && restored_striker.item_state == initial(restored_striker.item_state), "fire striker resumed sparks after load or lost its held sprite (glow=[striker_glows], fuel queue=[striker_queued], held sprite=[restored_striker.item_state])")
		durable_world_check(off_striker && !off_striker.lit && !off_striker.light, "unlit fire striker ignited on load")
		var/obj/structure/window/classic/stained/restored_window = locate(/obj/structure/window/classic/stained) in locate(7,2,1)
		durable_world_check(restored_window && restored_window != original_window && restored_window.light && restored_window.light_color == rgb(255, 0, 0), "imported stained glass did not pick up startup daylight")
		var/process/time_of_day_change/daylight = new
		processes.time_of_day_change = daylight
		created_lighting_corners_and_overlays = TRUE
		time_of_day = saved_phase
		durable_world_check(apply_restored_lighting(), "could not apply restored daylight phase")
		durable_world_check(!restored_window.light && !restored_window.light_range, "imported stained glass retained daylight glow in the restored night")
		var/fire_fuel_deadline = world.time + 650
		var/obj/structure/oven/fireplace/restored_fire = locate(/obj/structure/oven/fireplace) in locate(3,6,1)
		var/obj/structure/oven/fireplace/off_fire = locate(/obj/structure/oven/fireplace) in locate(4,6,1)
		durable_world_check(restored_fire && restored_fire != original_fire && restored_fire.on && restored_fire.light, "campfire did not keep its saved flame")
		durable_world_check(restored_fire.fuel == saved_fire_fuel, "campfire paid twice for the saved fuel interval")
		durable_world_check(off_fire && !off_fire.on && !off_fire.light, "unlit campfire ignited on load")
		var/obj/structure/oven/fireplace/pit/restored_pit = locate(/obj/structure/oven/fireplace/pit) in locate(5,6,1)
		durable_world_check(restored_pit && restored_pit.on && restored_pit.light && restored_pit.light_range == saved_pit_range && restored_pit.fuel == saved_pit_fuel, "fire pit changed light range or spent fuel on load")
		// Locate spatially: ClearMap queues old objects for deferred disposal.
		carrier = locate(/obj/item/persistence_light_container) in locate(3,3,1)
		lamp = locate(/obj/item/persistence_custom_light) in carrier
		default_lamp = locate(/obj/item/persistence_default_light) in locate(4,3,1)
		opaque_item = locate(/obj/item/persistence_clear_fixture) in locate(3,4,1)
		clear_item = locate(/obj/item/persistence_opaque_fixture) in locate(4,4,1)
		var/turf/opaque_turf = locate(3,4,1)
		var/turf/clear_turf = locate(4,4,1)
		text2file(json_encode(list("opaque_ref" = "\ref[opaque_item]", "clear_ref" = "\ref[clear_item]", "opaque_value" = opaque_item.opacity, "clear_value" = clear_item.opacity, "opaque_cache" = opaque_turf.has_opaque_atom, "clear_cache" = clear_turf.has_opaque_atom)), "lighting-restored.json")
		durable_world_check(opaque_item.opacity && !clear_item.opacity, "saved obstruction properties changed")
		durable_world_check(opaque_turf.has_opaque_atom && !clear_turf.has_opaque_atom, "restored obstruction caches stale")
		durable_world_check(carrier && lamp && lamp.loc == carrier, "nested light placement lost")
		durable_world_check(lamp.light, "restored custom light not rebuilt")
		durable_world_check(lamp.light != original_source && lamp.light.source_atom == lamp && lamp.light.top_atom == carrier, "restored source owner/top binding differs")
		durable_world_check(lamp.light_power == 2 && lamp.light_range == 5 && lamp.light_color == "#224466", "durable light properties changed")
		durable_world_check(default_lamp.light && default_lamp.light.source_atom == default_lamp, "default source lost during import")
		durable_world_check(lamp.light_sources.len == 1 && carrier.light_sources.len == 1 && default_lamp.light_sources.len == 1, "restored source registration duplicated")
		durable_world_check(islist(carrier.legacy_runtime_refs) && carrier.legacy_runtime_refs.len == 3, "legacy reference list shape changed")
		for(var/i = 1, i <= carrier.legacy_runtime_refs.len, i++)
			durable_world_check(isnull(carrier.legacy_runtime_refs[i]), "legacy runtime reference constructed")
		durable_world_check(!carrier.indirect_source && !carrier.indirect_corner && !carrier.indirect_overlay, "indirect source graph restored")
		// Run the production light queue through native view(), not only bindings.
		lighting_probe_drain()
		durable_world_check(lamp.light.applied && default_lamp.light.applied && !lamp.light.needs_update && !default_lamp.light.needs_update, "restored lights failed native application")
		durable_world_check(dview_mob == runtime_view && !dview_mob.loc && !dview_mob.gcDestroyed && !dview_mob.gc_destroyed, "native light application retired runtime view helper")
		var/list/restored_graph = lighting_graph_snapshot(lamp.light, default_lamp.light)
		text2file(json_encode(restored_graph), "lighting-graph-after.json")
		lighting_graph_parity(saved_graph, restored_graph)
		var/mob/living/human/persistence_fire_drill_operator/restored_detector_operator = new(locate(1,4,1))
		restored_off_detector.attack_hand(restored_detector_operator)
		restored_detector_operator.loc = null
		durable_world_check(restored_off_detector.on && restored_off_detector.light?.source_atom == restored_off_detector && restored_off_detector.light_range == 2 && restored_off_detector.light_color == "#62cc53" && restored_off_detector.icon_state == "metal_detector1", "restored metal detector did not switch back on by hand")
		var/mob/living/human/persistence_fire_drill_operator/restored_floodlight_operator = new(locate(2,2,1))
		restored_floodlight.attack_hand(restored_floodlight_operator)
		restored_floodlight_operator.loc = null
		durable_world_check(restored_floodlight.floodlighton && restored_floodlight.light?.source_atom == restored_floodlight && restored_floodlight.light_range == 8 && restored_floodlight.icon_state == "floodlight_on", "restored map floodlight could not be relit by hand")
		var/obj/item/persistence_light_container/new_carrier = new(locate(5,3,1))
		// Use the production movement API, which dispatches Entered/Exited hooks.
		durable_world_check(lamp.forceMove(new_carrier), "restored light movement refused")
		durable_world_check(lamp.light.top_atom == new_carrier && !carrier.light_sources.len && new_carrier.light_sources.len == 1, "restored light movement left stale top registration")
		lamp.set_light(0)
		durable_world_check(!lamp.light && !new_carrier.light_sources.len && !lamp.light_sources.len, "restored light switch-off retained registrations")
		rag_turf = locate(7,7,1)
		rag = locate(/obj/item/weapon/reagent_containers/glass/rag) in rag_turf
		var/obj/item/weapon/reagent_containers/glass/rag/dry_rag = locate(/obj/item/weapon/reagent_containers/glass/rag) in locate(8,7,1)
		durable_world_check(rag && rag.on_fire && rag.light && rag.burn_time == 1, "burning rag did not keep its saved light and burn time")
		durable_world_check((rag in processing_objects), "restored burning rag is missing from object processing")
		durable_world_check(dry_rag && !dry_rag.on_fire && !dry_rag.light && !(dry_rag in processing_objects), "restored dry rag entered object processing")
		rag.process_interval(2)
		durable_world_check(rag.burn_time == 0, "restored burning rag did not spend its remaining burn time")
		rag.process_interval(2)
		durable_world_check(!(rag in processing_objects) && QDELETED(rag) && (locate(/obj/effect/decal/cleanable/ash) in rag_turf), "restored rag did not burn out and turn to ash")
		cigarette_turf = locate(7,8,1)
		cigarette = locate(/obj/item/clothing/mask/smokable/cigarette) in cigarette_turf
		var/obj/item/clothing/mask/smokable/cigarette/unlit_cigarette = locate(/obj/item/clothing/mask/smokable/cigarette) in locate(8,8,1)
		durable_world_check(cigarette && cigarette.lit && cigarette.light && cigarette.smoketime == 2, "lit cigarette did not keep its saved light and burn time")
		durable_world_check((cigarette in processing_objects), "restored cigarette is missing from object processing")
		durable_world_check(unlit_cigarette && !unlit_cigarette.lit && !unlit_cigarette.light && !(unlit_cigarette in processing_objects), "restored unlit cigarette entered object processing")
		cigarette.process()
		durable_world_check(cigarette.smoketime == 1 && cigarette.light, "restored cigarette did not spend its remaining burn time")
		cigarette.process()
		durable_world_check(!(cigarette in processing_objects) && QDELETED(cigarette) && (locate(/obj/item/weapon/cigbutt) in cigarette_turf), "restored cigarette did not burn out and leave a butt")
		var/obj/item/device/uv_light/restored_uv = locate(/obj/item/device/uv_light) in locate(1,7,1)
		var/obj/item/device/uv_light/off_uv = locate(/obj/item/device/uv_light) in locate(1,8,1)
		durable_world_check(restored_uv && restored_uv != original_uv && restored_uv.on && restored_uv.light, "UV light did not keep its saved active light")
		durable_world_check(restored_uv in processing_objects, "restored UV light is missing from object processing")
		durable_world_check(off_uv && !off_uv.on && !off_uv.light && !(off_uv in processing_objects), "restored switched-off UV light entered object processing")
		var/obj/effect/decal/cleanable/blood/trace = new(locate(2,7,1))
		trace.clean_blood()
		trace.reveal_blood()
		var/hidden_alpha = trace.alpha
		durable_world_check(trace.invisibility == 100 && trace.fluorescent == 1, "cleaned fluorescent blood fixture was not hidden")
		restored_uv.process()
		durable_world_check(!trace.invisibility && trace.fluorescent == 2, "restored UV light did not reveal nearby blood")
		restored_uv.attack_self(null)
		durable_world_check(!restored_uv.on && !restored_uv.light && !(restored_uv in processing_objects), "restored UV light did not stop scanning")
		durable_world_check(trace.invisibility == 100 && trace.fluorescent == 1 && trace.alpha == hidden_alpha, "switching off restored UV light left the blood visible")
		var/expected_fire_fuel = saved_fire_fuel - restored_fire.fuel_per_cycle
		var/expected_pit_fuel = saved_pit_fuel - restored_pit.fuel_per_cycle
		// Wait for the real one-minute fuel tick with a short allowance for scheduling.
		while (world.time < fire_fuel_deadline && (restored_fire.fuel != expected_fire_fuel || restored_pit.fuel != expected_pit_fuel))
			sleep(5)
		durable_world_check(restored_fire.fuel == expected_fire_fuel && restored_pit.fuel == expected_pit_fuel, "fuel after one restored interval: campfire [restored_fire.fuel] (expected [expected_fire_fuel]), fire pit [restored_pit.fuel] (expected [expected_pit_fuel])")
		durable_world_check(restored_fire.on && restored_fire.light, "restored campfire went out after one fuel interval")
		durable_world_check(!off_fire.on && !off_fire.light && off_fire.fuel == starting_fuel, "unlit campfire spent fuel after loading")
		durable_world_check(restored_pit.on && restored_pit.light_range == saved_pit_range, "restored fire pit changed its light after one fuel interval")
		lighting_probe_strike_fire_drill(restored_drill, locate(6,7,1))
		durable_world_check(restored_brazier.fuel == brazier_fuel, "extinguished map brazier spent fuel after loading")
		var/mob/relighting_user = new(locate(2,8,1))
		restored_brazier.attack_hand(relighting_user)
		durable_world_check(restored_brazier.on && restored_brazier.light && restored_brazier.light_range == 5 && restored_brazier.icon_state == "brazier1", "restored map brazier could not be relit by hand")
		var/brazier_deadline = world.time + 30
		while (world.time < brazier_deadline && restored_brazier.fuel == brazier_fuel)
			sleep(1)
		durable_world_check(restored_brazier.on && restored_brazier.light && restored_brazier.fuel < brazier_fuel, "relit map brazier did not resume burning fuel after reload")
		lighting_probe_strike_fire_striker(restored_striker, locate(5,7,1))
		if(durable_probe_failed) throw EXCEPTION("native runtime error occurred")
		text2file(json_encode(list("done" = TRUE, "checks" = durable_probe_checks)), "metadata-result.json")
	catch(var/exception/E)
		world.log << "FAIL: [E] at [E.file]:[E.line]"
		text2file(json_encode(list("done" = FALSE, "checks" = durable_probe_checks, "error" = "[E]", "import_error" = map_storage.last_error)), "metadata-result.json")
	del(world)

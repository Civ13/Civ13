// Native dugout canoe probe, included by tests/ecology_spawning/run_linux.py, never by
// the game DME. It drives code/modules/1713/dugout_canoe.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/canoe_probe/New()
	map = src
/mob/living/human/canoe_probe/New()
	icon_update = FALSE
	return
var/canoe_failures = 0
var/canoe_runtime_error = FALSE
/proc/canoe_check(condition, label)
	if (!condition)
		canoe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	canoe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"


/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		// The probe skips global init; the tile path registers glide-lease events.
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		movementMachine = new
		new /obj/map_metadata/canoe_probe
		canoe_check(!world.port, "fixture has no listening port")
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		for (var/turf/T in block(locate(10, 1, 1), locate(12, 30, 1)))
			T.ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
		// Gaia's actual ocean uses both this turf type and this area.
		var/area/caribbean/sea/sea/ocean = new
		for (var/x in 13 to 14)
			var/turf/T = locate(x, 5, 1)
			T = T.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
			ocean.contents += T
		locate(13, 8, 1):ChangeTurf(/turf/floor/beach/water/shallowsaltwater, FALSE, FALSE)
		canoe_log_checks()
		canoe_water_checks()
		canoe_ocean_checks()
		canoe_outrigger_checks()
		canoe_salvage_pile_checks()
		canoe_hauling_checks()
		canoe_cargo_load_overlap(/obj/structure/vehicle/raft/dugout, /obj/structure/vehicle/boat)
		canoe_cargo_load_overlap(/obj/structure/vehicle/boat, /obj/structure/vehicle/raft/dugout)
		canoe_upkeep_checks()
		canoe_last_seat_checks()
	catch(var/exception/e)
		canoe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = canoe_failures, "runtime_error" = canoe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/canoe_log_checks()
	var/obj/structure/dugout_log/L = new(locate(3, 3, 1))
	canoe_check(L.icon_state == "dugout_log0", "a fresh log")
	L.stage = 3
	L.update_icon()
	canoe_check(L.icon_state == "dugout_log1_charred", "stage three shows the charred second hollow")
	canoe_check(dugout_hollowing_tool(new /obj/item/weapon/material/hatchet/tribal/adze) == DUGOUT_HOLLOW_TIME, "an adze hollows at full speed")
	canoe_check(!dugout_hollowing_tool(new /obj/item/weapon/paddle), "a paddle does not hollow")
	var/mob/living/human/canoe_probe/H = new(locate(3, 4, 1))
	L.finish(H)
	var/obj/structure/vehicle/raft/dugout/C = locate() in locate(3, 3, 1)
	canoe_check(C && QDELETED(L), "finishing turns the log into a canoe")
	canoe_check(C && C.mobcapacity == 2 && C.storagecapacity == 1, "two seats and one crate")

/proc/canoe_water_checks()
	var/obj/structure/vehicle/raft/dugout/C = new(locate(12, 5, 1))
	var/mob/living/human/canoe_probe/H = new(locate(12, 5, 1))
	C.driver = H
	C.ontop += H
	H.dir = NORTH
	canoe_check(C.do_vehicle_check(), "fresh water ahead is fine")
	H.dir = EAST
	canoe_check(!C.do_vehicle_check(), "the open sea is refused")
	C.forceMove(locate(12, 8, 1))
	H.forceMove(locate(12, 8, 1))
	map.windspeedvar = 1
	canoe_check(C.do_vehicle_check(), "calm shallow salt water is fine")
	map.windspeedvar = 3
	canoe_check(!C.do_vehicle_check(), "rough salt water is refused")
	map.windspeedvar = 1
	C.forceMove(locate(10, 8, 1))
	H.forceMove(locate(10, 8, 1))
	H.dir = WEST
	canoe_check(!C.do_vehicle_check(), "dry land is refused")
	canoe_check(!C.paddling(), "no paddle, no paddling")
	H.r_hand = new /obj/item/weapon/paddle(H)
	canoe_check(C.paddling(), "a paddle in hand paddles")
	H.dir = NORTH
	var/mob/living/human/canoe_probe/P = new(locate(10, 8, 1))
	C.ontop += P
	C.update_icon()
	canoe_check(H.pixel_y == -P.pixel_y && H.pixel_y != 0, "the two sit one behind the other")
	// A turn on the spot: the seats swing with the hull at once, for every facing.
	for (var/d in list(EAST, SOUTH, WEST, NORTH))
		H.dir = d
		C.dir = d
		C.updatepassdir()
		var/along_x = (d == EAST ? 6 : (d == WEST ? -6 : 0))
		var/along_y = (d == NORTH ? 6 : (d == SOUTH ? -6 : 0))
		var/lift = (d & (EAST|WEST)) ? 5 : 0
		canoe_check(H.pixel_x == along_x && H.pixel_y == along_y + lift && P.pixel_x == -along_x && P.pixel_y == -along_y + lift, "turned [dir2text(d)], both sit along the hull ([H.pixel_x],[H.pixel_y] / [P.pixel_x],[P.pixel_y])")
	// A canoe left standing off-centre: whoever gets on sits at its offset at once.
	var/datum/vehicle_offset/single/O = C.vehicle_offset_mover()
	C.vehicle_offset_sync()
	O.ox = -11
	O.oy = 7
	O.draw()
	C.ontop -= P
	C.update_icon()
	canoe_check(H.pixel_x == 0 && H.pixel_y == 0, "alone, the paddler sits amidships ([H.pixel_x],[H.pixel_y])")
	C.vehicle_offset_seat()
	canoe_check(!(P in O.carried) && P.step_x == -11 && P.step_y == 7, "someone who got off is let go where the canoe stands")
	P.step_x = 0
	P.step_y = 0
	C.ontop += P
	C.vehicle_offset_seat()
	canoe_check(P.step_x == C.step_x && P.step_y == C.step_y && C.step_x == -11 && C.step_y == 7, "getting on an off-centre canoe sits at its offset ([P.step_x],[P.step_y])")
	canoe_check(H.step_x == C.step_x && H.step_y == C.step_y, "the steerer stays seated with it")
	var/obj/structure/closet/crate/K = new(C.loc)
	C.ontop_o += K
	C.vehicle_offset_seat()
	canoe_check(K.step_x == C.step_x && K.step_y == C.step_y, "a crate loaded on an off-centre canoe rides at its offset")

// Test the same destination on the tile and smooth movement paths.
/proc/canoe_ocean_checks()
	var/turf/near = locate(12, 5, 1)
	var/turf/deep = locate(13, 5, 1)
	canoe_check(istype(deep, /turf/floor/beach/water/deep/saltwater) && istype(deep.loc, /area/caribbean/sea/sea), "the destination matches Gaia open ocean")
	map.windspeedvar = 1
	for (var/path in list(/obj/structure/vehicle/raft, /obj/structure/vehicle/raft/dugout, /obj/structure/vehicle/raft/dugout/outrigger))
		var/obj/structure/vehicle/raft/R = new path(near)
		var/mob/living/human/canoe_probe/H = new(near)
		H.dir = EAST
		H.driver_vehicle = R
		R.driver = H
		R.ontop += H
		var/deep_capable = istype(R, /obj/structure/vehicle/raft/dugout/outrigger)
		R.vehicle_offset_sync()
		var/datum/vehicle_offset/single/O = R.offset_mover
		canoe_check(R.do_vehicle_check() == deep_capable, "[R.name] tile check matches her ocean capability")
		canoe_check(O.can_cover(EAST) == deep_capable, "[R.name] pixel check matches her ocean capability")
		if (deep_capable)
			map.windspeedvar = 4
			canoe_check(!R.do_vehicle_check() && !O.can_cover(EAST), "a gale stops the outrigger even on navigable deep water")
			map.windspeedvar = 1
			R.bilge = 10
			canoe_check(!R.do_vehicle_check() && !O.can_cover(EAST), "swamping still stops the outrigger in both modes")
			R.bilge = 0
			R.offset_drive = FALSE
			R.lastmove = world.time - 100
			R.processmove(EAST)
			canoe_check(R.loc == deep && H.loc == deep, "the tile path carries the outrigger and paddler onto the deep ocean")
			R.forceMove(near)
			H.forceMove(near)
			R.offset_drive = TRUE
			R.vehicle_offset_sync()
			O.speed_x = 8
			O.pulse()
			O.pulse()
			canoe_check(R.loc == deep && H.loc == deep && R.step_x == H.step_x && O.crossings == 1, "the pixel path carries hull and paddler onto the deep ocean")
		qdel(R)
		qdel(H)

// The outrigger canoe (code/modules/naval/outrigger_canoe.dm).
/proc/canoe_outrigger_checks()
	map.windspeedvar = 1
	var/mob/living/human/canoe_probe/B = new(locate(5, 20, 1))
	var/obj/structure/vehicle/raft/dugout/D = new(locate(6, 20, 1))
	D.update_icon()
	canoe_check(D.icon_state == "dugout" && !D.pixel_w, "a plain dugout keeps her own sprite")
	canoe_check(!D.canoe_work_refusal(), "an empty canoe ashore can be worked on")
	D.ontop += B
	canoe_check(D.canoe_work_refusal(), "a canoe with someone aboard cannot")
	D.ontop -= B
	D.on_rollers = TRUE
	D.dress_rollers()
	D.booms_fitted = TRUE
	D.update_icon()
	canoe_check(D.roller_image?.pixel_x == 32 && D.roller_image?.pixel_y == 32 && D.underlays.len == 1, "fitting the booms keeps the rollers centered")
	canoe_check(D.icon == OUTRIGGER_ICON && D.icon_state == "outrigger_fitted" && D.pixel_w == -32 && D.pixel_z == -32, "booms fitted shows the half-built outrigger")
	D.driver = B
	B.dir = EAST
	canoe_check(!D.do_vehicle_check(), "she will not go with the booms unlashed")
	D.driver = null
	D.canoe_salvage(locate(6, 21, 1))
	var/obj/item/stack/material/wood/SW = locate() in locate(6, 21, 1)
	canoe_check(SW && SW.amount == 6 + OUTRIGGER_BOOM_WOOD, "taking a fitted dugout apart gives her wood and the booms back ([SW ? SW.amount : "none"])")
	D.bilge = 2
	D.become_outrigger(B)
	var/obj/structure/vehicle/raft/dugout/outrigger/C = locate() in locate(6, 20, 1)
	canoe_check(C && QDELETED(D) && C.bilge == 2, "lashing turns the dugout into an outrigger, water and all")
	if (!C)
		return
	canoe_check(C.on_rollers && C.roller_image?.pixel_x == 32 && C.roller_image?.pixel_y == 32 && C.underlays.len == 1, "the outrigger keeps exactly one correctly offset roller underlay")
	C.shed_rollers(get_turf(C))
	C.bilge = 0
	canoe_check(C.icon_state == "outrigger" && C.pixel_w == -32 && C.mobcapacity == 2 && C.storagecapacity == 1, "the outrigger's sprite and seats")
	// The open sea and the wind.
	C.forceMove(locate(12, 5, 1))
	var/mob/living/human/canoe_probe/H = new(locate(12, 5, 1))
	C.driver = H
	C.ontop += H
	H.dir = EAST
	canoe_check(C.do_vehicle_check(), "the open sea is hers")
	C.forceMove(locate(12, 8, 1))
	H.forceMove(locate(12, 8, 1))
	map.windspeedvar = 3
	canoe_check(C.do_vehicle_check(), "she rides out a wind that beaches a dugout")
	map.windspeedvar = 4
	canoe_check(!C.do_vehicle_check(), "a gale on salt water is refused")
	map.windspeedvar = 1
	// Seats: further apart than a dugout's, and no lift.
	var/mob/living/human/canoe_probe/P = new(C.loc)
	C.ontop += P
	C.dir = EAST
	C.updatepassdir()
	canoe_check(H.pixel_x == 8 && P.pixel_x == -8 && !H.pixel_y && !P.pixel_y, "two sit eight pixels fore and aft ([H.pixel_x],[H.pixel_y] / [P.pixel_x],[P.pixel_y])")
	C.ontop -= P
	// Paddle, then sail.
	canoe_check(abs(C.step_delay(NORTH) - 2.2) < 0.01, "unpaddled she makes a tile in 2.2 ([C.step_delay(NORTH)])")
	H.r_hand = new /obj/item/weapon/paddle(H)
	canoe_check(abs(C.step_delay(NORTH) - 2.0) < 0.01, "paddled, in 2.0 ([C.step_delay(NORTH)])")
	C.mast = TRUE
	C.sail_path = "/obj/item/sail/wool"
	C.update_icon()
	canoe_check(C.sail_look == "mast_furled[C.dir]" && C.overlays.len == 1, "a furled sail shows on her")
	canoe_check(abs(C.step_delay(NORTH) - 2.0) < 0.01, "a furled sail changes nothing ([C.step_delay(NORTH)])")
	C.sail_set = TRUE
	C.update_icon()
	canoe_check(C.sail_look == "mast_set[C.dir]" && C.overlays.len == 1, "a set sail replaces the furled one")
	map.windspeedvar = 4
	var/reach = 100
	for (var/d in list(NORTH, SOUTH, EAST, WEST))
		reach = min(reach, C.step_delay(d))
	canoe_check(reach <= 2.0, "a gale drives her at or faster than the paddle on her best heading ([reach])")
	map.windspeedvar = 0
	canoe_check(abs(C.step_delay(NORTH) - 2.0) < 0.01, "in a calm the paddle is quicker ([C.step_delay(NORTH)])")
	map.windspeedvar = 1
	C.drop_sail(locate(13, 9, 1))
	C.update_icon()
	canoe_check(!C.mast && !C.overlays.len && (locate(/obj/item/sail/wool) in locate(13, 9, 1)), "striking the mast gives the same sail back")
	// The outboard.
	var/obj/structure/engine/internal/gasoline/E = new(C)
	E.enginesize = 400
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small/T = new(C)
	C.engine = E
	C.fueltank = T
	C.update_icon()
	canoe_check(C.icon_state == "outrigger_motor", "an engine shows on her stern")
	canoe_check(abs(C.motor_delay() - 1.6) < 0.01 && abs(C.motor_burn() - 0.4) < 0.01, "400cc: a tile in 1.6 for 0.4 fuel ([C.motor_delay()], [C.motor_burn()])")
	C.motor_on = TRUE
	canoe_check(abs(C.step_delay(NORTH) - 2.0) < 0.01 && !C.motor_on, "a dry tank stops the engine ([C.step_delay(NORTH)])")
	T.reagents.add_reagent("gasoline", 10)
	C.motor_on = TRUE
	canoe_check(abs(C.step_delay(NORTH) - 1.6) < 0.01 && C.under_power, "with fuel the engine sets the pace ([C.step_delay(NORTH)])")
	canoe_check(abs(C.vehicle_offset_paddle_delay() - 1.6) < 0.01, "rolling by pixels she keeps the engine's pace ([C.vehicle_offset_paddle_delay()])")
	H.dir = NORTH
	C.dir = NORTH
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	C.do_move(NORTH)
	canoe_check(C.y == 9 && abs(T.reagents.get_reagent_amount("gasoline") - 9.6) < 0.01, "a tile under power burns its fuel ([T.reagents.get_reagent_amount("gasoline")])")
	C.drop_outboard(locate(13, 10, 1))
	C.update_icon()
	canoe_check(!C.engine && !C.fueltank && E.loc == locate(13, 10, 1) && T.loc == locate(13, 10, 1) && C.icon_state == "outrigger", "the wrench leaves engine and tank beside her")

// Hauling over land (code/modules/naval/boat_hauling.dm).
/proc/canoe_hauling_checks()
	var/mob/living/human/canoe_probe/P = new(locate(21, 20, 1))
	var/obj/structure/vehicle/raft/R = new(locate(20, 20, 1))
	var/obj/structure/vehicle/raft/dugout/D = new(locate(20, 23, 1))
	var/obj/structure/vehicle/raft/dugout/outrigger/C = new(locate(20, 26, 1))
	var/obj/structure/vehicle/motorcycle/M = new(locate(25, 26, 1))
	canoe_check(M.drag_delay(P) == BOAT_DRAG_EASY && !M.haul_refusal(), "a motorcycle drags as it always did")
	canoe_check(R.drag_delay(P) == BOAT_DRAG_LIGHT && D.drag_delay(P) == BOAT_DRAG_LIGHT, "a raft and a dugout are light")
	canoe_check(C.drag_delay(P) == BOAT_DRAG_HEAVY, "an outrigger is heavy for one")
	var/mob/living/human/canoe_probe/H1 = new(locate(19, 26, 1))
	canoe_check(C.drag_delay(P) == BOAT_DRAG_LIGHT, "one helper beside her makes her light")
	var/mob/living/human/canoe_probe/H2 = new(locate(19, 27, 1))
	canoe_check(C.drag_delay(P) == BOAT_DRAG_EASY, "two make her easy")
	C.engine = new /obj/structure/engine/internal/gasoline(C)
	canoe_check(C.drag_delay(P) == BOAT_DRAG_LIGHT, "an engine costs one helper")
	qdel(C.engine)
	C.engine = null
	H1.forceMove(locate(1, 1, 1))
	H2.forceMove(locate(1, 1, 1))
	C.on_rollers = TRUE
	C.dress_rollers()
	canoe_check(C.drag_delay(P) == BOAT_DRAG_EASY && C.underlays.len == 1, "on rollers one person drags her easily")
	// Loaded, she will not budge; empty, she moves.
	P.forceMove(locate(21, 26, 1))
	C.pulledby = P
	P.pulling = C
	C.ontop_o += new /obj/structure/closet/crate(C.loc)
	canoe_check(!C.Move(locate(21, 26, 1), EAST) && C.x == 20 && !P.pulling, "a loaded boat on land will not budge, and the pull is dropped")
	C.ontop_o.Cut()
	for (var/obj/structure/closet/crate/K in locate(20, 26, 1))
		qdel(K)
	C.pulledby = P
	P.forceMove(locate(22, 26, 1))
	C.Move(locate(21, 26, 1), EAST)
	canoe_check(C.x == 21 && C.on_rollers, "empty, she rolls a tile")
	// Into the water: the rollers stay on the beach.
	C.forceMove(locate(9, 15, 1))
	C.Move(locate(10, 15, 1), EAST)
	canoe_check(C.x == 10 && !C.on_rollers && !C.underlays.len && (locate(/obj/item/boat_rollers) in locate(9, 15, 1)), "she floats off her rollers, which stay ashore")
	canoe_check(C.drag_delay(P) == BOAT_DRAG_EASY && !C.haul_text(), "afloat she tows easily")
	var/obj/structure/closet/crate/load = new(C.loc)
	var/obj/structure/closet/crate/stale = new(locate(11, 16, 1))
	var/mob/living/human/canoe_probe/rider = new(C.loc)
	load.anchored = TRUE
	C.ontop_o += list(load, stale)
	C.ontop += rider
	var/turf/land = locate(9, 15, 1)
	var/turf/ice = locate(10, 14, 1)
	ice = ice.ChangeTurf(/turf/floor/beach/water/ice, FALSE, FALSE)
	for (var/turf/blocked in list(land, ice))
		C.pulledby = P
		P.pulling = C
		canoe_check(!C.Move(blocked, get_dir(C, blocked)) && C.x == 10 && C.y == 15 && load.loc == C.loc && rider.loc == C.loc && !P.pulling, "loaded tow refuses [blocked.type] without moving the hull or load")
	var/turf/wet = locate(11, 15, 1)
	C.pulledby = P
	P.pulling = C
	canoe_check(!C.haul_refusal(wet) && C.Move(wet, EAST) && C.loc == wet && load.loc == wet && rider.loc == wet && stale.loc == locate(11, 16, 1), "successful afloat tow carries only co-located riders and cargo")
	C.ontop.Cut()
	C.ontop_o.Cut()

	var/turf/shore = locate(9, 14, 1)
	var/obj/structure/vehicle/raft/ice_haul = new(shore)
	ice_haul.on_rollers = TRUE
	ice_haul.dress_rollers()
	canoe_check(ice_haul.Move(ice, EAST) && !ice_haul.afloat() && ice_haul.on_rollers && !(locate(/obj/item/boat_rollers) in shore), "solid ice keeps fitted rollers in place")
	canoe_check(ice_haul.Move(locate(11, 14, 1), EAST) && !ice_haul.on_rollers && (locate(/obj/item/boat_rollers) in ice), "she sheds the rollers only on reaching liquid water")
	canoe_check(findtext(D.haul_text(), "light enough") && findtext(R.small_craft_text(), "light enough"), "a look says how she drags")

// Two crews may begin lifting the same crate before either finishes.
/proc/canoe_cargo_load_overlap(first_type, second_type)
	var/obj/structure/vehicle/first = new first_type(locate(10, 29, 1))
	var/obj/structure/vehicle/second = new second_type(locate(12, 29, 1))
	var/mob/living/human/canoe_probe/first_loader = new(locate(10, 28, 1))
	var/mob/living/human/canoe_probe/second_loader = new(locate(12, 28, 1))
	var/obj/structure/closet/crate/cargo = new(locate(11, 29, 1))
	var/list/finished = list(FALSE, FALSE)
	spawn(0)
		first.MouseDrop_T(cargo, first_loader)
		finished[1] = TRUE
	sleep(5)
	spawn(0)
		second.MouseDrop_T(cargo, second_loader)
		finished[2] = TRUE
	sleep(5)
	var/both_working = !first_loader.may_do_after && !second_loader.may_do_after
	for (var/i in 1 to 50)
		if (finished[1] && finished[2])
			break
		sleep(1)
	canoe_check(both_working && finished[1] && finished[2] && cargo.anchored && cargo.loc == first.loc && (cargo in first.ontop_o) && !(cargo in second.ontop_o), "overlapping loads keep the crate with the [first.name] that finished first")
	qdel(first_loader)
	qdel(second_loader)
	qdel(cargo)
	qdel(first)
	qdel(second)

// Upkeep from use (code/modules/naval/small_boat_upkeep.dm).
/proc/canoe_upkeep_checks()
	map.windspeedvar = 1
	var/obj/structure/vehicle/raft/R = new(locate(11, 25, 1))
	var/obj/structure/vehicle/raft/dugout/D = new(locate(11, 26, 1))
	var/obj/structure/vehicle/raft/dugout/outrigger/C = new(locate(11, 27, 1))
	canoe_check(R.lash_wear == BOAT_RAFT_NEW_WEAR && !D.lash_wear && !C.lash_wear, "a new raft is part worn, a canoe is tight")
	canoe_check(R.has_lashings() && !D.has_lashings() && C.has_lashings() && !R.soaks() && D.soaks() && C.soaks(), "who has lashings and who soaks")
	canoe_check(!R.wear_delay() && R.step_delay(NORTH) == 1.8 && !R.leak_chance(), "a new raft is not slowed and is tight")
	// Fresh water wears half as fast as salt.
	R.boat_wear()
	canoe_check(abs(R.lash_wear - (BOAT_RAFT_NEW_WEAR + BOAT_WEAR_FRESH)) < 0.001, "a fresh water tile wears the lashings a little")
	R.forceMove(locate(13, 8, 1))
	R.lash_wear = BOAT_RAFT_NEW_WEAR
	R.boat_wear()
	canoe_check(abs(R.lash_wear - (BOAT_RAFT_NEW_WEAR + BOAT_WEAR_FRESH * 2)) < 0.001, "a salt water tile wears twice as much")
	R.lash_wear = BOAT_LASH_SLACK
	canoe_check(R.wear_delay() == 0.2 && R.step_delay(NORTH) == 2.0 && !R.leak_chance(), "slack lashings slow her")
	R.lash_wear = BOAT_LASH_LOOSE
	canoe_check(R.leak_chance() == 30, "loose lashings let water in")
	canoe_check(findtext(R.upkeep_text(), "loose"), "a look says the lashings are loose")
	R.lash_wear = 100
	R.boat_wear()
	canoe_check(R.lash_wear == 100 && !QDELETED(R), "she never comes apart")
	// A dugout hull soaks; dressing halves it and wears off.
	D.boat_wear()
	canoe_check(abs(D.soak - BOAT_WEAR_FRESH) < 0.001 && !D.lash_wear, "a dugout soaks and has no lashings to wear")
	D.soak = 0
	D.dressing = 2
	D.boat_wear()
	canoe_check(abs(D.soak - BOAT_WEAR_FRESH / 2) < 0.001 && D.dressing == 1, "a dressed hull soaks half as fast")
	D.boat_wear()
	canoe_check(!D.dressing, "the dressing wears off")
	D.soak = BOAT_SOAK_HEAVY
	canoe_check(abs(D.wear_delay() - 0.3) < 0.01 && abs(D.step_delay(NORTH) - 1.9) < 0.01, "a heavy hull is a little slower ([D.wear_delay()], [D.step_delay(NORTH)])")
	D.soak = BOAT_SOAK_LOGGED
	canoe_check(D.wear_delay() == 0.8, "a waterlogged one much slower")
	// Hauled out she dries by the minute.
	D.pulledby = null
	D.Move(locate(9, 26, 1), WEST)
	canoe_check(D.x == 9 && !isnull(D.ashore_since), "hauled ashore she starts to dry")
	D.ashore_since = world.time - 3 * 600
	D.dry_out()
	canoe_check(abs(D.soak - (BOAT_SOAK_LOGGED - 3 * BOAT_DRY_PER_MINUTE)) < 0.5, "three minutes ashore take 30 off her soak ([D.soak])")
	D.ashore_since = world.time - 60 * 600
	D.Move(locate(10, 26, 1), EAST)
	canoe_check(D.x == 10 && !D.soak && isnull(D.ashore_since), "an hour ashore and she launches dry")
	// The outrigger: both kinds of wear, and her sail.
	C.lash_wear = BOAT_LASH_SLACK
	C.soak = BOAT_SOAK_HEAVY
	canoe_check(abs(C.step_delay(NORTH) - 2.7) < 0.01, "an outrigger pays for slack lashings and a heavy hull ([C.step_delay(NORTH)])")
	C.lash_wear = 0
	C.soak = 0
	C.mast = TRUE
	C.sail_set = TRUE
	C.forceMove(locate(13, 8, 1))
	map.windspeedvar = 2
	for (var/i in 1 to 200)
		C.sail_weather()
	canoe_check(!C.sail_torn, "a moderate wind never tears the sail")
	map.windspeedvar = 4
	C.sail_set = FALSE
	for (var/i in 1 to 200)
		C.sail_weather()
	canoe_check(!C.sail_torn, "a furled sail is safe in a gale")
	C.sail_set = TRUE
	for (var/i in 1 to 2000)
		C.sail_weather()
	canoe_check(C.sail_torn && C.sail_look == "mast_torn[C.dir]", "a sail left set in a gale tears, and shows it")
	canoe_check(abs(C.step_delay(NORTH) - 2.2) < 0.01, "a torn sail drives nothing ([C.step_delay(NORTH)])")
	canoe_check(findtext(C.upkeep_text(), "torn"), "a look says the sail is torn")
	C.drop_sail(locate(13, 9, 1))
	canoe_check(!C.sail_torn, "striking the mast clears the tear")
	map.windspeedvar = 1

/proc/canoe_last_seat_checks()
	var/obj/structure/vehicle/raft/dugout/C = new(locate(22, 4, 1))
	var/mob/living/human/canoe_probe/pilot = new(C.loc)
	pilot.driver = TRUE
	pilot.driver_vehicle = C
	C.driver = pilot
	C.ontop += pilot
	var/turf/first_shore = locate(22, 5, 1)
	var/turf/second_shore = locate(22, 3, 1)
	var/mob/living/human/canoe_probe/first = new(first_shore)
	var/mob/living/human/canoe_probe/second = new(second_shore)
	var/list/finished = list(FALSE, FALSE)
	canoe_check(C.ontop.len == 1 && C.mobcapacity == 2, "dugout has one available passenger seat")
	spawn(0)
		C.MouseDrop_T(first, first)
		finished[1] = TRUE
	sleep(5)
	var/first_waiting = !first.may_do_after && !(first in C.ontop)
	spawn(0)
		C.MouseDrop_T(second, second)
		finished[2] = TRUE
	sleep(5)
	canoe_check(first_waiting && !second.may_do_after && !(second in C.ontop), "both normal boarding attempts began before the free seat was taken")
	for (var/i in 1 to 100)
		if (finished[1] && finished[2])
			break
		sleep(1)
	canoe_check(finished[1] && finished[2], "both boarding actions finish")
	canoe_check(first.loc == C.loc && (first in C.ontop), "first passenger boards the last seat normally")
	canoe_check(C.ontop.len == C.mobcapacity && second.loc == second_shore && !(second in C.ontop), "the last seat cannot take a second passenger")

/proc/canoe_pile_total(turf/T, kind)
	. = 0
	for (var/obj/item/stack/S in T)
		if (S.type != kind || QDELETED(S))
			continue
		canoe_check(S.amount > 0 && S.amount <= S.max_amount, "returned [S.name] does not overfill its stack ([S.amount])")
		. += S.amount

/proc/canoe_salvage_pile_checks()
	var/turf/dugout_tile = locate(25, 18, 1)
	var/obj/structure/vehicle/raft/dugout/D = new(dugout_tile)
	D.booms_fitted = TRUE
	new /obj/item/stack/material/wood(dugout_tile, 49, FALSE)
	D.canoe_salvage(dugout_tile)
	var/dugout_total = canoe_pile_total(dugout_tile, /obj/item/stack/material/wood)
	canoe_check(dugout_total == 49 + 6 + OUTRIGGER_BOOM_WOOD, "part-fitted dugout returns the hull and all booms ([dugout_total])")

	var/turf/finished_tile = locate(26, 18, 1)
	var/obj/structure/vehicle/raft/dugout/outrigger/C = new(finished_tile)
	new /obj/item/stack/material/wood(finished_tile, 49, FALSE)
	new /obj/item/stack/material/rope(finished_tile, 49, FALSE)
	C.canoe_salvage(finished_tile)
	var/wood_total = canoe_pile_total(finished_tile, /obj/item/stack/material/wood)
	var/rope_total = canoe_pile_total(finished_tile, /obj/item/stack/material/rope)
	canoe_check(wood_total == 49 + 6 + OUTRIGGER_BOOM_WOOD / 2, "finished outrigger returns the hull and half the boom wood ([wood_total])")
	canoe_check(rope_total == 49 + OUTRIGGER_LASH_ROPE, "finished outrigger returns all lashing rope ([rope_total])")

	var/turf/booms_tile = locate(27, 18, 1)
	var/obj/structure/vehicle/raft/dugout/F = new(booms_tile)
	F.booms_fitted = TRUE
	var/mob/living/human/canoe_probe/H = new(locate(27, 19, 1))
	var/obj/item/weapon/hammer/Hammer = new(H)
	H.put_in_active_hand(Hammer)
	new /obj/item/stack/material/wood(booms_tile, 49, FALSE)
	canoe_check(F.canoe_work(Hammer, H) && !F.booms_fitted && !QDELETED(F), "hammering off the booms leaves a plain dugout")
	var/booms_total = canoe_pile_total(booms_tile, /obj/item/stack/material/wood)
	canoe_check(booms_total == 49 + OUTRIGGER_BOOM_WOOD, "hammering off the booms returns all their wood ([booms_total])")

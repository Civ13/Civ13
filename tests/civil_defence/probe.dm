// Native probe for civil defence (code/modules/1713/civil_defence.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/civil_defence/probe.dm 300
// Levels: z1 is the shelter level under the surface (z2); z3 is the open air
// over it, where the aircraft fly and (as the top level) fallout falls. The
// fixture has no cable grid, so power is stood in for.
/world
	hub = ""
	hub_password = ""
	maxx = 90
	maxy = 30
	maxz = 3
	turf = /turf/floor/grass
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

// A bare map, so a new human finds no land of origins to look up.
/obj/map_metadata/civil_probe/New()
	map = src

/area/civil_probe_outside
	location = AREA_OUTSIDE

var/civil_failures = 0
var/civil_runtime_error = FALSE
var/civil_probe_power = TRUE
/obj/structure/air_raid_siren/siren_powered()
	return civil_probe_power
/obj/structure/air_filter/filter_powered()
	return civil_probe_power
/obj/structure/radar_station/radar_powered()
	return TRUE
/proc/civil_check(condition, label)
	if (!condition)
		civil_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	civil_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		civil_probe_run()
	catch(var/exception/e)
		civil_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = civil_failures, "runtime_error" = civil_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/civil_human(turf/T)
	if (!config)
		config = new
		config.webhook_can_fire = FALSE
	if (!map)
		new /obj/map_metadata/civil_probe
	if (!all_species.len)
		makeDatumRefLists()
	if (!GLOB.stat_set_event)
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
	var/mob/living/human/H = new(T)
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.a_intent = I_HELP
	return H

/proc/civil_probe_run()
	civil_siren_cases()
	civil_blast_door_cases()
	civil_hatch_cases()
	civil_filter_cases()
	civil_ration_cases()

// ---- Siren ----

/proc/civil_siren_cases()
	var/obj/structure/radar_station/R = new(locate(30, 10, 2))
	R.on = TRUE // switched on without its sweep timer: the siren reads radar_contacts() itself
	var/obj/structure/air_raid_siren/S = new(locate(32, 10, 2))
	var/mob/living/human/near = civil_human(locate(32, 14, 2))
	var/mob/living/human/below = civil_human(locate(33, 14, 1))
	var/mob/living/human/far = civil_human(locate(88, 10, 2))
	civil_check(S.icon_state == "air_raid_siren" && !S.sounding, "a new siren is quiet")
	civil_check(S.siren_radar() == R, "it finds the running radar station beside it")

	S.armed = TRUE
	S.process()
	civil_check(!S.sounding, "armed, with nothing in the air, it stays quiet")

	var/obj/structure/vehicleparts/axis/aircraft/A = new(locate(30, 25, 3))
	A.flight_state = AIRCRAFT_LOW
	airborne_aircraft |= A
	civil_check(A in R.radar_contacts(), "the radar sees an aircraft 15 tiles off")
	S.process()
	civil_check(S.sounding && S.icon_state == "air_raid_siren_on", "an aircraft on the radar sets the armed siren wailing")
	var/list/heard = S.siren_listeners()
	civil_check((near in heard) && (below in heard) && !(far in heard), "it warns people on its level and the shelter level, not 56 tiles off")
	civil_check(S.next_warning > world.time && S.siren_wail() == 0, "the warning is not repeated straight away")

	civil_probe_power = FALSE
	S.process()
	civil_check(!S.sounding, "without power it falls silent")
	civil_probe_power = TRUE
	S.process()
	civil_check(S.sounding, "with power back it wails again")

	airborne_aircraft -= A
	S.process()
	civil_check(!S.sounding && S.icon_state == "air_raid_siren", "it winds down once the aircraft has gone")

	R.on = FALSE
	airborne_aircraft |= A
	S.process()
	civil_check(!S.sounding, "with the radar off it ignores the aircraft")
	airborne_aircraft -= A

	S.armed = FALSE
	S.manual = TRUE
	S.process()
	civil_check(S.sounding, "sounded by hand it wails with nothing in the air")
	S.manual = FALSE
	civil_check(S.process() == PROCESS_KILL && !S.sounding, "switched off it stops and leaves the process")

	for (var/atom/movable/AM in list(A, R, S, near, below, far))
		AM.loc = null
		qdel(AM)

// ---- Blast door ----

/proc/civil_blast_door_cases()
	var/obj/structure/simple_door/key_door/anyone/blast_door/D = new(locate(25, 20, 2))
	civil_check(D.icon_state == "blast_door" && D.hardness == 12 && D.explosion_resistance > 10, "a shut blast door is hard and stops a blast better than a wall")
	D.ex_act(3)
	civil_check(D.hardness == 12, "a light blast does it no harm")
	for (var/i in 1 to 5)
		D.ex_act(1)
	civil_check(!QDELETED(D) && D.hardness == 2, "it stands five devastating blasts")
	D.ex_act(1)
	civil_check(QDELETED(D), "the sixth brings it down")
	var/obj/structure/simple_door/key_door/anyone/fire_door/steel/F = new(locate(26, 20, 2))
	F.ex_act(1)
	civil_check(QDELETED(F), "a steel fire door is blown in by one")

// ---- Shelter hatch ----

/proc/civil_hatch_cases()
	var/obj/structure/multiz/ladder/shelter_hatch/top = new(locate(20, 5, 2))
	var/mob/living/human/up = civil_human(locate(20, 6, 2))
	var/mob/living/human/down = civil_human(locate(20, 6, 1))
	civil_check(!top.open && top.shelter_refusal(up), "a new hatch is shut and nobody climbs through")
	top.attack_hand(up)
	var/obj/structure/multiz/ladder/up/shelter_hatch/bottom = top.target
	civil_check(top.open && top.icon_state == "shelter_hatch_open", "a hand opens it from above")
	civil_check(istype(bottom) && bottom.loc == locate(20, 5, 1) && bottom.find_target() == top, "opening it sets up the ladder on the clear ground below")
	civil_check(!top.shelter_refusal(up), "open, it can be climbed")
	civil_check(shelter_hatch_pass(up, top) && up.loc == locate(20, 5, 1), "climbing down it reaches the shelter level")
	civil_check(shelter_hatch_pass(up, bottom) && up.loc == locate(20, 5, 2), "climbing up the ladder comes back out")

	civil_check(bottom.shelter_toggle_bolt(top, down) && !top.open && top.bolted, "from below, grab intent pulls it shut and bolts it")
	top.attack_hand(up)
	civil_check(!top.open && findtext(top.shelter_refusal(up), "bolted"), "bolted, it won't open from above")
	bottom.attack_hand(down)
	civil_check(top.open && !top.bolted, "a hand from below draws the bolt and opens it")

	var/obj/structure/multiz/ladder/shelter_hatch/blocked = new(locate(22, 5, 2))
	var/turf/rock = locate(22, 5, 1)
	rock.density = TRUE
	civil_check(!blocked.shelter_shaft() && !blocked.target, "with solid ground below there is no ladder")
	blocked.open = TRUE
	civil_check(findtext(blocked.shelter_refusal(up), "no clear ground"), "and nobody climbs down it")
	rock.density = FALSE

	for (var/atom/movable/AM in list(up, down, blocked, top))
		AM.loc = null
		qdel(AM)

// ---- Air filter ----

// A 3x3 room at (6..8, 6..8) on z3 with a blast door in its north wall.
/proc/civil_filter_room()
	for (var/x in 5 to 9)
		for (var/y in 5 to 9)
			if (x == 5 || x == 9 || y == 5 || y == 9)
				var/turf/T = locate(x, y, 3)
				T.density = TRUE
	var/turf/doorway = locate(7, 9, 3)
	doorway.density = FALSE
	return new /obj/structure/simple_door/key_door/anyone/blast_door(doorway)

/proc/civil_filter_cases()
	var/obj/structure/simple_door/key_door/anyone/blast_door/D = civil_filter_room()
	var/obj/structure/air_filter/F = new(locate(6, 6, 3))
	var/mob/living/human/inside = civil_human(locate(8, 8, 3))
	var/mob/living/human/outside = civil_human(locate(15, 15, 3))

	civil_probe_power = FALSE
	civil_check(!F.filter_switch_on(null) && !F.on, "with no power and no crank it won't start")
	F.crank_seconds = 4
	civil_check(F.filter_switch_on(null) && F.on && F.icon_state == "air_filter_on", "a wound crank starts it")
	civil_check(F.clean_turfs && F.clean_turfs.len == 9, "it keeps the 9 tiles of its sealed room")
	civil_check(civil_defence_air_clean(inside) && !civil_defence_air_clean(outside), "the room's air is clean, the air outside is not")
	F.process()
	F.process()
	civil_check(F.on && F.crank_seconds == 0, "cranked time runs down two seconds a tick")
	civil_check(F.process() == PROCESS_KILL && !F.on && !civil_defence_air_clean(inside), "when the crank has run down it stops")
	civil_probe_power = TRUE
	civil_check(F.filter_switch_on(null), "on power it runs")

	D.state = TRUE
	F.process()
	civil_check(!F.clean_turfs && !civil_defence_air_clean(inside), "with the blast door open the room is not sealed")
	D.state = FALSE
	F.process()
	civil_check(F.clean_turfs && civil_defence_air_clean(inside), "shut again, it is")
	var/obj/structure/simple_door/key_door/anyone/wood/W = new(locate(7, 9, 3))
	D.loc = null
	F.process()
	civil_check(!F.clean_turfs, "an ordinary wooden door is not airtight")
	W.loc = null
	qdel(W)
	D.loc = locate(7, 9, 3)
	var/turf/roofless = locate(8, 6, 3)
	var/area/old_area = roofless.loc
	var/area/civil_probe_outside/sky = new
	sky.contents += roofless
	F.process()
	civil_check(!F.clean_turfs, "a tile open to the sky unseals the room")
	old_area.contents += roofless
	F.process()
	civil_check(F.clean_turfs && F.clean_turfs.len == 9, "under the roof again it is sealed")

	// Fallout: the top level takes global radiation.
	inside.radiation = 0
	outside.radiation = 0
	global_radiation = 500
	inside.handle_mutations_and_radiation()
	outside.handle_mutations_and_radiation()
	global_radiation = 0
	civil_check(inside.radiation == 0 && outside.radiation > 0, "in the filtered room nobody takes fallout; outside they do")

	// A radiation pulse.
	inside.radiation = 0
	outside.radiation = 0
	radiation_pulse(locate(11, 11, 3), 20, 1000, 1, FALSE, TRUE)
	civil_check(inside.radiation == 0 && outside.radiation > 0, "a radiation pulse reaches the people outside, not those inside")

	// Chemical gas.
	var/obj/effect/effect/smoke/chem/payload/chlorine_gas/G = new(locate(12, 12, 3), 50)
	G.reagents.splash(inside, 10, copy = TRUE)
	G.reagents.splash(outside, 10, copy = TRUE)
	civil_check(G.reagents.total_volume > 0 && inside.touching.total_volume == 0 && outside.touching.total_volume > 0, "a gas cloud splashes the people outside, not those inside")
	F.filter_switch_off(null, null)
	G.reagents.splash(inside, 10, copy = TRUE)
	civil_check(inside.touching.total_volume > 0, "with the filter off the gas reaches them")

	for (var/atom/movable/AM in list(G, F, D, inside, outside))
		AM.loc = null
		qdel(AM)

// ---- Ration box ----

/proc/civil_ration_cases()
	var/turf/T = locate(40, 25, 2)
	var/obj/item/civil_defence_rations/stocked/S = new(T)
	var/meals = 0
	var/water = 0
	for (var/obj/item/I in S)
		if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/MRE/generic))
			meals++
		else if (istype(I, /obj/item/weapon/reagent_containers/food/drinks/can/water))
			var/obj/item/weapon/reagent_containers/food/drinks/can/water/C = I
			if (C.reagents && C.reagents.get_reagent_amount("water") == 50)
				water++
	civil_check(S.sealed && meals == 2 && water == 2, "a stocked box holds two meal packs and two full cans of water, sealed")
	civil_check(civil_defence_rations_keep(S), "food sealed in it keeps")
	var/list/out = S.ration_open(null)
	civil_check(out.len == 4 && QDELETED(S), "opening it hands back the four items and the carton is gone")
	for (var/obj/item/I in out)
		civil_check(I.loc == T, "[I] lies where the box was")

	var/obj/item/civil_defence_rations/B = new(T)
	civil_check(!B.ration_seal(null) && !B.sealed, "an empty box won't seal")
	var/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/M = new(T)
	B.attackby(M, null)
	civil_check(M.loc == B && !civil_defence_rations_keep(B), "food packs into it, but it keeps only once sealed")
	civil_check(B.ration_seal(null) && civil_defence_rations_keep(B), "sealed, it keeps the food")
	var/obj/item/weapon/reagent_containers/food/drinks/can/water/C2 = new(T)
	B.attackby(C2, null)
	civil_check(C2.loc == T, "nothing more goes into a sealed box")
	var/obj/item/stack/rods/rod = new(T)
	civil_check(!B.ration_packable(rod) && B.ration_packable(C2), "it takes only food and drink")

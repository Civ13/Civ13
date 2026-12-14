// Native probe for cables and pipes through walls
// (code/game/objects/building_services.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/building_services/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 20
	maxz = 2
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/building_services_probe/New()
	return
var/vr_failures = 0
var/vr_runtime_error = FALSE
/proc/vr_check(condition, label)
	if (!condition)
		vr_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	vr_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/building_services_probe
		Master.start_timer_loop()
		vr_checks()
	catch(var/exception/e)
		vr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = vr_failures, "runtime_error" = vr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/vr_checks()
	var/mob/living/human/U = new /mob/living/human(locate(5, 4, 1))
	U.a_intent = I_HELP
	var/obj/covers/wood_wall/W = new /obj/covers/wood_wall(locate(5, 5, 1))
	var/obj/item/stack/cable_coil/coil = new /obj/item/stack/cable_coil(U)
	coil.amount = 10

	// Nothing goes in before a chase is cut.
	vr_check(W.building_service_attackby(coil, U) && !W.service_cable() && coil.amount == 10, "a coil on an unchased wall only explains")

	// A chisel cannot cut stone; a pickaxe is needed there.
	var/obj/covers/stone_wall/S = new /obj/covers/stone_wall(locate(10, 5, 1))
	var/obj/item/weapon/chisel_probe = null
	for (var/path in typesof(/obj/item))
		var/obj/item/I = path
		if (initial(I.tool_flags) & TOOL_CHISEL)
			chisel_probe = new path(U)
			break
	vr_check(chisel_probe && S.building_service_attackby(chisel_probe, U) && !S.service_chase, "a chisel does not cut a chase in stone")

	// A chased wall takes a straight cable that joins both sides.
	W.service_chase = TRUE
	var/obj/structure/cable/south = new /obj/structure/cable(locate(5, 4, 1))
	south.set_cable_shape(NORTH, SOUTH)
	var/obj/structure/cable/north = new /obj/structure/cable(locate(5, 6, 1))
	north.set_cable_shape(NORTH, SOUTH)
	W.building_service_attackby(coil, U)
	var/obj/structure/cable/inside = W.service_cable()
	vr_check(inside && coil.amount == 9, "a coil feeds one cable through the chase")
	vr_check(inside && (south in inside.connections) && (north in inside.connections), "the cable in the wall joins the cables on both sides")
	W.building_service_attackby(coil, U)
	vr_check(coil.amount == 9, "only one cable fits in a chase")

	// A pipe on the user's tile slides into the wall and joins its neighbours.
	var/obj/covers/wood_wall/W2 = new /obj/covers/wood_wall(locate(15, 5, 1))
	W2.service_chase = TRUE
	var/obj/structure/aqueduct/pipe/P = new /obj/structure/aqueduct/pipe(locate(15, 4, 1))
	new /obj/structure/aqueduct/pipe(locate(15, 6, 1))
	building_service_move(P, get_turf(W2))
	vr_check(W2.service_pipe() == P, "the water pipe now runs inside the wall")
	vr_check(aqueduct_piece_at(get_step(P, NORTH)) && aqueduct_piece_at(get_turf(P)) == P, "the pipe in the wall sits next to the pipe beyond it")
	var/obj/structure/fluid_pipe/FP = new /obj/structure/fluid_pipe(locate(16, 4, 1))
	vr_check(building_service_pipe(FP) && !building_service_pipe(new /obj/structure/sewer_piece/drain(locate(17, 4, 1))), "factory pipes fit a chase, drains do not")

	// Breaking the wall cuts the cable and bursts the pipe.
	qdel(W)
	vr_check(QDELETED(inside), "the cable inside snaps when the wall breaks")
	qdel(W2)
	vr_check(QDELETED(P), "the pipe inside bursts when the wall breaks")
	vr_check(!QDELETED(south) && !QDELETED(north), "cables outside the wall survive")

	// Floor sleeves: pipes at the same spot on two levels join.
	var/turf/up_t = locate(20, 10, 2)
	var/turf/down_t = locate(20, 10, 1)
	var/obj/structure/fluid_pipe/FU = new /obj/structure/fluid_pipe(up_t)
	var/obj/structure/fluid_pipe/FD = new /obj/structure/fluid_pipe(down_t)
	vr_check(!(FD in fluid_pipe_neighbours(FU)), "pipes on two levels do not join without sleeves")
	new /obj/structure/floor_sleeve(up_t)
	vr_check(!floor_sleeve_link(up_t, FALSE), "one sleeve alone joins nothing")
	var/obj/structure/floor_sleeve/SD = new /obj/structure/floor_sleeve(down_t)
	vr_check(floor_sleeve_link(up_t, FALSE) == down_t && floor_sleeve_link(down_t, TRUE) == up_t, "a sleeve pair links the two levels")
	vr_check((FD in fluid_pipe_neighbours(FU)) && (FU in fluid_pipe_neighbours(FD)), "factory pipes join through sleeves both ways")

	// Aqueduct water falls through a sleeve but never climbs one.
	new /turf/floor/beach/water(locate(22, 12, 2))
	var/obj/structure/aqueduct_intake/IU = new /obj/structure/aqueduct_intake(locate(21, 12, 2))
	new /obj/structure/aqueduct/pipe(locate(21, 11, 2))
	new /obj/structure/aqueduct/pipe(locate(21, 10, 2))
	var/obj/structure/aqueduct/pipe/AU = new /obj/structure/aqueduct/pipe(locate(20, 10, 2))
	var/obj/structure/aqueduct/pipe/AD = new /obj/structure/aqueduct/pipe(locate(20, 10, 1))
	var/obj/structure/aqueduct/pipe/AD2 = new /obj/structure/aqueduct/pipe(locate(19, 10, 1))
	var/list/reached = aqueduct_walk(IU)
	vr_check(reached[AU] && reached[AD] && reached[AD2], "aqueduct water falls through the sleeve to the level below")
	new /turf/floor/beach/water(locate(17, 10, 1))
	var/obj/structure/aqueduct_intake/ID = new /obj/structure/aqueduct_intake(locate(18, 10, 1))
	reached = aqueduct_walk(ID)
	vr_check(reached[AD] && !reached[AU], "aqueduct water does not climb a sleeve")

	// Drains: waste falls through a sleeve, never up.
	var/obj/structure/sewer_piece/drain/DU = new /obj/structure/sewer_piece/drain(locate(25, 15, 2))
	var/obj/structure/sewer_piece/drain/DD = new /obj/structure/sewer_piece/drain(locate(25, 15, 1))
	new /obj/structure/floor_sleeve(locate(25, 15, 2))
	new /obj/structure/floor_sleeve(locate(25, 15, 1))
	var/datum/callback/never = CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(building_probe_never))
	vr_check(DD in sewer_walk(list(DU), never), "waste falls through a sleeve to the drain below")
	vr_check(!(DU in sewer_walk(list(DD), never)), "waste does not climb a sleeve")

	// Taking a sleeve away parts the levels.
	qdel(SD)
	vr_check(!floor_sleeve_link(up_t, FALSE) && !(FD in fluid_pipe_neighbours(FU)), "removing a sleeve parts the pipes")

	vr_storey_plumbing()
	vr_storey_wall_chases()
	vr_fish_runs()

/// Builds a loft floor on storey of T.
/proc/vr_loft(turf/T, storey)
	var/obj/structure/loft/L = new /obj/structure/loft(T)
	L.storey = storey
	return L

/// Makes O a fitting of storey and returns it.
/proc/vr_up(obj/O, storey)
	if (storey)
		O.storey_fitting_put(storey)
	return O

// Pipes on storeys of one tile row (plumbing_storeys.dm).
/proc/vr_storey_plumbing()
	// Factory pipes: storeys stay apart side by side and on one tile.
	var/turf/A = locate(3, 15, 1)
	var/turf/B = get_step(A, EAST)
	vr_loft(A, 1)
	vr_loft(B, 1)
	vr_loft(A, 2)
	var/obj/structure/fluid_pipe/G = new /obj/structure/fluid_pipe(A)
	var/obj/structure/fluid_pipe/U1 = vr_up(new /obj/structure/fluid_pipe(A), 1)
	var/obj/structure/fluid_pipe/U1B = vr_up(new /obj/structure/fluid_pipe(B), 1)
	var/obj/structure/fluid_pipe/GB = new /obj/structure/fluid_pipe(B)
	var/obj/structure/fluid_pipe/U2 = vr_up(new /obj/structure/fluid_pipe(A), 2)
	var/list/n = fluid_pipe_neighbours(U1)
	vr_check((U1B in n) && !(GB in n) && !(G in n) && !(U2 in n), "a storey's factory pipe joins only its own storey beside it, not the pipes under or over it")
	vr_check((GB in fluid_pipe_neighbours(G)) && !(U1B in fluid_pipe_neighbours(G)), "a ground pipe joins only ground pipes beside it")
	vr_check((EAST in U1.joined_dirs()) && (EAST in G.joined_dirs()) && !(EAST in U2.joined_dirs()), "each run draws joins only to its own storey")
	var/obj/structure/floor_sleeve/S0 = new /obj/structure/floor_sleeve(A)
	vr_check(!(U1 in fluid_pipe_neighbours(G)), "one sleeve alone joins no storeys")
	vr_up(new /obj/structure/floor_sleeve(A), 1)
	vr_check((U1 in fluid_pipe_neighbours(G)) && (G in fluid_pipe_neighbours(U1)), "a sleeve pair joins the factory pipes of two storeys both ways")
	vr_check(!(U2 in fluid_pipe_neighbours(U1)), "the storey above stays apart without its own sleeve pair")
	vr_up(new /obj/structure/floor_sleeve(A), 2)
	vr_check((U2 in fluid_pipe_neighbours(U1)) && !(U2 in fluid_pipe_neighbours(G)), "a second pair carries the run one more storey, one storey at a time")
	qdel(S0)
	vr_check(!(U1 in fluid_pipe_neighbours(G)), "taking the lower sleeve away parts the ground and the first storey")
	S0 = new /obj/structure/floor_sleeve(A)

	// A tap upstairs takes from its own storey's network only.
	var/turf/C = get_step(B, EAST)
	vr_loft(C, 1)
	var/obj/structure/water_tap/TG = new /obj/structure/water_tap(C)
	var/obj/structure/water_tap/T1 = vr_up(new /obj/structure/water_tap(C), 1)
	var/list/obs = fluid_pipe_observe(U1B)
	vr_check((T1 in obs[4]) && !(TG in obs[4]), "an upstairs pipe serves the upstairs tap, not the one under it")
	obs = fluid_pipe_observe(GB)
	vr_check((TG in obs[4]) && !(T1 in obs[4]), "a ground pipe serves the ground tap, not the one over it")

	// A stone cistern takes water from a pumped network.
	var/obj/structure/reagent_dispensers/cistern/HC = new /obj/structure/reagent_dispensers/cistern(locate(3, 18, 1))
	vr_check(HC.fluid_demand_tier() && HC.fluid_demand("water") > 0 && !HC.fluid_demand("fuel"), "a stone cistern takes only water from the pipes")

	// Aqueduct water: storeys stay apart; it falls through a pair and rises only to its head.
	var/turf/W0 = locate(12, 15, 1)
	new /turf/floor/beach/water(locate(10, 15, 1))
	var/obj/structure/aqueduct_intake/I = new /obj/structure/aqueduct_intake(locate(11, 15, 1))
	var/obj/structure/aqueduct/pipe/P0 = new /obj/structure/aqueduct/pipe(W0)
	vr_loft(W0, 1)
	var/obj/structure/aqueduct/pipe/P1 = vr_up(new /obj/structure/aqueduct/pipe(W0), 1)
	var/turf/W1 = get_step(W0, EAST)
	vr_loft(W1, 1)
	var/obj/structure/aqueduct/pipe/P1E = vr_up(new /obj/structure/aqueduct/pipe(W1), 1)
	var/list/reached = aqueduct_walk(I)
	vr_check(reached[P0] && !reached[P1] && !reached[P1E], "an intake's water stays on the ground without sleeves")
	vr_check(aqueduct_piece_at(W0) == P0 && aqueduct_piece_at(W0, null, 1) == P1, "each storey of a tile has its own water pipe")
	new /obj/structure/floor_sleeve(W0)
	vr_up(new /obj/structure/floor_sleeve(W0), 1)
	reached = aqueduct_walk(I)
	vr_check(!reached[P1], "water from a low intake does not rise to a storey higher than it stands")
	var/list/high = aqueduct_walk_from(I, terrain_height_at(W0) + STOREY_HEIGHT_LEVELS * 2, FALSE)
	vr_check(high[P1] && high[P1E], "water standing high enough rises through the pair and runs along the storey")

	// A header cistern upstairs feeds the storey's pipes and the floor below.
	var/turf/H = locate(20, 15, 1)
	var/turf/H1 = get_step(H, EAST)
	var/turf/H2 = get_step(H1, EAST)
	vr_loft(H, 1)
	vr_loft(H1, 1)
	var/obj/structure/reagent_dispensers/cistern/HDR = vr_up(new /obj/structure/reagent_dispensers/cistern(H), 1)
	HDR.reagents.add_reagent("water", 1000)
	var/obj/structure/aqueduct/pipe/HP1 = vr_up(new /obj/structure/aqueduct/pipe(H1), 1)
	var/obj/structure/aqueduct/pipe/HP0 = new /obj/structure/aqueduct/pipe(H1)
	var/obj/structure/sink/aqueduct_fountain/F0 = new /obj/structure/sink/aqueduct_fountain(H2)
	vr_check(HDR in aqueduct_header_cisterns(), "a cistern holding water up on a storey is a header cistern")
	new /obj/structure/floor_sleeve(H1)
	vr_up(new /obj/structure/floor_sleeve(H1), 1)
	aqueduct_flow_all()
	vr_check(HP1.wet && HP0.wet, "the header cistern's water runs along its storey and down the sleeves")
	vr_check(F0.volume > 0 && HDR.reagents.get_reagent_amount("water") < 1000, "the fountain below fills, paid for from the cistern")
	vr_loft(locate(21, 14, 1), 1)
	var/obj/structure/sink/aqueduct_fountain/F1 = vr_up(new /obj/structure/sink/aqueduct_fountain(locate(21, 14, 1)), 1)
	var/obj/structure/floor_sleeve/HS0 = floor_sleeve_at(H1)
	qdel(HS0)
	var/ground_before = F0.volume
	aqueduct_flow_all()
	vr_check(F1.volume > 0, "a fountain on the storey fills from the storey's pipe")
	vr_check(HP1.wet && !HP0.wet && F0.volume == ground_before, "without the lower sleeve the ground pipe and its fountain get nothing from upstairs")
	HDR.reagents.clear_reagents()
	vr_check(!(HDR in aqueduct_header_cisterns()), "an empty cistern feeds nothing")

/proc/building_probe_never(obj/O)
	return FALSE

// Chases in a storey wall (storey_wall_services.dm).
/proc/vr_storey_wall_chases()
	var/turf/WT = locate(10, 2, 1)
	var/turf/ST = get_step(WT, SOUTH)
	var/turf/NT = get_step(WT, NORTH)
	var/obj/structure/loft/wall/built/W = new /obj/structure/loft/wall/built(WT)
	W.storey = 1
	var/obj/structure/loft/floor_s = vr_loft(ST, 1)
	vr_loft(NT, 1)
	var/mob/living/human/H = new /mob/living/human(ST)
	H.a_intent = I_HELP
	var/obj/item/stack/cable_coil/coil = new /obj/item/stack/cable_coil(H)
	coil.amount = 10
	vr_check(W.storey_wall_takes_chase(), "a built storey wall takes a chase")
	vr_check(W.storey_wall_service_attack(coil, H) && !W.storey_wall_cable() && coil.amount == 10, "from the ground a coil on a storey wall only explains")
	H.loft_floor = floor_s
	vr_check(W.storey_wall_service_attack(coil, H) && !W.storey_wall_cable() && coil.amount == 10, "a coil on an unchased storey wall only explains")
	W.service_chase = TRUE
	var/obj/structure/cable/up_s = vr_up(new /obj/structure/cable(ST), 1)
	up_s.set_cable_shape(NORTH, SOUTH)
	var/obj/structure/cable/up_n = vr_up(new /obj/structure/cable(NT), 1)
	up_n.set_cable_shape(NORTH, SOUTH)
	var/obj/structure/cable/ground = new /obj/structure/cable(NT)
	ground.set_cable_shape(NORTH, SOUTH)
	W.storey_wall_service_attack(coil, H)
	var/obj/structure/cable/inside = W.storey_wall_cable()
	vr_check(inside && storey_of(inside) == 1 && coil.amount == 9, "a coil feeds one cable through the storey wall, on its storey")
	vr_check(inside && (up_s in inside.connections) && (up_n in inside.connections) && !(ground in inside.connections), "the cable in the storey wall joins the storey's cables on both sides, not the ground's")
	W.storey_wall_service_attack(coil, H)
	vr_check(coil.amount == 9, "only one cable fits in a storey wall's chase")
	var/obj/structure/aqueduct/pipe/P = vr_up(new /obj/structure/aqueduct/pipe(ST), 1)
	var/obj/structure/aqueduct/pipe/PN = vr_up(new /obj/structure/aqueduct/pipe(NT), 1)
	W.storey_wall_move_pipe(P, WT)
	vr_check(W.storey_wall_pipe() == P && storey_of(P) == 1, "the pipe slides into the storey wall and stays on its storey")
	vr_check(aqueduct_piece_at(NT, null, 1) == PN && aqueduct_piece_at(WT, null, 1) == P, "the pipe in the storey wall sits next to the storey's pipe beyond it")
	// A ground wall under it keeps to its own chase.
	var/obj/covers/wood_wall/GW = new /obj/covers/wood_wall(WT)
	GW.service_chase = TRUE
	vr_check(!GW.service_cable() && !GW.service_pipe(), "the ground wall's chase does not claim the storey's cable or pipe")
	qdel(GW)
	vr_check(!QDELETED(inside) && !QDELETED(P), "a ground wall breaking leaves the storey wall's runs alone")
	qdel(W)
	vr_check(QDELETED(inside) && QDELETED(P), "a storey wall coming down snaps its cable and bursts its pipe")
	vr_check(!QDELETED(up_s) && !QDELETED(up_n) && !QDELETED(ground) && !QDELETED(PN), "cables and pipes outside the storey wall survive")

/// The first item path whose tool flags include flag.
/proc/vr_tool_path(flag)
	for (var/path in typesof(/obj/item))
		var/obj/item/I = path
		if (initial(I.tool_flags) & flag)
			return path
	return null

// Fishing cables and pipes from the building plan (storey_plan_fish.dm).
/proc/vr_fish_runs()
	var/mob/living/human/F = new /mob/living/human(locate(8, 16, 1))
	F.a_intent = I_HELP
	var/obj/item/stack/cable_coil/coil = new /obj/item/stack/cable_coil(F)
	coil.amount = 10
	var/obj/covers/wood_wall/W = new /obj/covers/wood_wall(locate(6, 17, 1))
	vr_check(service_wall_at(locate(6, 17, 1), 0) == W && !service_wall_at(locate(7, 17, 1), 0), "a built wall is found for fishing, open floor is not")
	vr_check(findtext(storey_plan_wall_text(get_turf(W), 0), "No chase"), "the plan says the wall has no chase yet")
	vr_check(findtext(storey_fish_cable(F, W), "chisel"), "fishing without a chisel or pickaxe asks for one")
	vr_check(!W.service_chase && coil.amount == 10, "nothing changes when the tool is missing")
	var/chisel_path = vr_tool_path(TOOL_CHISEL)
	var/obj/item/chisel = new chisel_path(F)
	// A cable to the east points at the wall; an outlet stands on the west side facing it.
	var/obj/structure/cable/east = new /obj/structure/cable(locate(7, 17, 1))
	east.set_cable_shape(EAST, WEST)
	var/obj/structure/power_point/outlet/O = new /obj/structure/power_point/outlet(locate(5, 17, 1))
	O.dir = EAST
	var/answer = storey_fish_cable(F, W)
	var/obj/structure/cable/inside = W.service_cable()
	vr_check(W.service_chase, "fishing cut the chase with the chisel carried [answer]")
	vr_check(inside && (EAST in inside.cable_ends()) && (WEST in inside.cable_ends()), "the fished cable runs between the cable and the outlet")
	vr_check(inside && (east in inside.connections), "the fished cable joins the cable beside the wall")
	var/obj/structure/cable/lead = null
	for (var/obj/structure/cable/C in locate(5, 17, 1))
		lead = C
	vr_check(lead && (lead in inside.connections) && coil.amount == 8, "a lead is laid under the outlet from the same coil")
	vr_check(!O.anchored && findtext(answer, "wrench"), "an outlet is not fixed down without a wrench, and the answer says so")
	vr_check(findtext(storey_fish_cable(F, W), "already"), "a second cable does not fit the chase")
	// With a wrench the outlet is fixed down and joined.
	var/wrench_path = vr_tool_path(TOOL_WRENCH)
	var/obj/item/wrench = new wrench_path(F)
	var/obj/covers/wood_wall/W2 = new /obj/covers/wood_wall(locate(10, 17, 1))
	W2.service_chase = TRUE
	var/obj/structure/power_point/outlet/O2 = new /obj/structure/power_point/outlet(locate(10, 16, 1))
	O2.dir = NORTH
	answer = storey_fish_cable(F, W2)
	var/obj/structure/cable/inside2 = W2.service_cable()
	vr_check(inside2 && (SOUTH in inside2.cable_ends()) && O2.anchored && O2.in_service(), "with a wrench carried the outlet is fixed down and fed [answer]")
	// Too far, or another storey, is refused.
	var/obj/covers/wood_wall/far = new /obj/covers/wood_wall(locate(20, 17, 1))
	vr_check(findtext(storey_fish_cable(F, far), "too far") && !far.service_chase, "a wall beyond reach is refused")
	// A pipe beside a wall is worked into it.
	var/obj/covers/wood_wall/W3 = new /obj/covers/wood_wall(locate(8, 18, 1))
	var/obj/structure/aqueduct/pipe/P = new /obj/structure/aqueduct/pipe(locate(9, 18, 1))
	answer = storey_fish_pipe(F, W3)
	vr_check(W3.service_chase && W3.service_pipe() == P, "fishing a pipe cuts the chase and works the pipe beside it in [answer]")
	vr_check(storey_plan_service_key(get_turf(W3), 0) == "p", "the plan shows the pipe in the wall")
	vr_check(findtext(storey_plan_wall_text(get_turf(W3), 0), "in the chase"), "the plan says what runs in the chase")
	qdel(chisel)
	qdel(wrench)

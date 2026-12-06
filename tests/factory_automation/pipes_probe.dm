// Chemistry automation phase 1: pipe networks, pumps, holding tanks, water
// intakes and the phase 0 machines on pipes. Runs the production sources
// through the shared resource-extraction fixture with ordinary game startup
// disabled; network steps are called directly.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/pipe_probe/New()
	return
var/pipe_failures = 0
var/pipe_runtime_error = FALSE
/proc/pipe_check(condition, label)
	if (!condition)
		pipe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	pipe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/proc/pipe_floor(x, y)
	var/turf/T = locate(x, y, 1)
	return T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
/proc/pipe_power(obj/O, x, y)
	var/obj/structure/cable/C = new(locate(x, y, 1))
	var/obj/structure/engine/E = new(locate(x, y, 1))
	E.on = TRUE
	E.maxpower = 50
	E.connections = list(C)
	C.connections = list(O, E)
	O.powersource = C
	C.rebuild_supply()
	return list(C, E)
/proc/pipe_line(x1, x2, y)
	var/list/L = list()
	for (var/x in x1 to x2)
		L += new /obj/structure/fluid_pipe(locate(x, y, 1))
	return L
/proc/pipe_gas(obj/O)
	return round(O.reagents.get_reagent_amount("gasoline"), 0.01)
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		populate_material_list()
		build_research_tree()
		map = new /obj/map_metadata/pipe_probe
		map.ordinal_age = 8
		for (var/x in 1 to 20)
			for (var/y in 1 to 20)
				pipe_floor(x, y)
		pipe_check(!world.port, "fixture has no listening port")
		pipe_rebuild_cost_checks()
		pipe_stacked_valve_checks()
		pipe_capped_rebuild_checks()
		pipe_network_checks()
		pipe_wrench_checks()
		pipe_intake_checks()
		pipe_refinery_checks()
		pipe_save_checks()
		pipe_plumbing_checks()
		pipe_washing_machine_checks()
		pipe_habitat_checks()
		pipe_barrel_checks()
		pipe_catalog_checks()
	catch(var/exception/e)
		pipe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = pipe_failures, "runtime_error" = pipe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/obj/structure/fluid_pipe/cost_probe
	var/icon_updates = 0
	var/observations = 0

/obj/structure/fluid_pipe/cost_probe/update_icon()
	icon_updates++
	return ..()

/obj/structure/fluid_pipe/cost_probe/fluid_adjacent_turfs()
	observations++
	return ..()

/proc/pipe_rebuild_cost_checks()
	var/list/pipes = list()
	for (var/y in list(2, 11, 14, 17))
		for (var/x in 1 to 16)
			pipes += new /obj/structure/fluid_pipe/cost_probe(locate(x, y, 1))
	var/obj/structure/fluid_pipe/valve/V = new(locate(17, 2, 1))
	var/obj/structure/fluid_pipe/cost_probe/last = new(locate(18, 2, 1))
	pipes += last
	var/obj/structure/fluid_pipe/cost_probe/first = pipes[1]
	var/obj/structure/fluid_pipe/cost_probe/distant = pipes[17]
	var/obj/structure/fluid_tank/tank = new(locate(10, 12, 1))
	var/obj/structure/fluid_tank/left_tank = new(locate(7, 3, 1))
	var/obj/structure/fluid_tank/right_tank = new(locate(18, 3, 1))
	factory_fluids_step()
	var/datum/fluid_network/untouched = distant.network
	var/datum/fluid_network/original = first.network
	pipe_check(original == last.network && fluid_network_of(tank) == untouched, "cost control starts with two independent pipe runs")
	for (var/obj/structure/fluid_pipe/cost_probe/P in pipes)
		P.icon_updates = 0
		P.observations = 0

	for (var/i in 1 to 29)
		factory_fluids_step()
	var/before_audit = 0
	for (var/obj/structure/fluid_pipe/cost_probe/P in pipes)
		before_audit += P.observations
	pipe_check(!before_audit, "idle steps before the watchdog do not revisit healthy pipes")
	factory_fluids_step()
	var/audit = 0
	for (var/obj/structure/fluid_pipe/cost_probe/P in pipes)
		audit += P.observations
	pipe_check(audit > 0 && audit <= 32 && audit < pipes.len, "one watchdog step examines at most 32 of 65 measured pipes")
	for (var/i in 1 to 4)
		factory_fluids_step()
	var/redraws = 0
	var/watchdog_checks = 0
	for (var/obj/structure/fluid_pipe/cost_probe/P in pipes)
		redraws += P.icon_updates
		watchdog_checks += P.observations
		P.observations = 0
	pipe_check(first.network == original && distant.network == untouched && !redraws && watchdog_checks == pipes.len, "unchanged watchdog preserves network datums, observes all pipes once, and redraws none")

	V.attack_hand(null)
	factory_fluids_step()
	pipe_check(!V.open && first.network != last.network && !V.network && distant.network == untouched, "closing one valve updates its run without replacing the distant network")
	var/local_checks = 0
	var/local_redraws = 0
	for (var/obj/structure/fluid_pipe/cost_probe/P in pipes)
		local_checks += P.observations
		local_redraws += P.icon_updates
	pipe_check(local_checks == 17 && local_redraws == 17 && !distant.icon_updates, "a valve edit observes and redraws only 17 affected pipes, not all 65")
	V.attack_hand(null)
	factory_fluids_step()
	pipe_check(V.open && first.network == last.network && distant.network == untouched, "opening the valve rejoins runs without replacing the distant run")
	var/list/observation = first.fluid_observation
	var/list/neighbours = observation[3]
	var/datum/weakref/watched_tile = observation[1]
	var/datum/weakref/watched_neighbour = neighbours[1]
	pipe_check(istype(watched_tile) && watched_tile.resolve() == first.loc && istype(watched_neighbour) && watched_neighbour.resolve() == pipes[2], "audit snapshots hold only weak handles to turfs and neighboring pipes")
	var/datum/fluid_network/scoped = first.network
	fluid_rebuild_networks()
	pipe_check(scoped.members.len == 2 && scoped.members[1] == first.network.members[1] && scoped.members[2] == first.network.members[2], "merging runs locally preserves the full rebuild's machine flow order")

	// Deliberately bypass movement hooks, as raw location edits can do.
	tank.loc = locate(10, 15, 1)
	pipe_check(!fluid_networks_dirty, "raw member relocation was not already reported by a gameplay hook")
	for (var/i in 1 to 35)
		factory_fluids_step()
	var/obj/structure/fluid_pipe/next_run = pipes[33]
	pipe_check(fluid_network_of(tank) == next_run.network && !(tank in distant.network.members), "watchdog repairs unreported member movement between runs")
	last.loc = locate(17, 9, 1)
	for (var/i in 1 to 35)
		factory_fluids_step()
	pipe_check(last.network && last.network != first.network && last.network.pipes.len == 1, "watchdog repairs unreported pipe movement between tiles")
	untouched = distant.network
	V.attack_hand(null)
	var/obj/structure/fluid_tank/new_tank = new(locate(8, 12, 1))
	factory_fluids_step()
	pipe_check(!V.open && distant.network != untouched && fluid_network_of(new_tank) == distant.network, "a second unscoped edit supersedes the valve-only rebuild")
	pipe_check(V.persistence_runtime_var("fluid_observation"), "pipe topology observations are not serialized")
	for (var/obj/O in pipes + list(V, tank, new_tank, left_tank, right_tank))
		qdel(O)
	fluid_mark_dirty()

// Same-turf pipes are not neighbors, but fitted barrels use the first open
// pipe on their fitting turf. Closing that pipe must wake the alternate run.
/proc/pipe_stacked_valve_checks()
	var/turf/where = locate(18, 19, 1)
	var/obj/structure/fluid_pipe/valve/V = new(where)
	var/obj/structure/fluid_pipe/P = new(where)
	var/obj/item/weapon/reagent_containers/glass/barrel/modern/B = new(where)
	B.pipe_connected = TRUE
	B.pipe_fitting_direction = 0
	factory_fluids_step()
	pipe_check(V.network != P.network && fluid_network_of(B) == V.network && !(B in P.network.members), "the first open pipe takes a shared-tile fitting without connecting the two runs")
	V.attack_hand(null)
	factory_fluids_step()
	pipe_check(!V.network && fluid_network_of(B) == P.network, "closing a valve lets the alternate same-tile pipe take the fitting")
	V.attack_hand(null)
	factory_fluids_step()
	pipe_check(V.network != P.network && fluid_network_of(B) == V.network && !(B in P.network.members), "reopening the first pipe returns the same-tile fitting to it")
	qdel(B)
	qdel(V)
	qdel(P)
	fluid_mark_dirty()

// Larger than the original traversal limit, so the normal capped rebuild
// must remain authoritative rather than treating a cap boundary as a new run.
/proc/pipe_capped_rebuild_checks()
	var/list/pipes = list()
	for (var/y in 1 to 16)
		for (var/x in 1 to 38)
			pipes += new /obj/structure/fluid_pipe(locate(x, y, 1))
	var/obj/structure/fluid_pipe/valve/V = new(locate(39, 1, 1))
	var/obj/structure/fluid_pipe/distant = new(locate(39, 20, 1))
	factory_fluids_step()
	var/datum/fluid_network/untouched = distant.network
	V.attack_hand(null)
	factory_fluids_step()
	var/max_run = 0
	for (var/datum/fluid_network/N in fluid_networks)
		max_run = max(max_run, N.pipes.len)
	pipe_check(max_run == 600 && distant.network != untouched && !V.network, "an oversized valve-connected run falls back without changing the original 600-pipe limit")
	for (var/obj/O in pipes + list(V, distant))
		qdel(O)
	fluid_mark_dirty()

// Station (source) -> pipes -> holding tank (buffer) and engine (sink).
/proc/pipe_network_checks()
	var/list/pipes = pipe_line(3, 8, 2)
	var/obj/structure/reagent_dispensers/largebarrel/factory_station/S = new(locate(2, 2, 1))
	S.anchored = TRUE
	S.reagents.add_reagent("gasoline", 100)
	var/obj/structure/fluid_tank/T = new(locate(5, 3, 1))
	var/obj/structure/engine/internal/gasoline/E = new(locate(9, 2, 1))
	E.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = new(locate(10, 2, 1))
	E.fueltank = tank
	var/obj/structure/fluid_pump/P = new(locate(6, 1, 1))
	factory_fluids_step()
	var/datum/fluid_network/N = fluid_network_of(S)
	pipe_check(N && N.pipes.len == 6 && (T in N.members) && (E in N.members) && (P in N.members), "pipes join into one network with the station, tank, engine and pump")
	var/obj/structure/fluid_pipe/first = pipes[1]
	var/obj/structure/fluid_pipe/middle = pipes[3]
	pipe_check(first.icon_state == "intact" && first.dir == EAST && middle.icon_state == "manifold" && middle.dir == SOUTH, "pipes draw straight runs and a junction toward the tank")
	pipe_check(!N.last_moved && pipe_gas(S) == 100, "a network without a running pump moves nothing")
	var/list/power = pipe_power(P, 6, 1)
	P.on = TRUE
	N.idle_steps = 0
	factory_fluids_step()
	var/obj/structure/cable/C = power[1]
	pipe_check(P.powered && C.power_consumers[P] == P.powerneeded, "a switched-on cabled pump draws its power")
	pipe_check(pipe_gas(tank) == 20 && pipe_gas(S) == 80 && !T.reagents.total_volume, "a powered pump moves twenty units a step, sinks first")
	tank.reagents.add_reagent("gasoline", 230)
	factory_fluids_step()
	pipe_check(pipe_gas(T) == 20 && pipe_gas(S) == 60, "with the engine's tank full, the holding tank fills from the source")
	T.reagents.del_reagent("gasoline")
	T.filter_reagent = "water"
	factory_fluids_step()
	pipe_check(!T.reagents.total_volume && pipe_gas(S) == 60 && N.idle_steps == 1, "a tank filtered to another reagent takes nothing and the network goes idle")
	T.filter_reagent = null
	var/waited = 0
	while (!T.reagents.total_volume && waited < 10)
		waited++
		factory_fluids_step()
	pipe_check(waited == 5 && pipe_gas(T) == 20, "an idle network looks again within five steps")
	tank.reagents.remove_reagent("gasoline", 100)
	T.reagents.add_reagent("gasoline", 100)
	S.reagents.clear_reagents()
	N.idle_steps = 0
	factory_fluids_step()
	pipe_check(pipe_gas(tank) == 170 && pipe_gas(T) == 100, "a sink draws from a holding tank, and tanks never trade with each other")
	// A closed valve splits the line; the engine is then on its own network.
	var/obj/structure/fluid_pipe/old = pipes[5]
	var/turf/valve_turf = old.loc
	qdel(old)
	var/obj/structure/fluid_pipe/valve/V = new(valve_turf)
	V.open = FALSE
	fluid_mark_dirty()
	factory_fluids_step()
	pipe_check(fluid_network_of(S) != fluid_network_of(E) && !(E in fluid_network_of(S).members), "a closed valve splits the network")
	pipe_check(pipe_gas(tank) == 170, "the engine beyond a closed valve gets nothing")
	V.open = TRUE
	fluid_mark_dirty()
	factory_fluids_step()
	pipe_check(fluid_network_of(S) == fluid_network_of(E) && pipe_gas(tank) == 190, "an open valve rejoins the network")
	// Filling station as a sink.
	S.station_fill = TRUE
	tank.reagents.add_reagent("gasoline", 100)
	fluid_mark_dirty()
	factory_fluids_step()
	pipe_check(pipe_gas(S) == 20, "a filling barrel station draws from the network")
	P.on = FALSE
	factory_fluids_step()
	pipe_check(!P.powered && !(P in C.power_consumers), "a switched-off pump releases its power")
	for (var/obj/O in pipes + list(S, T, E, tank, P, V) + power)
		if (!QDELETED(O))
			qdel(O)
	fluid_mark_dirty()

// Pipes and fluid machines can be unwrenched; while unfastened they join no
// network and supply or take nothing.
/proc/pipe_wrench_checks()
	var/list/fixed = list()
	for (var/path in list(/obj/structure/fluid_pipe, /obj/structure/fluid_pipe/valve, /obj/structure/fluid_pump, /obj/structure/fluid_tank, /obj/structure/fluid_intake, /obj/structure/fluid_vessel, /obj/structure/fluid_bottler, /obj/structure/fluid_tablet_press, /obj/structure/fluid_meter))
		var/obj/structure/S = path
		if (initial(S.not_movable))
			fixed += "[path]"
	pipe_check(!fixed.len, "pipes and fluid machines can be unwrenched[fixed.len ? " (fixed: [english_list(fixed)])" : ""]")
	var/list/pipes = pipe_line(3, 5, 18)
	var/obj/structure/fluid_tank/T = new(locate(4, 19, 1))
	factory_fluids_step()
	var/obj/structure/fluid_pipe/end = pipes[3]
	var/datum/fluid_network/N = end.network
	pipe_check(N && N.pipes.len == 3 && (T in N.members), "a fastened tank joins its pipe run")
	T.anchored = FALSE
	T.anchor_changed()
	end.anchored = FALSE
	end.anchor_changed()
	pipe_check(fluid_networks_dirty && !T.fluid_supply_tier() && !T.fluid_demand_tier() && !end.fluid_open(), "unfastening asks for a rebuild and leaves the tank and pipe without a role")
	factory_fluids_step()
	N = fluid_network_of(T)
	var/obj/structure/fluid_pipe/first = pipes[1]
	pipe_check(!N && !end.network && first.network && first.network.pipes.len == 2, "an unfastened tank and pipe leave the network")
	T.anchored = TRUE
	T.anchor_changed()
	end.anchored = TRUE
	end.anchor_changed()
	factory_fluids_step()
	pipe_check(end.network && end.network.pipes.len == 3 && (T in end.network.members), "fastening them again rejoins the network")
	for (var/obj/O in pipes + list(T))
		qdel(O)
	fluid_mark_dirty()

/proc/pipe_intake_checks()
	var/turf/water = locate(12, 5, 1)
	water.ChangeTurf(/turf/floor/beach/water/swamp, FALSE, FALSE)
	var/obj/structure/fluid_intake/I = new(locate(12, 6, 1))
	var/obj/structure/fluid_pipe/pipe = new(locate(13, 6, 1))
	var/obj/structure/fluid_tank/T = new(locate(14, 6, 1))
	var/obj/structure/fluid_tank/T2 = new(locate(13, 5, 1))
	var/obj/structure/fluid_pump/P = new(locate(13, 7, 1))
	var/list/power = pipe_power(P, 13, 8)
	P.on = TRUE
	factory_fluids_step()
	var/turf/floor/beach/water/W = water
	var/sick = 10 * W.sickness * 0.05
	var/total = T.reagents.total_volume + T2.reagents.total_volume
	var/water_in = T.reagents.get_reagent_amount("water") + T2.reagents.get_reagent_amount("water")
	pipe_check(abs(total - 10) < 0.01 && abs(water_in - (10 - sick)) < 0.01, "a water intake beside open water supplies what a person filling a container there would get, at most its rate per step even with two tanks demanding")
	var/obj/structure/fluid_intake/dry = new(locate(17, 6, 1))
	pipe_check(!dry.water_turf() && !dry.fluid_supply_holder().total_volume, "an intake away from water supplies nothing")
	for (var/obj/O in list(I, pipe, T, T2, P, dry) + power)
		qdel(O)
	fluid_mark_dirty()

// Oil well (source) -> refinery feed (sink); refinery output -> filtered tank.
/proc/pipe_refinery_checks()
	new /obj/structure/oil_spring(locate(2, 12, 1))
	var/obj/structure/oilwell/W = new(locate(2, 12, 1))
	var/obj/item/weapon/reagent_containers/glass/barrel/head = new(locate(1, 12, 1))
	head.reagents.add_reagent("petroleum", 100)
	W.factory_insert(head)
	var/list/pipes = pipe_line(3, 5, 12)
	var/obj/structure/refinery/R = new(locate(6, 12, 1))
	var/obj/item/weapon/reagent_containers/glass/barrel/out = new(locate(7, 13, 1))
	R.factory_insert(out)
	var/obj/structure/fluid_tank/T = new(locate(4, 13, 1))
	T.filter_reagent = "gasoline"
	var/obj/structure/fluid_pump/P = new(locate(4, 11, 1))
	var/list/power = pipe_power(P, 4, 10)
	P.on = TRUE
	factory_fluids_step()
	pipe_check(R.volume == 20 && head.reagents.get_reagent_amount("petroleum") == 80, "a refinery draws petroleum from an oil well's barrel through pipes")
	R.volume = 300
	out.reagents.add_reagent("gasoline", 50)
	factory_fluids_step()
	pipe_check(pipe_gas(T) == 20 && pipe_gas(out) == 30 && head.reagents.get_reagent_amount("petroleum") == 80, "a full refinery's output barrel feeds a gasoline tank and petroleum stays in the well")
	for (var/obj/O in pipes + list(W, R, T, P, out) + power)
		if (!QDELETED(O))
			qdel(O)
	fluid_mark_dirty()

/proc/pipe_save_checks()
	var/obj/structure/fluid_pipe/P = new(locate(15, 15, 1))
	var/obj/structure/fluid_pipe/valve/V = new(locate(16, 15, 1))
	V.open = FALSE
	var/obj/structure/fluid_pump/pump = new(locate(15, 16, 1))
	pump.on = TRUE
	pump.powered = TRUE
	var/obj/structure/fluid_tank/T = new(locate(15, 14, 1))
	T.filter_reagent = "water"
	factory_fluids_step()
	pipe_check(P.network && P.persistence_runtime_var("network") && !("network" in P.get_saved_vars()), "a pipe's network is runtime-only")
	pipe_check(("open" in V.get_saved_vars()) && ("on" in pump.get_saved_vars()) && pump.persistence_runtime_var("powered") && ("filter_reagent" in T.get_saved_vars()), "valve, pump switch and tank filter are saved; pump power is not")
	fluid_networks_dirty = FALSE
	pump.after_load()
	pipe_check(!pump.powered && fluid_networks_dirty, "a reloaded pump starts unpowered and networks are rebuilt")
	fluid_networks_dirty = FALSE
	fluid_pipes -= P
	P.after_load()
	pipe_check((P in fluid_pipes) && fluid_networks_dirty, "a reloaded pipe rejoins the pipe list")
	pipe_check(T.flags & NOREACT, "holding tanks are inert")
	for (var/obj/O in list(P, V, pump, T))
		qdel(O)

// Observe the actual inherited activation path without a full player body.
/mob/living/pipe_shower_probe/New()
	return

/obj/structure/shower/piped/pipe_probe
	var/washes = 0
	var/water_at_wash
	wash(atom/movable/O)
		washes++
		water_at_wash = water_stored

// Holding tank (buffer) -> water tap and piped shower (sinks).
/proc/pipe_plumbing_checks()
	var/list/pipes = pipe_line(3, 6, 4)
	var/obj/structure/fluid_tank/T = new(locate(2, 4, 1))
	T.reagents.add_reagent("water", 45)
	T.reagents.add_reagent("cholera", 5)
	var/obj/structure/water_tap/tap = new(locate(4, 5, 1))
	var/obj/structure/shower/piped/pipe_probe/shower = new(locate(6, 5, 1))
	pipe_check(!tap.reagents.total_volume && !shower.water_stored, "a new tap and piped shower start dry")
	shower.attack_hand(null)
	pipe_check(!shower.on, "a dry piped shower will not turn on")
	var/obj/structure/fluid_pump/P = new(locate(5, 3, 1))
	var/list/power = pipe_power(P, 5, 2)
	P.on = TRUE
	for (var/i in 1 to 4)
		factory_fluids_step()
	pipe_check(tap.reagents.get_reagent_amount("water") == 45 && tap.reagents.get_reagent_amount("cholera") == 5, "a tap holds what the pipes bring it, sickness included")
	pipe_check(tap.inlet_dirs == SOUTH && tap.underlays.len == 1, "a tap draws the inlet from the pipe that joins it ([tap.inlet_dirs])")
	vc_render_block(1, 2, 7, 6, 1, "tap-inlet")
	pipe_check(tap.persistence_runtime_var("underlays") && tap.persistence_runtime_var("inlet_images"), "save excludes the tap's inlet drawing")
	T.reagents.add_reagent("water", 100)
	fluid_mark_dirty() // wake the idle network
	for (var/i in 1 to 6)
		factory_fluids_step()
	pipe_check(shower.water_stored > 0 && !shower.fluid_demand("cholera"), "a piped shower fills with water and refuses anything else")
	pipe_check(tap.reagents.total_volume + shower.water_stored + T.reagents.total_volume == 150, "plumbing moves water without making any")
	P.on = FALSE
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(4, 6, 1))
	var/before = tap.reagents.total_volume
	tap.reagents.trans_to_obj(B, 10)
	pipe_check(B.reagents.total_volume == 10 && tap.reagents.total_volume == before - 10, "filling a container at a tap empties the tap by as much")
	var/obj/structure/fluid_pipe/tap_feed = pipes[2]
	tap_feed.anchored = FALSE
	tap_feed.anchor_changed()
	factory_fluids_step()
	pipe_check(!tap.inlet_dirs && !tap.underlays.len, "unfastening the pipe removes the tap's inlet")
	vc_render_block(1, 2, 7, 6, 1, "tap-inlet-unfastened")
	tap_feed.Move(locate(4, 3, 1))
	tap_feed.anchored = TRUE
	tap_feed.anchor_changed()
	factory_fluids_step()
	pipe_check(!tap.inlet_dirs, "a pipe fastened away from the tap gives it no inlet")
	tap_feed.Move(locate(4, 4, 1))
	factory_fluids_step()
	pipe_check(tap.inlet_dirs == SOUTH && tap.underlays.len == 1, "relaying the pipe restores the inlet")
	var/mob/living/pipe_shower_probe/occupant = new(shower.loc)
	shower.water_stored = 5
	shower.attack_hand(occupant)
	pipe_check(shower.on && !shower.water_stored && shower.washes == 1 && !shower.water_at_wash, "the activation wash happens only after paying its five units")
	shower.attack_hand(occupant)
	pipe_check(!shower.on && !shower.water_stored && shower.washes == 1, "switching off uses none of the supply and does not wash")
	shower.attack_hand(occupant)
	pipe_check(!shower.on && !shower.water_stored && shower.washes == 1, "cycling a dry shower cannot trigger a wash")
	occupant.loc = null
	shower.water_stored = 7
	shower.on = TRUE
	shower.process()
	pipe_check(shower.on && shower.water_stored == 2, "a running piped shower uses its water")
	shower.process()
	pipe_check(!shower.on && shower.water_stored == 2, "a piped shower turns itself off when its water runs out")
	pipe_check(tap.flags & NOREACT, "taps are inert")
	for (var/obj/O in pipes + list(T, tap, shower, P, B) + power)
		if (!QDELETED(O))
			qdel(O)
	fluid_mark_dirty()

// A washing machine receives a cycle's water from a connected pipe network.
/proc/pipe_washing_machine_checks()
	var/obj/machinery/washing_machine/mapped = new(locate(6, 12, 1))
	pipe_check(mapped.reserve_wash_water() && !mapped.fluid_demand_tier(), "a mapped washing machine keeps its own supply and stays off pipe networks")
	qdel(mapped)
	var/obj/machinery/washing_machine/piped/W = new(locate(4, 12, 1))
	pipe_check(!W.reserve_wash_water() && !W.water_stored, "a disconnected washing machine cannot reserve water")
	var/list/pipes = pipe_line(3, 5, 11)
	var/obj/structure/fluid_tank/T = new(locate(2, 11, 1))
	var/obj/structure/fluid_pump/P = new(locate(5, 10, 1))
	var/list/power = pipe_power(P, 5, 9)
	T.reagents.add_reagent("water", 40)
	T.reagents.add_reagent("cholera", 10)
	factory_fluids_step()
	pipe_check(!W.reserve_wash_water() && !W.water_stored, "an unpowered pipe network supplies no wash water")
	P.on = TRUE
	for (var/i in 1 to 6)
		factory_fluids_step()
	pipe_check(W.water_stored == 20 && !W.fluid_demand("cholera"), "a powered network supplies only water up to one wash")
	pipe_check(W.reserve_wash_water() && !W.water_stored && !W.reserve_wash_water(), "a wash consumes one full supply only once")
	W.water_stored = 20
	for (var/obj/O in pipes)
		qdel(O)
	pipe_check(!W.reserve_wash_water() && W.water_stored == 20, "disconnecting the pipe prevents a wash even with stored water")
	for (var/obj/O in list(W, T, P) + power)
		if (!QDELETED(O))
			qdel(O)
	fluid_mark_dirty()

// Water recycler (source) -> electrolyser (sink), as between two habitat modules.
/proc/pipe_habitat_checks()
	var/list/pipes = pipe_line(3, 6, 8)
	var/obj/structure/life_support/water_recycler/R = new(locate(2, 8, 1))
	R.water = 50
	var/obj/structure/life_support/electrolyser/E = new(locate(7, 8, 1))
	E.water = E.water_max - 5
	var/obj/structure/fluid_pump/P = new(locate(5, 9, 1))
	var/list/power = pipe_power(P, 5, 10)
	P.on = TRUE
	factory_fluids_step()
	R.pipe_settle()
	pipe_check(E.water == E.water_max && R.water == 45, "an electrolyser takes only what it has room for from a recycler through pipes")
	E.water = 0
	factory_fluids_step()
	R.pipe_settle()
	pipe_check(E.water == 20 && R.water == 25, "a recycler's water feeds an electrolyser at the pump's rate")
	pipe_check(!E.fluid_demand("cholera") && !R.fluid_supplies("cholera"), "habitat machines pipe only water")
	pipe_check(R.persistence_runtime_var("pipe_out") && R.persistence_runtime_var("pipe_offered") && ("water" in R.get_saved_vars()), "the recycler saves its water, not its pipe holder")
	for (var/obj/O in pipes + list(R, E, P) + power)
		if (!QDELETED(O))
			qdel(O)
	fluid_mark_dirty()

// Wrenched steel barrel (source) -> water tap (sink).
/proc/pipe_barrel_checks()
	var/list/pipes = pipe_line(11, 14, 10)
	var/obj/item/weapon/reagent_containers/glass/barrel/modern/B = new(locate(10, 10, 1))
	B.reagents.add_reagent("water", 100)
	var/obj/structure/water_tap/tap = new(locate(12, 11, 1))
	var/obj/structure/fluid_pump/P = new(locate(13, 9, 1))
	var/list/power = pipe_power(P, 13, 8)
	P.on = TRUE
	factory_fluids_step()
	pipe_check(!(B in fluid_network_of(tap)?.members) && !tap.reagents.total_volume && B.reagents.total_volume == 100, "a steel barrel beside a pipe stays off the network until wrenched")
	var/obj/item/weapon/wrench/W = new(locate(18, 18, 1))
	var/obj/item/weapon/reagent_containers/glass/barrel/modern/far = new(locate(18, 10, 1))
	far.attackby(W, null)
	pipe_check(!far.pipe_connected, "a steel barrel away from pipes cannot be fitted")
	B.attackby(W, null)
	factory_fluids_step()
	var/datum/fluid_network/N = fluid_network_of(tap)
	pipe_check(B.pipe_connected && N && (B in N.members) && !B.fluid_demand_tier(), "a wrenched steel barrel joins the network as a source only")
	pipe_check(tap.reagents.get_reagent_amount("water") == 20 && B.reagents.total_volume == 80, "a fitted barrel feeds a tap at the pump's rate")
	var/obj/structure/fluid_pipe/first = pipes[1]
	pipe_check(WEST in first.joined_dirs(), "the pipe beside a fitted barrel draws a joint toward it")
	var/list/barrel_saved_vars = B.get_saved_vars()
	pipe_check(("pipe_connected" in barrel_saved_vars) && ("pipe_fitting_direction" in barrel_saved_vars), "the fitting and its direction are saved")
	B.forceMove(locate(10, 12, 1))
	pipe_check(!B.pipe_connected && isnull(B.pipe_fitting_direction) && fluid_networks_dirty, "moving a fitted barrel clears the fitting and its direction")
	factory_fluids_step()
	pipe_check(!(B in fluid_network_of(tap)?.members) && B.reagents.total_volume == 80, "a detached barrel leaves the network and keeps its water")
	B.forceMove(locate(10, 10, 1))
	B.attackby(W, null)
	B.attackby(W, null)
	pipe_check(!B.pipe_connected && isnull(B.pipe_fitting_direction), "a wrench clears the fitting and its direction")
	var/obj/item/weapon/reagent_containers/glass/barrel/wood = new(locate(15, 10, 1))
	wood.reagents.add_reagent("water", 50)
	fluid_mark_dirty()
	factory_fluids_step()
	pipe_check(wood.reagents.total_volume == 50 && !(wood in fluid_network_of(tap)?.members), "wood barrels do not join pipes")
	B.attackby(W, null)
	var/obj/structure/fluid_pipe/other = new(locate(9, 10, 1))
	fluid_rebuild_networks()
	pipe_check(first.network && other.network && first.network != other.network, "the pipes on opposite sides form separate networks")
	pipe_check((B in first.network?.members) && !(B in other.network?.members) && !(EAST in other.joined_dirs()), "a second pipe beside a fitted barrel gains neither a source nor a visible joint")
	first.anchored = FALSE
	fluid_rebuild_networks()
	pipe_check(!B.fluid_supply_tier() && !(B in other.network?.members), "unfastening the original pipe does not switch the barrel to another network")
	first.anchored = TRUE
	fluid_rebuild_networks()
	pipe_check(B in first.network?.members, "fastening the original pipe restores its barrel supply")
	qdel(first)
	fluid_rebuild_networks()
	pipe_check(!B.fluid_supply_tier() && !(B in other.network?.members), "removing the original pipe leaves the other network disconnected")
	B.attackby(W, null)
	B.attackby(W, null)
	fluid_rebuild_networks()
	pipe_check((B in other.network?.members) && (EAST in other.joined_dirs()), "wrenching the barrel onto the remaining pipe connects the new network")

	// Older saves have the Boolean only. A same-turf fitting stores zero.
	B.attackby(W, null)
	B.forceMove(other.loc)
	B.pipe_connected = TRUE
	B.after_load()
	fluid_rebuild_networks()
	pipe_check((B in other.network?.members) && B.pipe_fitting_direction == 0 && !isnull(B.pipe_fitting_direction), "a legacy barrel recovers and records a same-turf fitting")
	var/list/same_turf_saved_vars = B.get_saved_vars()
	pipe_check("pipe_fitting_direction" in same_turf_saved_vars, "numeric zero is saved, rather than treated as an unset legacy direction")

	var/obj/item/weapon/reagent_containers/glass/barrel/modern/restored = new(locate(10, 10, 1))
	restored.pipe_connected = TRUE
	restored.pipe_fitting_direction = EAST
	restored.after_load()
	fluid_rebuild_networks()
	pipe_check(restored.pipe_connected && restored.pipe_fitting_direction == EAST && !restored.fluid_supply_tier() && !(restored in other.network?.members), "a recorded east fitting stays dormant after load with only a west pipe present")
	var/obj/structure/fluid_pipe/restored_pipe = new(locate(11, 10, 1))
	fluid_rebuild_networks()
	pipe_check((restored in restored_pipe.network?.members) && (WEST in restored_pipe.joined_dirs()) && !(restored in other.network?.members), "an open pipe restored at the recorded fitting recovers membership and its joint")
	for (var/obj/O in pipes + list(B, far, wood, tap, P, W, other, restored, restored_pipe) + power)
		if (!QDELETED(O))
			qdel(O)
	fluid_mark_dirty()

/proc/pipe_catalog_checks()
	var/list/paths = list("/obj/structure/fluid_pipe", "/obj/structure/fluid_pipe/valve", "/obj/structure/fluid_pump", "/obj/structure/fluid_tank", "/obj/structure/fluid_intake")
	var/gated = 0
	for (var/path in paths)
		if (get_recipe_node_req(path) == "factories")
			gated++
	pipe_check(gated == 5, "pipes, valves, pumps, tanks and intakes unlock with Factories")
	pipe_check(get_recipe_node_req("/obj/structure/water_tap") == "factories" && get_recipe_node_req("/obj/structure/shower/piped") == "factories" && get_recipe_node_req("/obj/machinery/washing_machine/piped") == "factories", "taps, piped showers and piped washing machines unlock with Factories")
	var/list/states = icon_states('icons/obj/machines/pipes.dmi')
	pipe_check(("intact" in states) && ("manifold" in states) && ("compressor" in states) && ("inlet" in states) && ("air" in icon_states('icons/obj/barrel.dmi')), "the parts reuse existing sprites")
	var/list/found = list()
	for (var/line in splittext(file2text("config/crafting/material_recipes_global.txt"), "\n"))
		for (var/path in paths)
			if (findtext(line, "RECIPE: ") == 1 && findtext(line, ",[path],"))
				found |= path
	pipe_check(found.len == 5, "all five parts have global recipes")

#include "../visible_connections/render.dm"

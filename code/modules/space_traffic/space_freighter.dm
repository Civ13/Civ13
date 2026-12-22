// ============================================================
// The uncrewed space freighter
// ------------------------------------------------------------
// A freighter that flies herself in to a docking port, unloads and leaves by
// the way she came (dock_autopilot.dm). She comes out of open space at the
// end of the port's centre line, or, where the station leaves no room
// straight out, along its side.
//
// Two things send one:
// - in orbit, cargo that arrives for a station with a docking port on its
//   main deck (orbit_freight.dm): the crate rides in her hold and goes in
//   through the port's hatch;
// - on a round map's station, the freighter the cargo desk calls
//   (station_cargo.dm).
//
// Neither depends on her. Cargo that finds no free port, or nobody near to
// see her, arrives as it did before. So does the cargo of a freighter that
// is kept out for FREIGHTER_PATIENCE, that is deleted, or that was in flight
// when the world was saved. She waits for people in her way and never hits
// them, and keeps out of the station shuttle's lane.
//
// She is one object, FREIGHTER_LONG tiles by FREIGHTER_WIDE, standing on her
// south-west tile. bound_width and bound_height make the rest of her solid.
//
// Cost: one timer while she flies. She exists for about two minutes.
// ============================================================

#define FREIGHTER_LONG 5
#define FREIGHTER_WIDE 3
#define FREIGHTER_RUN 26 // tiles out she comes into sight
#define FREIGHTER_SHORT_RUN 12 // a centre line shorter than this is too short to come in along
#define FREIGHTER_STAY (20 SECONDS) // docked
#define FREIGHTER_UNLOAD (3 SECONDS) // from the latch to the cargo going in
#define FREIGHTER_AGAIN (10 SECONDS) // after breaking off
#define FREIGHTER_TRIES 3
#define FREIGHTER_PATIENCE (4 MINUTES) // from coming into sight to giving up on the port
#define FREIGHTER_WAITS 15 // looks at a blocked way out before she goes anyway
#define FREIGHTER_SEEN_FROM 40 // tiles from a port at which somebody sees her come

/// Returns the static list of every freighter in flight or docked.
/proc/space_freighters()
	var/static/list/freighters = null
	if (!freighters)
		freighters = list()
	return freighters

/// Returns the freighter docked at port P, or null.
/proc/space_freighter_at(obj/structure/docking_port/P)
	for (var/obj/structure/space_freighter/F in space_freighters())
		if (!QDELETED(F) && F.docked_at && F.docked_at.resolve() == P)
			return F
	return null

/// Returns the freighter whose hull covers tile T, other than except, or null.
/proc/space_freighter_hull_at(turf/T, atom/except = null)
	if (!T)
		return null
	for (var/obj/structure/space_freighter/F in space_freighters())
		if (F != except && !QDELETED(F) && F.density && F.z == T.z && T.x >= F.x && T.y >= F.y && T.x < F.x + F.wide() && T.y < F.y + F.high())
			return F
	return null

/obj/structure/space_freighter
	name = "cargo freighter"
	desc = "A cargo freighter that flies herself, with nobody aboard. She has a pressurised hold with a docking ring in front, six containers strapped to an open truss, and two engines behind."
	icon = 'icons/obj/space_freighter.dmi'
	icon_state = "freighter"
	layer = 3.5
	dir = EAST
	bound_width = 160
	bound_height = 96
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = FALSE
	var/call_sign = "Freighter"
	var/party = null // whose cargo she flies
	var/tmp/datum/dock_autopilot/freighter/pilot
	var/tmp/datum/weakref/docked_at // the port she is latched to
	var/tmp/datum/callback/on_docked // called once, when she has docked and unloads
	var/tmp/tries = 0
	var/tmp/patience_timer
	var/tmp/freighter_step_at = -1000
	var/tmp/step_took = 10
	var/tmp/step_dir = 0
	var/tmp/puffing = FALSE

/obj/structure/space_freighter/New()
	..()
	var/list/all = space_freighters()
	all |= src

/obj/structure/space_freighter/Destroy()
	var/list/all = space_freighters()
	all -= src
	if (patience_timer)
		deltimer(patience_timer)
		patience_timer = null
	on_docked = null
	docked_at = null
	drop_cargo()
	QDEL_NULL(pilot)
	return ..()

// She was in flight when the world was saved: her cargo is delivered, and she goes.
/obj/structure/space_freighter/after_load()
	..()
	addtimer(CALLBACK(src, PROC_REF(gone)), 2 SECONDS)

/obj/structure/space_freighter/ex_act(severity)
	return

/obj/structure/space_freighter/attackby(obj/item/W, mob/user)
	return

/obj/structure/space_freighter/examine(mob/user, distance)
	. = ..()
	var/doing = traffic_doing()
	to_chat(user, SPAN_NOTICE("[call_sign] is stencilled on her hull.[docked_at ? " She is docked." : doing ? " She is [doing]." : ""]"))

/obj/structure/space_freighter/update_icon()
	overlays.Cut()
	overlays += "freighter_lights"
	if (puffing)
		overlays += "freighter_puff"

// ---------------------------------------------------------------- her hull

/// Returns how many tiles she covers from west to east.
/obj/structure/space_freighter/proc/wide()
	return (dir & (EAST | WEST)) ? FREIGHTER_LONG : FREIGHTER_WIDE

/// Returns how many tiles she covers from south to north.
/obj/structure/space_freighter/proc/high()
	return (dir & (EAST | WEST)) ? FREIGHTER_WIDE : FREIGHTER_LONG

/// Returns where her docking ring is from her south-west tile, as list(dx, dy).
/obj/structure/space_freighter/proc/hatch_offset()
	var/half = (FREIGHTER_WIDE - 1) / 2
	switch (dir)
		if (EAST)
			return list(FREIGHTER_LONG - 1, half)
		if (WEST)
			return list(0, half)
		if (NORTH)
			return list(half, FREIGHTER_LONG - 1)
	return list(half, 0)

/// Points her docking ring in direction nose and lays her out along it.
/obj/structure/space_freighter/proc/point(nose)
	set_dir(nose)
	bound_width = wide() * world.icon_size
	bound_height = high() * world.icon_size
	pixel_x = rest_x()
	pixel_y = rest_y()

// Her picture is square: it hangs over her long side by a tile each way.
/// Returns her pixel_x while she lies still.
/obj/structure/space_freighter/proc/rest_x()
	return round((bound_width - FREIGHTER_LONG * world.icon_size) / 2)

/// Returns her pixel_y while she lies still.
/obj/structure/space_freighter/proc/rest_y()
	return round((bound_height - FREIGHTER_LONG * world.icon_size) / 2)

/// Moves her one tile in direction way, drawn over delay deciseconds. Returns TRUE when she moved.
/obj/structure/space_freighter/proc/fly_tile(way, delay)
	var/dx = (way == EAST) - (way == WEST)
	var/dy = (way == NORTH) - (way == SOUTH)
	var/turf/T = locate(x + dx, y + dy, z)
	if (!T || !locate(x + dx + wide() - 1, y + dy + high() - 1, z))
		return FALSE
	forceMove(T)
	pixel_x = rest_x() - dx * world.icon_size
	pixel_y = rest_y() - dy * world.icon_size
	animate(src, pixel_x = rest_x(), pixel_y = rest_y(), time = delay)
	// Her thrusters fire when she sets off, turns aside or slows down.
	if (way != step_dir || delay != step_took || world.time > freighter_step_at + step_took + 5)
		puff()
	freighter_step_at = world.time
	step_took = delay
	step_dir = way
	return TRUE

/// Shows her thrusters firing for a moment.
/obj/structure/space_freighter/proc/puff()
	if (puffing)
		return
	puffing = TRUE
	update_icon()
	addtimer(CALLBACK(src, PROC_REF(puffed)), 6)

/// Ends the picture of her thrusters.
/obj/structure/space_freighter/proc/puffed()
	puffing = FALSE
	update_icon()

// ---------------------------------------------------------------- her flight

/// Brings a freighter in to docking port P. docked is called once when she unloads, and never when she cannot dock. Returns her, or null when the port is taken.
/proc/space_freighter_send(obj/structure/docking_port/P, call_sign, party = null, datum/callback/docked = null)
	var/turf/mate = P ? P.approach_mate() : null
	if (!mate || P.approach_busy())
		return null
	var/obj/structure/space_freighter/F = new(mate)
	F.call_sign = call_sign
	F.party = party
	F.on_docked = docked
	// Unseen until she knows where she comes from.
	F.density = FALSE
	F.alpha = 0
	F.mouse_opacity = 0
	F.point(turn(P.approach_way(), 180))
	if (P.storey_fitting)
		F.storey_fitting_put(P.storey_fitting)
	F.pilot = new(F)
	F.patience_timer = addtimer(CALLBACK(F, TYPE_PROC_REF(/obj/structure/space_freighter, turn_back)), FREIGHTER_PATIENCE, TIMER_STOPPABLE)
	F.come_in(P)
	return F

/// Finds where she comes into sight, puts her there and has her fly in to port P.
/obj/structure/space_freighter/proc/come_in(obj/structure/docking_port/P)
	set waitfor = FALSE
	var/list/at = pilot.entry_spot(P)
	if (QDELETED(src))
		return
	if (!at)
		log_game("Space freighter: [call_sign] found no way in to port [P.approach_label()].")
		gone()
		return
	forceMove(locate(at[1], at[2], z))
	density = TRUE
	mouse_opacity = initial(mouse_opacity)
	update_icon()
	animate(src, alpha = 255, time = 1 SECOND)
	pilot.port_ref = WEAKREF(P)
	log_game("Space freighter: [call_sign] comes in from [x],[y],[z] to port [P.approach_label()].")
	if (pilot.fly_in(P))
		broke_off()

/// Called when her autopilot has latched her to port P.
/obj/structure/space_freighter/proc/docked(obj/structure/docking_port/P)
	docked_at = WEAKREF(P)
	step_dir = 0
	visible_message(SPAN_NOTICE("\The [src]'s docking ring closes on the port with a thud."))
	log_game("Space freighter: [call_sign] docked at port [P.approach_label()].")
	addtimer(CALLBACK(src, PROC_REF(unload)), FREIGHTER_UNLOAD)
	addtimer(CALLBACK(src, PROC_REF(set_out)), FREIGHTER_STAY)

/// Hands her cargo over at the port she is docked at.
/obj/structure/space_freighter/proc/unload()
	var/datum/callback/C = on_docked
	on_docked = null
	var/obj/structure/docking_port/P = docked_at ? docked_at.resolve() : null
	var/turf/inside = P ? P.approach_inside() : null
	if (inside && !P.storey_fitting)
		for (var/obj/structure/closet/crate/K in contents)
			K.forceMove(orbit_freight_beside(inside))
			K.visible_message(SPAN_NOTICE("\The [K] slides in through the hatch from the freighter."))
			log_game("Space freighter: [call_sign] unloaded \the [K] at [K.x],[K.y],[K.z].")
	if (C)
		C.Invoke()

/// Lets go of the port and flies back the way she came.
/obj/structure/space_freighter/proc/set_out()
	if (QDELETED(src))
		return
	var/obj/structure/docking_port/P = docked_at ? docked_at.resolve() : null
	docked_at = null
	if (!P || pilot.fly_out(P))
		gone()

/// Called when her autopilot has given up on this approach: she tries again, or turns back.
/obj/structure/space_freighter/proc/broke_off()
	if (++tries > FREIGHTER_TRIES)
		turn_back()
		return
	addtimer(CALLBACK(src, PROC_REF(try_again)), FREIGHTER_AGAIN)

/// Flies in to the same port again.
/obj/structure/space_freighter/proc/try_again()
	if (QDELETED(src) || docked_at || !pilot || pilot.running())
		return
	var/obj/structure/docking_port/P = pilot.port()
	if (!P || pilot.fly_in(P))
		broke_off()

/// Gives up on the port: her cargo is dropped off as if she had not come, and she leaves the way she came.
/obj/structure/space_freighter/proc/turn_back()
	if (QDELETED(src) || docked_at || !pilot || pilot.phase == "depart")
		return
	log_game("Space freighter: [call_sign] turned back at [x],[y],[z][pilot.reason ? " ([pilot.reason])" : ""].")
	on_docked = null
	drop_cargo()
	pilot.go_back()

/// Fades her out of sight and deletes her.
/obj/structure/space_freighter/proc/gone()
	if (QDELETED(src))
		return
	density = FALSE
	mouse_opacity = 0
	animate(src, alpha = 0, time = 1 SECOND)
	QDEL_IN(src, 1 SECOND)

/// Puts any crate still in her hold where cargo arrives without her (orbit_freight.dm).
/obj/structure/space_freighter/proc/drop_cargo()
	if (!length(contents))
		return
	var/turf/T = orbit_freight_arrival_turf(list("party" = party), TRUE) || get_turf(src)
	for (var/obj/structure/closet/crate/K in contents)
		if (!K.forceMove(T) && K.loc == src)
			K.loc = T
		K.visible_message(SPAN_NOTICE("A freight crate drops down on its parachute."))
		log_game("Space freighter: [call_sign] dropped \the [K] at [K.x],[K.y],[K.z].")

// ---------------------------------------------------------------- what radar and traffic control see

/obj/structure/space_freighter/dock_pilot()
	return pilot

/obj/structure/space_freighter/transponder()
	return src

/obj/structure/space_freighter/transponder_reply()
	var/list/v = traffic_velocity()
	return list("freighter", 0, abs(v[1]) + abs(v[2]))

/obj/structure/space_freighter/traffic_name(party = null)
	return (party && party == src.party) ? "[call_sign] (ours)" : call_sign

/obj/structure/space_freighter/traffic_side()
	return party

/obj/structure/space_freighter/traffic_flying()
	return isturf(loc) && density && !docked_at

/obj/structure/space_freighter/traffic_at()
	return list(x + (wide() - 1) / 2, y + (high() - 1) / 2)

/obj/structure/space_freighter/traffic_velocity()
	if (!step_dir || world.time > freighter_step_at + step_took + 2)
		return list(0, 0)
	var/speed = round(10 / step_took, 0.1)
	return list(((step_dir == EAST) - (step_dir == WEST)) * speed, ((step_dir == NORTH) - (step_dir == SOUTH)) * speed)

/obj/structure/space_freighter/traffic_reach()
	return FREIGHTER_LONG / 2

/obj/structure/space_freighter/traffic_heading()
	var/list/v = traffic_velocity()
	return (v[1] || v[2]) ? step_dir : 0

/obj/structure/space_freighter/traffic_plan()
	var/obj/structure/docking_port/P = (pilot && pilot.phase != "depart") ? pilot.port() : null
	return P ? "port [P.approach_label()]" : ""

/obj/structure/space_freighter/traffic_docked(obj/structure/docking_port/P)
	return P && docked_at && docked_at.resolve() == P

/obj/structure/space_freighter/traffic_doing()
	return docked_at ? "docked" : pilot ? pilot.doing() : ""

// She answers by herself: wilco, or unable when she cannot use the port.
/obj/structure/space_freighter/traffic_obey(id, detail)
	var/obj/structure/docking_port/P = isobj(detail) ? detail : null
	var/able = pilot && !docked_at && !(P && pilot.port_refusal(P))
	if (able)
		if (id == "leave")
			turn_back()
		else
			pilot.obey(id, P)
	var/obj/structure/control_tower/T = tower_from ? tower_from.resolve() : null
	if (T && traffic_call_stands())
		tower_answer = traffic_answers()[able ? "wilco" : "unable"]
		T.tower_hear(src, tower_answer)

// ---------------------------------------------------------------- her autopilot

/datum/dock_autopilot/freighter
	var/list/way_back = list() // the ways of the tiles back to where she came from, next at the end
	var/gone_out = 0 // tiles flown since she set out again
	var/list/keep_out // the station shuttle's lane as list(west, south, east, north), or null

/// Returns the freighter this autopilot flies.
/datum/dock_autopilot/freighter/proc/freighter()
	var/obj/structure/space_freighter/F = flown
	return istype(F) ? F : null

/datum/dock_autopilot/freighter/hatch_at()
	var/obj/structure/space_freighter/F = freighter()
	if (!F)
		return null
	var/list/O = F.hatch_offset()
	return list(F.x + O[1], F.y + O[2])

/datum/dock_autopilot/freighter/hull()
	. = list()
	var/obj/structure/space_freighter/F = freighter()
	if (!F)
		return
	var/list/O = F.hatch_offset()
	for (var/dx in 0 to F.wide() - 1)
		for (var/dy in 0 to F.high() - 1)
			. += list(list(dx - O[1], dy - O[2]))

// Before she is in sight she takes up no room.
/datum/dock_autopilot/freighter/own_tiles()
	return flown.density ? ..() : list()

// She is one storey high: what stands on the station's other decks is not in her way.
/datum/dock_autopilot/freighter/tile_blocked(turf/T)
	if (!T)
		return "the edge of the world"
	var/storey = flown.storey_fitting
	if (storey ? loft_at(T, storey) : (T.density || !istype(T, /turf/floor/space)))
		return "a hull in the way at [T.x],[T.y]"
	if (keep_out && T.x >= keep_out[1] && T.y >= keep_out[2] && T.x <= keep_out[3] && T.y <= keep_out[4])
		return "the station shuttle's lane"
	for (var/atom/movable/A in T) // any storey: the storey is checked below
		if (A == flown || isobserver(A) || (!A.density && !isliving(A)) || storey_of(A) != storey)
			continue
		return "[A.name] in the way at [T.x],[T.y]"
	return null

/datum/dock_autopilot/freighter/wide_counts(obj/structure/S)
	return orbit_world() || same_storey(S, flown)

/datum/dock_autopilot/freighter/flight_room()
	var/list/box = orbit_world() ? orbit_lot_box(orbit_lot_of(flown)) : null
	return box || ..()

// With no lit beacon at the port she comes in by eye, slowly.
/datum/dock_autopilot/freighter/tile_time(along)
	. = ..()
	var/obj/structure/docking_port/P = port()
	if (!P || !P.approach_beacon())
		. = max(., round(10 / DOCK_SPEED_NEAR))

/datum/dock_autopilot/freighter/velocity()
	return flown.traffic_velocity()

/datum/dock_autopilot/freighter/step_craft(dir, delay)
	var/obj/structure/space_freighter/F = freighter()
	if (!F.fly_tile(dir, delay))
		return "the edge of the world"
	if (phase != "depart")
		way_back += turn(dir, 180)
	return null

// She has one docking ring and never turns.
/datum/dock_autopilot/freighter/port_refusal(obj/structure/docking_port/P)
	. = ..()
	if (.)
		return
	if (turn(P.approach_way(), 180) != flown.dir)
		return "that port faces another way than she can dock"
	if (P.storey_fitting != flown.storey_fitting)
		return "that port is on another deck"
	return (orbit_world() ? orbit_attitude_docking_refusal(P.owner()) : null) // orbit_attitude.dm

/datum/dock_autopilot/freighter/fly_in(obj/structure/docking_port/P)
	keep_out = null
	if (!orbit_world())
		var/datum/station_shuttle/S = station_shuttle()
		keep_out = S ? S.lane_box() : null
	return ..()

/datum/dock_autopilot/freighter/docked(obj/structure/docking_port/P)
	var/obj/structure/space_freighter/F = freighter()
	F.docked(P)

/datum/dock_autopilot/freighter/broke_off()
	var/obj/structure/space_freighter/F = freighter()
	F.broke_off()

/datum/dock_autopilot/freighter/departed()
	var/obj/structure/space_freighter/F = freighter()
	F.gone()

// Where she comes into sight: the end of the clear centre line, or the
// farthest she can get from the port when the line is short.
/// Returns where her south-west tile is when she comes into sight on her way to port P, as list(x, y), or null.
/datum/dock_autopilot/freighter/proc/entry_spot(obj/structure/docking_port/P)
	var/obj/structure/space_freighter/F = freighter()
	var/turf/mate = P.approach_mate()
	var/way = P.approach_way()
	var/list/O = F.hatch_offset()
	F.forceMove(locate(max(1, mate.x - O[1]), max(1, mate.y - O[2]), mate.z))
	if (!orbit_world())
		var/datum/station_shuttle/S = station_shuttle()
		keep_out = S ? S.lane_box() : null
	read_grid(mate.x, mate.y)
	if (QDELETED(src) || !grid)
		return null
	var/list/tiles_of = hull()
	var/list/box = hull_box(tiles_of)
	var/run = clear_run(P, tiles_of, box, FREIGHTER_RUN)
	. = null
	if (run >= FREIGHTER_SHORT_RUN)
		. = list(mate.x + run * ((way == EAST) - (way == WEST)) - O[1], mate.y + run * ((way == NORTH) - (way == SOUTH)) - O[2])
	else if (run >= 0)
		var/list/far = farthest(mate.x, mate.y, tiles_of, box)
		if (far)
			. = list(far[1] - O[1], far[2] - O[2])
	grid = null
	grid_sum = null

/// Returns the place she can fly to that lies the most tiles of flight from x, y, up to FREIGHTER_RUN, as list(x, y) of her hatch.
/datum/dock_autopilot/freighter/proc/farthest(x, y, list/tiles_of, list/box)
	var/list/steps = list()
	steps.len = grid_w * grid_h
	var/first = (y - grid_y) * grid_w + (x - grid_x) + 1
	var/list/queue = list(first)
	steps[first] = 1
	var/head = 1
	while (head <= queue.len)
		var/cell = queue[head++]
		var/cx = (cell - 1) % grid_w + grid_x
		var/cy = round((cell - 1) / grid_w) + grid_y
		. = list(cx, cy)
		if (steps[cell] > FREIGHTER_RUN)
			return
		for (var/d in cardinal)
			var/nx = cx + (d == EAST) - (d == WEST)
			var/ny = cy + (d == NORTH) - (d == SOUTH)
			if (nx < grid_x || ny < grid_y || nx >= grid_x + grid_w || ny >= grid_y + grid_h)
				continue
			var/next = (ny - grid_y) * grid_w + (nx - grid_x) + 1
			if (steps[next] || !fits(nx, ny, tiles_of, box))
				continue
			steps[next] = steps[cell] + 1
			queue += next
	// She can get no farther than a few tiles: there is no way in from outside.
	var/reached = steps[queue[queue.len]]
	return reached > FREIGHTER_LONG ? . : null

/// Has her leave the way she came, from wherever she is.
/datum/dock_autopilot/freighter/proc/go_back()
	switch_off(reason)
	replans = 0
	gone_out = 0
	phase = "depart"
	next_turn(1)

/datum/dock_autopilot/freighter/fly_out(obj/structure/docking_port/P)
	gone_out = 0
	return ..()

/datum/dock_autopilot/freighter/turn_depart()
	if (!length(way_back))
		leave_corridor()
		return
	var/way = way_back[way_back.len]
	var/delay = tile_time(gone_out)
	if (blocked_ahead(way, 1) || step_craft(way, delay))
		if (++replans > FREIGHTER_WAITS)
			leave_corridor()
			return
		next_turn(2 SECONDS)
		return
	way_back.len--
	gone_out++
	next_turn(delay)

// ---------------------------------------------------------------- cargo to a station in orbit

/// Returns TRUE when somebody is near enough to tile T to see a freighter come in.
/proc/space_freighter_seen(turf/T)
	for (var/client/C in clients)
		var/turf/here = get_turf(C.mob)
		if (here && T && here.z == T.z && get_dist(here, T) <= FREIGHTER_SEEN_FROM)
			return TRUE
	return FALSE

// A port aboard a ship that lies off the station is not the station's: the
// crate would go to whoever flies her.
/// Returns the free docking port a freighter for party's station flies to: one with a lit beacon first, then the nearest to its hatch, or null.
/proc/space_freight_port(party)
	var/obj/structure/region_gate/station_hatch/hatch = orbit_station_hatch(party)
	var/best = null
	for (var/obj/structure/docking_port/P in orbit_docking_ports)
		if (QDELETED(P) || !isturf(P.loc) || P.storey_fitting || !P.approach_way() || orbit_station_party(P) != party || P.approach_busy() || spacecraft_carrying(P.loc))
			continue
		var/score = (hatch ? get_dist(P, hatch) : 0) + (P.approach_beacon() ? 0 : 1000)
		if (isnull(best) || score < best)
			best = score
			. = P

/// Puts crate C of party's freight id aboard a freighter bound for docking port P. Returns the freighter, or null when none can come.
/proc/space_freight_load(obj/structure/closet/crate/C, party, id, obj/structure/docking_port/P)
	if (!C || !P)
		return null
	var/number = copytext("[id]", -4)
	var/obj/structure/space_freighter/F = space_freighter_send(P, "Freighter [number]", party)
	if (!F)
		return null
	C.forceMove(F)
	return F

/// Has a freighter fly crate C in to a docking port of party's station when one is free and somebody is near to see her. Returns TRUE when it does.
/proc/space_freight_arrives(obj/structure/closet/crate/C, party, id)
	if (!orbit_world())
		return FALSE
	var/obj/structure/docking_port/P = space_freight_port(party)
	if (!P || !space_freighter_seen(get_turf(P)))
		return FALSE
	return space_freight_load(C, party, id, P) ? TRUE : FALSE

#undef FREIGHTER_LONG
#undef FREIGHTER_WIDE
#undef FREIGHTER_RUN
#undef FREIGHTER_SHORT_RUN
#undef FREIGHTER_STAY
#undef FREIGHTER_UNLOAD
#undef FREIGHTER_AGAIN
#undef FREIGHTER_TRIES
#undef FREIGHTER_PATIENCE
#undef FREIGHTER_WAITS
#undef FREIGHTER_SEEN_FROM

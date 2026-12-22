// ============================================================
// A spacecraft's docking autopilot
// ------------------------------------------------------------
// The docking autopilot (dock_autopilot.dm) for a ship with an orbital helm.
// From the docking view, the DOCK page, the TRAFFIC page or the helm's menu her
// pilot can have her:
//
// - dock at a port whose docking beacon is lit: she finds her way to its
//   corridor, flies in, slows down, and hard docks;
// - undock and fly out of the corridor (both hatches of the collar shut);
// - fly to a station on the chart and dock there: she undocks, clears the
//   port, crosses the chart on a course, and docks at the first lit port
//   that takes her.
//
// She burns her own propellant, a unit a tile, and moves as she does by hand.
// Any order at her helm or in her docking view, other than reading it or
// setting the pace, ends the autopilot at once. Nothing here is saved.
//
// Her thrusters have a pace the pilot sets by hand too: full (2 metres a
// second), slow (1) and creep (0.5), to keep the speed the corridor asks for.
// ============================================================

#define AUTODOCK_ARRIVAL_WAIT (3 SECONDS) // from arriving off a station to flying in

/obj/structure/chart_helm/orbit
	var/tmp/datum/dock_autopilot/ship/autodock
	var/tmp/thrust_pace = 1 // index into spacecraft_paces()
	var/tmp/thrust_tile_at = -1000 // when she last moved a tile on her thrusters
	var/tmp/tile_took = 0 // how long that tile takes, in deciseconds
	var/tmp/fly_to_dock = FALSE // she docks by herself when this passage ends

/// Returns the paces of a spacecraft's thrusters as list(name, metres a second).
/proc/spacecraft_paces()
	var/static/list/paces
	if (!paces)
		paces = list(list("full", DOCK_SPEED_FAR), list("slow", DOCK_SPEED_NEAR), list("creep", DOCK_SPEED_CONTACT))
	return paces

/// Returns the deciseconds one tile takes at the pace set at the helm.
/obj/structure/chart_helm/orbit/proc/thrust_delay()
	return round(10 / spacecraft_paces()[thrust_pace][2])

/// Sets the pace of the ship's thrusters to the next one down, or back to full.
/obj/structure/chart_helm/orbit/proc/next_pace()
	thrust_pace = thrust_pace % length(spacecraft_paces()) + 1

/// Returns the speed the ship moves at on her thrusters as list(east, north) in tiles a second.
/obj/structure/chart_helm/orbit/proc/thruster_velocity()
	var/speed = 0
	if (tile_took > 0 && world.time <= thrust_tile_at + tile_took + 1)
		speed = 10 / tile_took
	else if (thrust_left > 0)
		speed = 10 / thrust_delay()
	return list(((thrust_dir == EAST) - (thrust_dir == WEST)) * speed, ((thrust_dir == NORTH) - (thrust_dir == SOUTH)) * speed)

/obj/structure/chart_helm/orbit/dock_pilot()
	return autodock

/// Returns the ship's docking autopilot, making it the first time.
/obj/structure/chart_helm/orbit/proc/autodock_set()
	if (!autodock)
		autodock = new /datum/dock_autopilot/ship(src)
	return autodock

/// Returns TRUE while the ship flies herself in or out.
/obj/structure/chart_helm/orbit/proc/autodock_running()
	return autodock && autodock.running()

/// Ends the autopilot because the pilot gave an order by hand.
/obj/structure/chart_helm/orbit/proc/autodock_manual()
	fly_to_dock = FALSE
	if (autodock)
		autodock.hand_back()

/obj/structure/chart_helm/orbit/traffic_docked(obj/structure/docking_port/P)
	return P && (P in docked_ports())

/obj/structure/chart_helm/orbit/traffic_doing()
	return autodock ? autodock.doing() : ""

/obj/structure/chart_helm/orbit/traffic_obey(id, detail)
	if (autodock)
		autodock.obey(id, detail)

// ---------------------------------------------------------------- orders

/// Returns why the ship cannot dock at port P by herself, or null.
/obj/structure/chart_helm/orbit/proc/autodock_refusal(obj/structure/docking_port/P)
	if (!helm_craft())
		return fault
	if (in_lanes())
		return "she is out in the lanes: lay a course for a station first"
	. = docked_refusal()
	if (.)
		return
	var/datum/craft_body/turfs/spacecraft/B = ship.body
	. = B.ready_refusal()
	if (.)
		return
	if (thrust_left > 0)
		return "her thrusters are still firing"
	if (!P)
		return "there is no docking port near with a lit docking beacon"
	if (!P.approach_beacon())
		return "port [P.approach_label()] has no lit docking beacon to fly in on"
	if (!length(autodock_set().hatches_for(P)))
		return "she has no hatch that faces port [P.approach_label()] on its deck"
	. = autodock.port_refusal(P)

// The port chosen in the docking view comes first, then the one a controller
// of the station she lies off gave her, then the nearest that will have her. When every lit port
// refuses her, the nearest of those: autodock_refusal() then says why.
/// Returns the docking port the ship would fly herself in to, or null.
/obj/structure/chart_helm/orbit/proc/autodock_port(port_id = null)
	var/obj/structure/docking_port/given = port_id ? null : tower_given_port()
	if (given && space_same_station(given, src) && !given.approach_busy(src) && given.approach_beacon())
		return given
	var/datum/dock_autopilot/ship/A = autodock_set()
	var/obj/structure/docking_port/best = null
	var/obj/structure/docking_port/refused = null
	for (var/list/row in docking_ports_near()) // docking_view.dm: nearest first
		var/obj/structure/docking_port/P = row[5]
		if (port_id && row[1] == port_id)
			return P
		if (best || !P.approach_beacon() || !length(A.hatches_for(P)))
			continue
		if (!A.port_refusal(P))
			best = P
		else if (!refused)
			refused = P
	return best || refused

/// Has the ship fly in to a port and hard dock by herself. port_id is a port of the docking view, null for the best near. Returns why she cannot, or null.
/obj/structure/chart_helm/orbit/proc/autodock_in(mob/user, port_id = null)
	var/obj/structure/docking_port/P = autodock_port(port_id)
	. = autodock_refusal(P)
	if (.)
		return
	. = autodock.fly_in(P)
	if (!. && user)
		log_game("Autodock: [key_name(user)] sent the [ship.name] in to port [P.approach_label()] at [P.x],[P.y],[P.z].")

/// Has the ship undock and fly out of the corridor by herself. Returns why she cannot, or null.
/obj/structure/chart_helm/orbit/proc/autodock_out(mob/user)
	var/list/ports = docked_ports()
	if (!length(ports))
		return "she is not hard docked"
	. = autodock_set().fly_out(ports[1])
	if (!. && user)
		log_game("Autodock: [key_name(user)] had the [ship.name] undock and leave.")

// A place on the chart, by its token. She docks only where a lit port will
// have her; anywhere else she lies off as she does after any passage.
/// Has the ship fly to a place on the chart and dock there by herself. Returns why she cannot, or null.
/obj/structure/chart_helm/orbit/proc/autodock_passage(mob/user, datum/chart_token/place)
	if (!helm_token() || !place)
		return fault || "there is no such place"
	if (chart_distance(token.x, token.y, place.x, place.y) <= CHART_ARRIVE_RANGE && !in_lanes())
		return length(docked_ports()) ? "she is docked there" : autodock_in(user)
	if (length(docked_ports()))
		. = autodock_out(user)
		if (.)
			return
		autodock.bound_x = place.x
		autodock.bound_y = place.y
		autodock.bound_name = place.contact_name()
		return
	if (!token.lay_course(place.x, place.y, place.contact_name()))
		return "she cannot lay that course"
	fly_to_dock = TRUE

/// Called when the ship has come out of the lanes off a place: she docks there if she was told to.
/obj/structure/chart_helm/orbit/proc/autodock_arrived()
	if (!fly_to_dock)
		return
	addtimer(CALLBACK(src, PROC_REF(autodock_arrival)), AUTODOCK_ARRIVAL_WAIT)

/// Flies the ship in at the end of a passage, or tells the crew why she lies off.
/obj/structure/chart_helm/orbit/proc/autodock_arrival()
	if (!fly_to_dock) // the pilot took her over meanwhile
		return
	fly_to_dock = FALSE
	if (autodock_running() || in_lanes() || thrust_left > 0)
		return
	var/why = autodock_in(null)
	if (why)
		tell_crew(SPAN_WARNING("She does not dock by herself: [why]."))

/// Asks H where the ship should fly herself and sends her.
/obj/structure/chart_helm/orbit/proc/autodock_order(mob/living/human/H)
	if (!helm_token())
		return
	var/list/choices = list()
	if (!in_lanes())
		if (length(docked_ports()))
			choices["Undock and leave the port"] = "out"
		else
			choices["Dock at the nearest port that takes her"] = "in"
	for (var/datum/chart_token/station/O in token.chart.contacts_of(token))
		if (O != lies_at())
			choices["Fly to [O.contact_name()] and dock"] = O
	if (!choices.len)
		to_chat(H, SPAN_WARNING("She knows of nowhere to fly to."))
		return
	var/pick = WWinput(H, "Where should she fly herself? Any order at the helm takes her back.", name, "Cancel", choices + list("Cancel"))
	var/where = choices[pick]
	if (!where || QDELETED(src) || !within_reach(H, src) || !helm_token())
		return
	var/why = null
	if (where == "in")
		why = autodock_in(H)
	else if (where == "out")
		why = autodock_out(H)
	else
		why = autodock_passage(H, where)
	if (why)
		to_chat(H, SPAN_WARNING("[capitalize(why)]."))
		return
	tell_crew(SPAN_NOTICE("[H] hands the [ship ? ship.name : "ship"] to her autopilot."))

// ---------------------------------------------------------------- the ship's autopilot

/datum/dock_autopilot/ship
	var/list/hatch // her docking hatch: list(dx, dy) from the helm
	var/bound_x = 0 // where she goes once she is clear, or 0
	var/bound_y = 0
	var/bound_name = ""

/// Returns the ship's helm.
/datum/dock_autopilot/ship/proc/helm()
	var/obj/structure/chart_helm/orbit/O = flown
	return istype(O) ? O : null

// Her outer hatches that face port P, on its deck: list(dx, dy) from the helm.
/// Returns the ship's hatches that can meet port P.
/datum/dock_autopilot/ship/proc/hatches_for(obj/structure/docking_port/P)
	. = list()
	var/obj/structure/chart_helm/orbit/O = helm()
	var/want = turn(P.approach_way(), 180)
	for (var/list/H in O.docking_hatches()) // docking_view.dm
		var/turf/T = H[3]
		if (H[4] == want && H[5] == P.storey_fitting)
			. += list(list(T.x - O.x, T.y - O.y))

/datum/dock_autopilot/ship/hatch_at()
	return (flown && hatch) ? list(flown.x + hatch[1], flown.y + hatch[2]) : null

/datum/dock_autopilot/ship/hull()
	. = list()
	var/obj/structure/chart_helm/orbit/O = helm()
	var/datum/craft_body/turfs/spacecraft/B = (O && O.ship) ? O.ship.body : null
	if (!B || !hatch)
		return
	// Her offsets count from her pivot, the helm's module core.
	var/dx = B.px - O.x - hatch[1]
	var/dy = B.py - O.y - hatch[2]
	for (var/list/C in B.offsets)
		. += list(list(C[1] + dx, C[2] + dy))

/datum/dock_autopilot/ship/tile_blocked(turf/T)
	var/obj/structure/chart_helm/orbit/O = helm()
	var/datum/craft_body/turfs/spacecraft/B = (O && O.ship) ? O.ship.body : null
	if (!T || !B)
		return "the edge of the world"
	. = B.blocker(T)

// She keeps to the lot she lies in, a tile in from its edges, as by hand.
/datum/dock_autopilot/ship/flight_room()
	var/list/box = orbit_lot_box(orbit_lot_of(flown))
	return box ? list(box[1] + 1, box[2] + 1, box[3] - 1, box[4] - 1) : ..()

/datum/dock_autopilot/ship/velocity()
	var/obj/structure/chart_helm/orbit/O = helm()
	return O.thruster_velocity()

/datum/dock_autopilot/ship/step_craft(dir, delay)
	var/obj/structure/chart_helm/orbit/O = helm()
	if (!O.helm_craft())
		return O.fault
	if (O.propellant < O.thruster_tile_cost())
		return "her tank is dry"
	O.thrust_dir = dir
	return O.thrust_tile(delay) ? null : O.ship.body.last_refusal

/datum/dock_autopilot/ship/port_refusal(obj/structure/docking_port/P)
	. = ..()
	if (.)
		return
	var/obj/structure/chart_helm/orbit/O = helm()
	if (!P.approach_beacon())
		return "its docking beacon is dark"
	if (!P.welcomes(O.party))
		return "that port does not welcome your party"
	return orbit_attitude_docking_refusal(P.owner()) // orbit_attitude.dm

// The hatch she docks with: of those that face the port, the first that has
// room there, nearest the port first.
/datum/dock_autopilot/ship/search_route(obj/structure/docking_port/P, list/at, turf/mate, list/coords)
	var/obj/structure/chart_helm/orbit/O = helm()
	. = "she has no hatch that meets it"
	var/list/left = hatches_for(P)
	while (left.len)
		var/list/best = null
		for (var/list/H in left)
			if (!best || get_dist(locate(O.x + H[1], O.y + H[2], O.z), mate) < get_dist(locate(O.x + best[1], O.y + best[2], O.z), mate))
				best = H
		left -= list(best)
		hatch = best
		at = hatch_at()
		. = ..(P, at, mate, P.approach_coords(at[1], at[2]))
		if (!. || !grid)
			return

/datum/dock_autopilot/ship/fly_in(obj/structure/docking_port/P)
	var/list/ways = P ? hatches_for(P) : null
	if (!length(ways))
		return "she has no hatch that meets it"
	bound_x = 0
	hatch = ways[1]
	return ..()

// She leaves by the hatch she is latched with.
/datum/dock_autopilot/ship/fly_out(obj/structure/docking_port/P)
	var/obj/structure/chart_helm/orbit/O = helm()
	var/turf/mate = P ? P.approach_mate() : null
	if (mate)
		hatch = list(mate.x - O.x, mate.y - O.y)
	bound_x = 0
	return ..()

/datum/dock_autopilot/ship/latch(obj/structure/docking_port/P)
	var/obj/structure/chart_helm/orbit/O = helm()
	return O.hard_dock_latch()

/datum/dock_autopilot/ship/unlatch()
	var/obj/structure/chart_helm/orbit/O = helm()
	return O.undock_latch()

/datum/dock_autopilot/ship/tell(text, bad = FALSE)
	var/obj/structure/chart_helm/orbit/O = helm()
	if (O)
		O.tell_crew(bad ? SPAN_WARNING("<b>Autopilot:</b> [text]") : SPAN_NOTICE("<b>Autopilot:</b> [text]"))

/datum/dock_autopilot/ship/switch_off(why = "")
	var/obj/structure/chart_helm/orbit/O = helm()
	if (O && O.ship && O.ship.body)
		O.ship.body.glide_rest(O.tile_took)
	return ..()

/datum/dock_autopilot/ship/departed()
	if (!bound_x)
		return
	var/obj/structure/chart_helm/orbit/O = helm()
	var/x = bound_x
	bound_x = 0
	if (O && O.helm_token() && O.token.lay_course(x, bound_y, bound_name))
		O.fly_to_dock = TRUE

#undef AUTODOCK_ARRIVAL_WAIT

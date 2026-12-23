// ============================================================
// Voyage plans: the helm takes her over sea edges to another land
// ------------------------------------------------------------
// From a hull's CHART page, her tiller or a frame ship's wheel the crew
// choose a land or an ocean the sea edges lead to (ship_edge_crossing.dm).
// In each land on the way the helm works out which sea comes next, finds a
// stretch of the edge that leads there and that she can reach, follows a
// passage to it (sea_passage.dm) and sails on over it with an awake sailor.
// The plan rides in her crossing record, as a flight plan does
// (aircraft_autopilot.dm), so it carries on after each crossing.
//
// At the end she lies at anchor off the land, or comes in by a channel there
// that the crew named (harbour_approach.dm). The name is typed: nothing says
// which channels a far coast has.
//
// The rules of a crossing are unchanged: the same refusals stand, and a
// hull's crew rest after a landfall before she may cross again. She waits at
// the edge for that. A rudder order, a heading, the anchor or another spot
// ends the plan.
//
// Cost: a search over the few linked lands and at most VOYAGE_GATES plots
// when a leg begins, then a check of where she lies near the edge.
// ============================================================

#define VOYAGE_GATES 4          // Places along the edge the helm tries to reach.
#define VOYAGE_GATE_STEP 10     // Tiles between places it considers.
#define VOYAGE_GATE_RUN 10      // Tiles she runs straight at the edge, beyond her own room, where there is water for it.
#define VOYAGE_TICK 100         // Deciseconds between looks while she waits.
#define VOYAGE_EDGE_WAIT 1200   // Deciseconds she waits at an edge she may not cross yet.
#define VOYAGE_LANDFALL_WAIT 3000 // Deciseconds she waits for her crew after a landfall.
#define VOYAGE_HELM_GRACE 600   // Deciseconds after a landfall for somebody to get back to the helm.

/datum/voyage_plan
	var/tmp/datum/craft/craft = null                         // The built hull that follows it, or
	LAZY_VAR(/obj/structure/vehicleparts/axis/ship, frame_ship) // the frame ship.
	LAZY_VAR(/mob, helmsman)             // Who set it.
	var/goal = null                      // Region id of the land or sea it ends in.
	var/channel = null                   // The channel she comes in by there, or null to anchor off it.
	var/speed = 0                        // What her helm had rung before she stopped at an edge.
	var/next = null                      // Region id of the sea or land she makes for now.
	var/tmp/datum/sea_passage/leg = null // The passage to the edge, while she sails it.
	var/waiting = null                   // "edge" or "landfall" while she lies still.
	var/waiting_since = 0
	var/helm_was = null                  // How her helm stood as she began to wait: changed, somebody has taken it.
	var/under_way = FALSE                // She has had way on since this leg began.
	var/still_since = null               // world.time she was found without way on a leg.
	var/told = null                      // The last reason for waiting the crew heard.
	var/setting_out = FALSE              // Her crossing is being made: the plan goes in the record.
	var/timer = null

/datum/craft
	var/tmp/datum/voyage_plan/voyage_plan = null

/obj/structure/vehicleparts/axis/ship
	var/tmp/datum/voyage_plan/voyage_plan = null

/datum/voyage_plan/New(datum/craft/C, obj/structure/vehicleparts/axis/ship/S, to_land, to_channel = null)
	..()
	craft = C
	SET_LAZY(frame_ship, S)
	goal = to_land
	channel = to_channel
	if (C)
		if (C.voyage_plan)
			qdel(C.voyage_plan)
		C.voyage_plan = src
	if (S)
		if (S.voyage_plan)
			qdel(S.voyage_plan)
		S.voyage_plan = src

/datum/voyage_plan/Destroy()
	if (timer)
		deltimer(timer)
		timer = null
	if (leg)
		leg.voyage = null
		leg = null
	if (craft && craft.voyage_plan == src)
		craft.voyage_plan = null
	if (frame_ship && frame_ship.voyage_plan == src)
		frame_ship.voyage_plan = null
	craft = null
	SET_LAZY(frame_ship, null)
	SET_LAZY(helmsman, null)
	return ..()

// ---- The way there ---------------------------------------------------------------

/// Returns the regions a ship can sail on to over the sea edges of region id.
/proc/voyage_neighbours(id)
	. = list()
	// Every edge of an island set in an ocean leads into that ocean.
	var/ocean = sea_edge_inset_ocean(id)
	if (ocean)
		. += ocean
		return
	var/list/boxes = world_insets[id]
	if (islist(boxes))
		for (var/land in boxes)
			. |= land
	var/list/O = world_oceans[id]
	var/round_the_world = islist(O) && O.len >= 6 && length(O[6])
	var/list/sides = world_sea_links[id]
	if (!islist(sides))
		return
	for (var/side in sides)
		// The west and east of such an ocean join each other.
		if (round_the_world && (side == "west" || side == "east"))
			continue
		for (var/dest in sides[side])
			. |= dest

/// Returns TRUE when region id is open to ships from here, as far as this land knows.
/proc/voyage_known(id)
	return shard_group && (id == shard_group.region || shard_group.peers[id])

/// Returns every region ships can reach from region id over the sea edges, id = the region before it on the shortest way.
/proc/voyage_ways(id)
	. = list()
	.[id] = ""
	for (var/i = 1, i <= length(.), i++)
		var/at = .[i]
		for (var/on in voyage_neighbours(at))
			if (isnull(.[on]) && voyage_known(on))
				.[on] = at

/// Returns the regions from the one after id to goal, or null when ships cannot get there.
/proc/voyage_route(id, goal)
	var/list/ways = voyage_ways(id)
	if (!goal || goal == id || isnull(ways[goal]))
		return null
	. = list()
	for (var/at = goal, at != id, at = ways[at])
		. = list(at) + .

/// Returns the regions next to id that lie on a shortest way to goal.
/proc/voyage_next(id, goal)
	. = list()
	var/left = length(voyage_route(id, goal))
	if (!left)
		return
	for (var/on in voyage_neighbours(id))
		if (voyage_known(on) && (on == goal ? 0 : (length(voyage_route(on, goal)) || INFINITY)) == left - 1)
			. += on

// ---- The stretch of edge that leads on ----------------------------------------------

/// Returns the shores of region here that lead to region dest, each as list(direction out over it, first tile along it, last tile, the row or column it lies on).
/proc/voyage_shores(here, dest)
	. = list()
	var/list/boxes = world_insets[here]
	if (islist(boxes) && islist(boxes[dest]))
		var/list/X = boxes[dest]
		. += list(list(SOUTH, X[1], X[3], X[4] + 1))
		. += list(list(NORTH, X[1], X[3], X[2] - 1))
		. += list(list(WEST, X[2], X[4], X[3] + 1))
		. += list(list(EAST, X[2], X[4], X[1] - 1))
		return
	var/inset = sea_edge_inset_ocean(here) == dest
	var/list/sides = world_sea_links[here]
	for (var/side in list("north", "south", "east", "west"))
		var/list/stretches = islist(sides) ? sides[side] : null
		var/list/S = inset ? list(0, 1) : (islist(stretches) ? stretches[dest] : null)
		if (!islist(S))
			continue
		var/span = (side == "north" || side == "south") ? world.maxx : world.maxy
		var/line = side == "north" ? world.maxy : (side == "east" ? world.maxx : 1)
		. += list(list(region_edge_dir(side), CEILING(1 + S[1] * (span - 1), 1), round(1 + S[2] * (span - 1)), line))

/// Returns the places a ship can sail on over a shore from here to dest, nearest to her first: each list(the turf she turns to the edge at, the turf at the edge).
/datum/voyage_plan/proc/gates(dest)
	. = list()
	var/datum/sea_passage/gauge = channel_gauge(craft, frame_ship)
	var/turf/at = gauge.start_turf()
	if (!at)
		qdel(gauge)
		return
	var/list/cache = list()
	var/room = gauge.clearance
	var/list/far = list()
	for (var/list/S in voyage_shores(shard_group.region, dest))
		var/out = S[1]
		var/upright = out == NORTH || out == SOUTH
		var/margin = min(room, round((S[3] - S[2]) / 4))
		var/first = S[2] + margin
		var/last = S[3] - margin
		var/list/along = list(clamp(upright ? at.x : at.y, first, last))
		for (var/a = first, a <= last, a += VOYAGE_GATE_STEP)
			along |= a
		for (var/a in along)
			var/turf/edge = upright ? locate(a, S[4], at.z) : locate(S[4], a, at.z)
			if (!edge)
				continue
			// The straight run at the edge, as long as there is water for.
			var/turf/inner = null
			for (var/run in list(room + VOYAGE_GATE_RUN, room + 2))
				var/turf/T = edge
				for (var/i = 1 to run)
					T = T ? get_step(T, turn(out, 180)) : null
				if (!T || !gauge.fits(T, cache))
					continue
				var/turf/short = edge
				for (var/i = 1 to room)
					short = get_step(short, turn(out, 180))
				if (gauge.line_fits(T, short, cache))
					inner = T
					break
			if (!inner)
				continue
			var/tiles = get_dist(at, inner)
			var/place = 1
			while (place <= far.len && far[place] <= tiles)
				place++
			far.Insert(place, tiles)
			var/list/found = .
			found.Insert(place, list(list(inner, edge)))
	qdel(gauge)

/// Sends her toward the edge that leads on. Returns a refusal, or null.
/datum/voyage_plan/proc/next_leg()
	waiting = null
	told = null
	var/here = shard_group ? shard_group.region : null
	for (var/dest in voyage_next(here, goal))
		var/tries = 0
		for (var/list/G in gates(dest))
			if (++tries > VOYAGE_GATES)
				break
			next = dest
			var/datum/sea_passage/P = sea_passage_start(craft, frame_ship, helmsman, G, src)
			if (!P)
				continue
			leg = P
			under_way = FALSE
			still_since = null
			if (timer)
				deltimer(timer)
			timer = addtimer(CALLBACK(src, PROC_REF(look)), VOYAGE_TICK, TIMER_STOPPABLE)
			return null
	next = null
	return "No clear way to an edge that leads on to [sea_edge_place(goal)] is seen from here."

/// Returns the edge crossing she lies against now, or null: list(region, arrival side, fraction along it).
/datum/voyage_plan/proc/edge_link()
	if (craft)
		var/datum/craft_body/built/B = craft.body
		return istype(B) ? B.sea_edge_link() : null
	return frame_ship ? frame_ship.ship_edge_route() : null

/// Called as she sails the leg to the edge, her helm at from. Returns TRUE once she lies against it, stopped.
/datum/voyage_plan/proc/at_edge(turf/from)
	var/turf/edge = leg && length(leg.points) ? leg.points[leg.points.len] : null
	if (!edge || get_dist(from, edge) > leg.clearance * 2 + 6)
		return FALSE
	var/list/route = edge_link()
	if (!islist(route) || route[1] != next)
		return FALSE
	var/datum/sea_passage/P = leg
	leg = null
	P.voyage = null
	P.finish(null)
	if (craft)
		speed = craft.speed
		craft.set_speed(VESSEL_SPEED_STOP)
	else
		speed = frame_ship.currentspeed
		frame_ship.passage_stop(FALSE)
	wait("edge", 5)
	return TRUE

/// The passage it was sailing ended by another order at the helm, or for want of a way on: the plan ends too.
/datum/voyage_plan/proc/leg_over()
	leg = null
	end("Her voyage plan is dropped.")

/// The helm drops the plan: she leaves its line and holds her heading.
/datum/voyage_plan/proc/drop()
	if (leg)
		leg.finish(null)
	else
		leg_over()

// ---- Waiting, and crossing ----------------------------------------------------------

/// Has her lie still for what (an edge or a landfall), looked at again in delay deciseconds.
/datum/voyage_plan/proc/wait(what, delay = VOYAGE_TICK)
	if (waiting != what)
		waiting = what
		waiting_since = world.time
		told = null
		helm_was = helm_stands()
	if (timer)
		deltimer(timer)
	timer = addtimer(CALLBACK(src, PROC_REF(look)), delay, TIMER_STOPPABLE)

/// Tells her crew message.
/datum/voyage_plan/proc/tell(message)
	if (craft)
		craft.crew_message(message)
		return
	var/mob/M = frame_ship ? (frame_ship.crossing_driver() || helmsman) : null
	if (M)
		to_chat(M, message)

/// Tells her crew why she waits, once for each reason.
/datum/voyage_plan/proc/tell_wait(why)
	if (told == why)
		return
	told = why
	tell(SPAN_NOTICE("She waits: [edge_approach_clause(why)]."))

/// Ends the plan, telling the crew text if given.
/datum/voyage_plan/proc/end(text)
	if (QDELETED(src))
		return
	if (text)
		tell(SPAN_NOTICE(text))
	qdel(src)

/// Returns who takes her over the edge: whoever set the plan if they are aboard and awake, else another awake sailor. A frame ship needs somebody at her wheel.
/datum/voyage_plan/proc/sailor()
	if (frame_ship)
		return frame_ship.crossing_driver()
	var/obj/structure/hull_tiller/T = craft ? craft.sea_approach_tiller() : null
	var/list/crew = T ? T.voyage_crew() : null
	if (!length(crew))
		return null
	return (helmsman in crew) ? helmsman : crew[1]

/// Returns how her rudder, the heading she is brought to and her anchor stand, as text to compare.
/datum/voyage_plan/proc/helm_stands()
	if (craft)
		return "[craft.rudder],[craft.steer_to],[!!craft.anchored]"
	return "[frame_ship.rudder],[frame_ship.steer_align],[!!frame_ship.anchor]"

/// Returns TRUE when somebody has rung her on, steered her or worked her anchor while she waited.
/datum/voyage_plan/proc/taken()
	if (craft ? (craft.speed > 0 || craft.passage) : (frame_ship.moving || frame_ship.passage))
		return TRUE
	return helm_was != helm_stands()

/// Drops her anchor off the land she has come to, if it is not down already.
/datum/voyage_plan/proc/lie_at_anchor()
	if (craft)
		if (!craft.anchored)
			craft.set_anchor(TRUE)
	else if (!frame_ship.anchor)
		frame_ship.passage_stop(TRUE)

/// Looks at whether she can go on yet.
/datum/voyage_plan/proc/look()
	timer = null
	if (!craft && !frame_ship)
		qdel(src)
		return
	if (leg)
		look_leg()
		return
	if (taken())
		end("Her voyage plan is dropped: the helm is taken.")
		return
	if (waiting == "landfall")
		look_landfall()
	else if (waiting == "edge")
		look_edge()

/// On her way to an edge: gets her going if she lay stopped as she set out, and gives up when she has had no way on for too long.
/datum/voyage_plan/proc/look_leg()
	if (timer)
		deltimer(timer)
	timer = addtimer(CALLBACK(src, PROC_REF(look)), VOYAGE_TICK, TIMER_STOPPABLE)
	// Stopped by the crew later on, she is left so.
	if (!under_way && !leg.moving())
		go()
		if (QDELETED(src) || !leg)
			return
	if (leg.moving())
		under_way = TRUE
		still_since = null
	else if (isnull(still_since))
		still_since = world.time
	else if (world.time - still_since > VOYAGE_EDGE_WAIT)
		leg.finish(SPAN_NOTICE("She has lain stopped for two minutes."))

/// She lies against the edge: crosses it when she may.
/datum/voyage_plan/proc/look_edge()
	var/list/route = edge_link()
	if (!islist(route) || route[1] != next)
		var/why = next_leg()
		if (why)
			end("Her voyage plan ends: [edge_approach_clause(why)].")
		else
			look_leg()
		return
	var/late = world.time - waiting_since > VOYAGE_EDGE_WAIT
	var/place = sea_edge_place(next)
	if (frame_ship)
		look_edge_frame(late, place)
		return
	var/obj/structure/hull_tiller/T = craft.sea_approach_tiller()
	if (!T)
		end(null)
		return
	var/rest = T.landfall_rest_refusal()
	if (rest)
		// The wait her crew's rest asks for is not counted as being late.
		waiting_since = world.time
		tell_wait(rest)
		wait("edge")
		return
	var/mob/living/human/H = sailor()
	var/why = H ? T.sea_edge_refusal(H, route) : "Somebody must be aboard and awake to sail her."
	if (!why)
		tell(SPAN_NOTICE("The helm sails her on to [place]."))
		setting_out = TRUE
		why = T.sea_edge_continue(H)
		if (QDELETED(src))
			return
		setting_out = FALSE
		// The sailor has heard why already.
		told = why
		helm_was = helm_stands()
	if (late)
		end("Her voyage plan ends: she could not sail on to [place].")
		return
	if (why)
		tell_wait(why)
	wait("edge")

/// A frame ship against the edge: sets off over it as if she had sailed into it.
/datum/voyage_plan/proc/look_edge_frame(late, place)
	if (frame_ship.ground_edge_asking)
		wait("edge")
		return
	setting_out = FALSE
	if (late)
		end("Her voyage plan ends: she could not sail on to [place].")
		return
	if (!sailor())
		tell_wait("Somebody must be at her wheel to sail her on.")
	else if (frame_ship.ship_edge_sail_on(null, frame_ship.dir))
		setting_out = TRUE
	wait("edge")

/// She has come out in another land: goes on once her crew are aboard and awake.
/datum/voyage_plan/proc/look_landfall()
	var/obj/structure/hull_tiller/T = craft ? craft.sea_approach_tiller() : null
	var/mob/living/human/H = sailor()
	if (!H || (T && T.pending_arrival_save))
		if (world.time - waiting_since > VOYAGE_LANDFALL_WAIT)
			end("Her voyage plan ends: nobody is awake to sail her.")
			return
		wait("landfall")
		return
	if (!helmsman)
		SET_LAZY(helmsman, H)
	var/here = shard_group ? shard_group.region : null
	if (here != goal)
		var/why = next_leg()
		if (why)
			end("Her voyage plan ends here: [edge_approach_clause(why)].")
			return
		leg.helm_grace_until = world.time + VOYAGE_HELM_GRACE
		tell(SPAN_NOTICE("The helm carries on for [sea_edge_place(goal)][next == goal ? "" : ", by way of [sea_edge_place(next)]"]."))
		look_leg()
		return
	if (!channel)
		lie_at_anchor()
		end("She has come to [sea_edge_place(goal)] and lies at anchor: her voyage plan is done.")
		return
	// In by the channel: a passage of its own from here on (harbour_approach.dm), once something can drive her.
	var/way_in = channel
	var/why = undriven()
	if (why && world.time - waiting_since <= VOYAGE_LANDFALL_WAIT)
		tell_wait(why)
		wait("landfall")
		return
	if (!why)
		why = channel_approach(craft, frame_ship, H, way_in)
	if (why)
		lie_at_anchor()
		end("She has come to [sea_edge_place(goal)] and lies at anchor. [why]")
		return
	var/datum/sea_passage/P = craft ? craft.passage : frame_ship.passage
	P.helm_grace_until = world.time + VOYAGE_HELM_GRACE
	tell(SPAN_NOTICE("She has come to [sea_edge_place(goal)] and makes for the channel [P.channel]."))
	go()
	end(null)

/// Returns why a frame ship has nothing to drive her, or null. A hull's helm rings her on and her crew see to the rest.
/datum/voyage_plan/proc/undriven()
	if (!frame_ship || frame_ship.passage_driven())
		return null
	return frame_ship.masts.len ? "Her sails are down." : "Her engine is off."

/// Gets her under way at the speed her helm had rung, or slow ahead. A frame ship with nothing to drive her waits for it.
/datum/voyage_plan/proc/go()
	if (craft)
		if (craft.anchored)
			craft.set_anchor(FALSE)
		craft.course_last = world.time
		craft.set_speed(clamp(speed, VESSEL_SPEED_SLOW, max(VESSEL_SPEED_SLOW, craft.max_speed())))
		craft.steer_spot_update()
		return
	var/why = undriven()
	if (why)
		tell_wait(why)
	else
		frame_ship.passage_go(speed)

/// Lifts her anchor and gets her under way in gear, or under the sails she carries.
/obj/structure/vehicleparts/axis/ship/proc/passage_go(gear)
	anchor = FALSE
	rudder = 0
	// Under sail the wind sets her gear (check_sails()).
	if (!stops_by_anchor())
		currentspeed = clamp(gear, 1, speeds)
		vehicle_m_delay = get_speed()
	moving = TRUE
	add_transporting()
	startmovementloop()
	steer_update()
	steer_start()

// ---- In the crossing record -----------------------------------------------------------

/// Returns what of the plan crosses with her, or null when she is not setting out on it.
/datum/voyage_plan/proc/record()
	return setting_out ? list("to" = goal, "channel" = channel, "speed" = speed) : null

/// Returns TRUE when the voyage plan R of a crossing record is absent or well formed.
/proc/voyage_plan_ok(list/R)
	if (isnull(R))
		return TRUE
	if (!islist(R) || !istext(R["to"]) || length(R["to"]) > 32 || !(islist(world_sea_links[R["to"]]) || sea_edge_inset_ocean(R["to"])))
		return FALSE
	var/name = R["channel"]
	if (!isnull(name) && (!istext(name) || !length(name) || name != lead_name_text(name)))
		return FALSE
	return isnum(R["speed"]) && R["speed"] >= 0 && R["speed"] <= 10

/// Gives hull C or frame ship S, just built from a crossing record, its voyage plan R.
/proc/voyage_plan_restore(datum/craft/C, obj/structure/vehicleparts/axis/ship/S, list/R)
	if (!islist(R) || !voyage_plan_ok(R) || !(C || S))
		return
	var/datum/voyage_plan/V = new(C, S, R["to"], R["channel"])
	V.speed = R["speed"]

/// H of the crew has come aboard after a crossing: she goes on with the plan, or drops it if she was turned back.
/datum/voyage_plan/proc/landed(mob/living/human/H, incoming)
	if (!incoming)
		end("Her voyage plan is dropped: she could not cross.")
		return
	if (!helmsman && frame_ship)
		SET_LAZY(helmsman, H)
	if (waiting != "landfall")
		wait("landfall")

// ---- Setting one ------------------------------------------------------------------------

/// Returns a line on where she is bound, for the chart.
/datum/voyage_plan/proc/describe()
	var/here = shard_group ? shard_group.region : null
	var/list/names = list()
	for (var/id in voyage_route(here, goal))
		names += sea_edge_place(id)
	. = "Bound for [sea_edge_place(goal)]"
	if (names.len > 1)
		names.len--
		. += " by way of [english_list(names)]"
	if (channel)
		. += ", then in by [channel]"
	if (waiting == "edge")
		. += ". She waits at the edge"

/// Returns why hull C or frame ship S cannot be given a voyage plan, or null.
/proc/voyage_plan_refusal(datum/craft/C, obj/structure/vehicleparts/axis/ship/S)
	if (!sea_edge_travel_on())
		return "No other land can be reached by sea from here."
	var/turf/at = C ? C.centre() : get_turf(S)
	if (!at || (map && at.z != map.edge_crossing_z))
		return "She must be on the open sea."
	if (S)
		if (S.anchor)
			return "Lift the anchor first."
		if (S.reverse)
			return "She must be going ahead."
		var/obj/structure/vehicleparts/axis/ship/submarine/sub = S
		if (istype(sub) && sub.submerged)
			return "Surface first."
	return null

/// Returns the lands and seas a voyage plan from here can end in, by the words a menu shows.
/proc/voyage_goals()
	. = list()
	var/here = shard_group ? shard_group.region : null
	var/list/ways = voyage_ways(here)
	for (var/id in ways)
		if (id == here)
			continue
		var/edges = length(voyage_route(here, id))
		.["[sea_edge_place(id)], [edges] crossing\s"] = id

/// Gives hull C or frame ship S, steered by H, a voyage plan to region goal, coming in there by channel if given, and sets out. Returns a refusal, or null.
/proc/voyage_plan_start(datum/craft/C, obj/structure/vehicleparts/axis/ship/S, mob/living/human/H, goal, channel = null)
	var/why = voyage_plan_refusal(C, S)
	if (why)
		return why
	if (!voyage_route(shard_group.region, goal))
		return "No way there over the sea is known from here."
	var/datum/voyage_plan/V = new(C, S, goal, lead_name_text(channel))
	SET_LAZY_ON(V, helmsman, H)
	why = V.next_leg()
	if (why)
		qdel(V)
		return why
	V.tell(SPAN_NOTICE("[H] at the helm: [lowertext(copytext(V.describe(), 1, 2))][copytext(V.describe(), 2)]."))
	// Lying stopped, she is rung slow ahead (look_leg()).
	V.look_leg()
	if (C)
		C.steer_spot_update()
	else
		S.steer_update()
		S.steer_start()
	return null

/// Asks H, at the helm helm, which land to sail to and how to end there. Returns list(region, channel or null), or null.
/proc/voyage_plan_ask(mob/living/human/H, obj/structure/helm, name)
	var/list/goals = voyage_goals()
	if (!goals.len)
		to_chat(H, SPAN_WARNING("No other land can be reached by sea from here."))
		return null
	var/list/options = list()
	for (var/key in goals)
		options += key
	var/choice = WWinput(H, "Sail to which land or sea? The helm takes her there over each edge on the way while somebody awake is aboard.", name, "Cancel", options + list("Cancel"))
	if (!choice || !goals[choice] || QDELETED(helm) || H.incapacitated() || !within_reach(H, helm))
		return null
	var/ending = WWinput(H, "What does she do there?", name, "Anchor off the coast", list("Anchor off the coast", "Come in by a channel", "Cancel"))
	if (!ending || ending == "Cancel")
		return null
	var/channel = null
	if (ending == "Come in by a channel")
		channel = player_input(H, "Which channel there? Give the name on its leading marks.", name, "", "text", null, TRUE)
		channel = lead_name_text(channel)
		if (!channel)
			return null
	if (QDELETED(helm) || H.incapacitated() || !within_reach(H, helm))
		return null
	return list(goals[choice], channel)

/// Returns the order to sail to another land, or to drop the plan she sails on, for her tiller and chart. Empty where no sea edge leads on.
/obj/structure/hull_tiller/proc/voyage_plan_orders()
	. = list()
	if (craft && craft.voyage_plan)
		. += "Drop the voyage"
	else if (craft && craft.course_free() && sea_edge_travel_on())
		. += "Sail to another land"

/// Carries out choice for H if it is one of voyage_plan_orders(). Returns TRUE when it was.
/obj/structure/hull_tiller/proc/voyage_plan_order(mob/living/human/H, choice)
	if (choice == "Drop the voyage")
		if (craft.voyage_plan)
			craft.voyage_plan.drop()
		return TRUE
	if (choice == "Sail to another land")
		voyage_plan_menu(H)
		return TRUE
	return FALSE

/// H at this tiller sets a voyage plan.
/obj/structure/hull_tiller/proc/voyage_plan_menu(mob/living/human/H)
	var/why = steer_spot_refusal(H) || voyage_plan_refusal(craft, null)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	var/list/picked = voyage_plan_ask(H, src, craft.name)
	if (!picked || !craft)
		return
	why = steer_spot_refusal(H)
	if (!why)
		reclaim_agent_approach(H)
		craft.rudder = 0
		craft.course_last = world.time
		why = voyage_plan_start(craft, null, H, picked[1], picked[2])
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	craft.chart_clear()
	craft.ledger?.note_storm_pilot(H)

/// Returns the helm panel's row for sailing to another land, or null where no sea edge leads on.
/obj/structure/vehicleparts/shipwheel/proc/voyage_row()
	var/obj/structure/vehicleparts/axis/ship/S = ship
	if (!istype(S) || !S.steer_on() || !sea_edge_travel_on())
		return null
	if (S.voyage_plan)
		return panel_row("Voyage", S.voyage_plan.describe(), buttons = list(panel_button("Drop the plan", "plan_voyage", "0")))
	return panel_row("Voyage", "None planned", buttons = list(panel_button("Sail to another land", "plan_voyage", "1")))

/// H at this wheel sets a voyage plan, or drops it for 0.
/obj/structure/vehicleparts/shipwheel/proc/wheel_plan_voyage(mob/living/human/H, pressed)
	var/obj/structure/vehicleparts/axis/ship/S = ship
	if (!istype(S) || !istype(H) || !S.steer_on())
		return
	if (!text2num("[pressed]"))
		if (S.voyage_plan)
			S.voyage_plan.drop()
		return
	var/why = voyage_plan_refusal(null, S)
	if (!why)
		var/list/picked = voyage_plan_ask(H, src, name)
		if (!picked || ship != S)
			return
		why = voyage_plan_start(null, S, H, picked[1], picked[2])
	if (why)
		to_chat(H, SPAN_WARNING(why))

#undef VOYAGE_GATES
#undef VOYAGE_GATE_STEP
#undef VOYAGE_GATE_RUN
#undef VOYAGE_TICK
#undef VOYAGE_EDGE_WAIT
#undef VOYAGE_LANDFALL_WAIT
#undef VOYAGE_HELM_GRACE

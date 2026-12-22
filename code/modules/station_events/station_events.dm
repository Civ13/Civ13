// Station events and the station goal (Station Crew, wave 4).
//
// While a shift runs, something goes wrong every eight to fifteen minutes:
// - Debris: a minute's warning names the deck, then one to three pieces hit
//   its outer hull. A ready point defence (orbit_defences.dm) may shoot each
//   one down. A hit on the bottom deck leaves a hull girder standing in the
//   hole (re-plate it, hull_construction.dm); a hit up on a storey knocks the
//   wall piece out. Either way the room beside it vents.
// - Power surge: a few cable runs burn through and protective devices trip,
//   so whatever they fed goes dark until an engineer rewires it.
// - Radiation storm: a minute's warning, then three minutes of radiation on
//   every storey the map does not shield (map.station_storm_shelter()).
//   Pressure suits and other radiation armour cut the dose.
//
// The station goal is one shared aim for the shift, picked when it starts and
// scored in the end-of-shift report (station_shift.dm): ship goods home on
// the freighter, reach a research tier or end with money in the budget.

#define STATION_EVENT_FIRST (12 MINUTES)
#define STATION_EVENT_GAP_MIN (8 MINUTES)
#define STATION_EVENT_GAP_MAX (15 MINUTES)
#define STATION_EVENT_WARNING (1 MINUTE)
#define STATION_DEBRIS_BRUTE 15
#define STATION_DEBRIS_SPREAD 4
#define STATION_STORM_LENGTH (3 MINUTES)
#define STATION_STORM_PULSE (10 SECONDS)
#define STATION_STORM_DOSE 5

/datum/station_events
	var/list/history = list() // what happened this shift, oldest first
	var/datum/station_goal/goal = null
	var/tmp/timer_id = null
	var/tmp/storm_until = 0
	var/tmp/storm_left = null // how long the storm had to run when the station's time stopped
	var/tmp/list/waiting = list() // strikes and storms booked: list(timer id, or null while time stands still; callback; time left)

/proc/station_events()
	var/static/datum/station_events/events = null
	if (!events)
		events = new
	return events

/// Starts the events and picks the station goal. Called when the shift starts.
/proc/station_events_start()
	var/datum/station_events/E = station_events()
	if (!E.goal)
		E.goal = station_goal_pick()
		station_announce("STATION GOAL", "[E.goal.name]. [E.goal.text]")
	E.schedule(STATION_EVENT_FIRST)
	return E

/// Hook: TRUE when people on storey of this map sit out a radiation storm (shielded decks).
/obj/map_metadata/proc/station_storm_shelter(storey)
	return FALSE

/datum/station_events/proc/schedule(delay)
	if (timer_id)
		deltimer(timer_id)
	timer_id = addtimer(CALLBACK(src, PROC_REF(fire)), delay, TIMER_STOPPABLE)

/// Runs what after delay of the station's own time: pause() holds it and resume() books it again.
/datum/station_events/proc/book(datum/callback/what, delay)
	var/list/wait = list(null, what, delay)
	waiting += list(wait)
	book_wait(wait)

/datum/station_events/proc/book_wait(list/wait)
	wait[1] = addtimer(CALLBACK(src, PROC_REF(wait_over), wait), wait[3], TIMER_STOPPABLE)

/datum/station_events/proc/wait_over(list/wait)
	waiting -= list(wait)
	var/datum/callback/what = wait[2]
	what.Invoke()

/// Holds a warned strike or storm, and a storm under way, where it stands. Called again, it holds only what was booked since.
/datum/station_events/proc/pause()
	for (var/list/wait in waiting)
		if (wait[1])
			wait[3] = max(1, timeleft(wait[1]) || 1)
			deltimer(wait[1])
			wait[1] = null
	if (storm_until)
		storm_left = max(0, storm_until - world.time)
		storm_until = 0

/// Goes on from where pause() left off.
/datum/station_events/proc/resume()
	if (!isnull(storm_left))
		storm_until = world.time + storm_left
		storm_left = null
	for (var/list/wait in waiting)
		if (!wait[1])
			book_wait(wait)

/// Returns the events to draw from: kind -> weight.
/proc/station_event_kinds()
	return list("debris" = 3, "surge" = 3, "storm" = 2)

/// Runs one event (kind, or a weighted draw) and books the next. Returns the kind run, or null.
/datum/station_events/proc/fire(kind = null)
	timer_id = null
	var/datum/station_shift/S = station_shift()
	if (!S || S.over || S.shuttle == "gone")
		return null
	if (!kind)
		kind = pickweight(station_event_kinds())
	var/ran = FALSE
	switch (kind)
		if ("debris")
			ran = debris_warn()
		if ("surge")
			ran = power_surge()
		if ("storm")
			ran = storm_warn()
	if (ran)
		history += kind
	schedule(rand(STATION_EVENT_GAP_MIN, STATION_EVENT_GAP_MAX))
	return ran ? kind : null

/// Returns the level the station is on.
/proc/station_event_z()
	for (var/obj/structure/escape_dock/D in world_escape_docks())
		return D.z
	return 1

// ---------------------------------------------------------------- debris

/// Returns the outer hull on storey: turfs on the ground, wall pieces above, each beside open space.
/proc/station_hull_spots(z, storey)
	. = list()
	if (!storey)
		for (var/turf/wall/sub_bulkhead/hull/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			for (var/d in cardinal)
				if (istype(get_step(T, d), /turf/floor/space))
					. += T
					break
		return
	for (var/obj/structure/loft/L in loft_wall_pieces)
		if (QDELETED(L) || L.storey != storey || L.z != z || istype(L, /obj/structure/loft/wall/wizard_den))
			continue
		for (var/d in cardinal)
			var/turf/N = get_step(L, d)
			var/obj/structure/loft/beside = loft_at(N, storey)
			if (N && (!beside || beside.compartment_vacuum()))
				. += L
				break

/// Returns the name of the deck a hull spot on storey belongs to, from the room inside it.
/proc/station_hull_deck(atom/spot, storey)
	var/turf/T = get_turf(spot)
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!N || istype(N, /turf/floor/space) || N.density)
			continue
		if (storey)
			var/obj/structure/loft/L = loft_at(N, storey)
			if (!L || L.blocks)
				continue
		var/name = room_name_of(N, storey)
		if (name)
			var/cut = findtext(name, " - ")
			return cut ? copytext(name, 1, cut) : name
	return "the hull"

/// Warns of a debris field and strikes a minute later. Returns TRUE when there is hull to hit.
/datum/station_events/proc/debris_warn()
	var/z = station_event_z()
	var/list/storeys = list()
	for (var/s in 0 to 15)
		var/list/spots = station_hull_spots(z, s)
		if (length(spots))
			storeys["[s]"] = spots
		else if (s > 0 && !length(loft_wall_pieces))
			break
	if (!storeys.len)
		return FALSE
	var/key = pick(storeys)
	var/storey = text2num(key)
	var/list/spots = storeys[key]
	var/atom/first = pick(spots)
	var/list/hits = list(first)
	for (var/atom/A in shuffle(spots.Copy()))
		if (hits.len >= rand(1, 3))
			break
		if (A != first && get_dist(A, first) <= STATION_DEBRIS_SPREAD)
			hits += A
	station_announce("DEBRIS ALERT", "A debris field will cross our orbit in one minute. Expect hull strikes on [station_hull_deck(first, storey)]. Suit up and stand clear of the outer rooms.")
	book(CALLBACK(src, PROC_REF(debris_strike), hits, storey), STATION_EVENT_WARNING)
	return TRUE

/// Hits each spot on storey unless a point defence shoots the debris down. Returns the number of holes made.
/datum/station_events/proc/debris_strike(list/hits, storey)
	. = 0
	for (var/atom/spot in hits)
		if (QDELETED(spot))
			continue
		var/turf/T = get_turf(spot)
		var/stopped = FALSE
		for (var/obj/structure/point_defence/D in orbit_point_defences_near(T))
			if (prob(D.intercept_chance))
				D.visible_message(SPAN_NOTICE("\The [D] swings round and shreds the debris before it reaches the hull."))
				stopped = TRUE
				break
		if (stopped)
			continue
		if (station_hull_hole(spot, storey))
			.++

/// Holes the hull at spot on storey: a girder left in a bottom-deck wall, a wall piece knocked out above. Returns TRUE when holed.
/proc/station_hull_hole(atom/spot, storey)
	var/turf/T = get_turf(spot)
	if (!T)
		return FALSE
	if (storey)
		var/obj/structure/loft/L = spot
		if (!istype(L) || !L.blocks)
			return FALSE
		qdel(L)
	else
		if (!istype(T, /turf/wall/sub_bulkhead/hull))
			return FALSE
		T = T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
		new /obj/structure/hull_girder(T)
	for (var/mob/living/M in range(1, T))
		if (storey_of(M) == storey)
			M.apply_damage(STATION_DEBRIS_BRUTE, BRUTE)
	T.visible_message(SPAN_DANGER("Debris punches through the hull!"))
	return TRUE

// ---------------------------------------------------------------- power surge

/// Burns through a few cable runs and trips protective devices on the station. Returns TRUE when anything failed.
/datum/station_events/proc/power_surge()
	var/z = station_event_z()
	var/list/cables = list()
	for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		for (var/obj/structure/cable/C in T) // any storey: a surge runs through every cable
			cables += C
	var/failed = 0
	for (var/i in 1 to min(rand(2, 4), cables.len))
		var/obj/structure/cable/C = pick_n_take(cables)
		C.burn_out()
		failed++
	var/tripped = 0
	for (var/obj/structure/power_protection/P in shuffle(power_protection_devices().Copy()))
		if (tripped >= 2)
			break
		if (!QDELETED(P) && P.z == z && !P.open && P.in_service())
			P.trip()
			tripped++
	if (!failed && !tripped)
		return FALSE
	station_announce("POWER SURGE", "A surge ran through the station grid. [failed] cable run\s burned through[tripped ? " and [tripped] breaker\s tripped" : ""]. Engineering, check the grid.")
	crew_alarm_task("Engineering", "power surge", "Replace the cable a surge burned through and reset tripped breakers", "Power alarm")
	return TRUE

// ---------------------------------------------------------------- radiation storm

/// Warns of a radiation storm and starts it a minute later. Returns TRUE.
/datum/station_events/proc/storm_warn()
	if (storm_until > world.time)
		return FALSE
	station_announce("RADIATION STORM", "A radiation storm will reach the station in one minute and last three minutes. Get into maintenance or a suit until it passes.")
	book(CALLBACK(src, PROC_REF(storm_begin)), STATION_EVENT_WARNING)
	return TRUE

/datum/station_events/proc/storm_begin()
	storm_until = world.time + STATION_STORM_LENGTH
	storm_pulse()

/// Doses everyone the storm reaches and books the next pulse until it passes. Returns the number dosed.
/datum/station_events/proc/storm_pulse()
	if (world.time >= storm_until)
		storm_until = 0
		station_announce("RADIATION STORM", "The radiation storm has passed. It is safe to leave shelter.")
		return 0
	. = 0
	var/z = station_event_z()
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat == DEAD || H.z != z)
			continue
		if (istype(map) && map.station_storm_shelter(escape_storey_of(H)))
			continue
		H.rad_act(STATION_STORM_DOSE)
		.++
	book(CALLBACK(src, PROC_REF(storm_pulse)), STATION_STORM_PULSE)

// ---------------------------------------------------------------- station goal

/datum/station_goal
	var/name = "Station goal"
	var/text = ""

/// Returns TRUE when the crew met the goal.
/datum/station_goal/proc/met()
	return FALSE

/// Returns how far the crew got, in a few words.
/datum/station_goal/proc/progress()
	return ""

/// Hook from the freighter: A is being sold. Returns extra credits the goal pays for it.
/datum/station_goal/proc/sold(atom/movable/A)
	return 0

/datum/station_goal/ship
	var/goods_type = null
	var/goods_name = ""
	var/target = 0
	var/shipped = 0
	var/bonus = 10 // credits per unit, on top of its sale value

/datum/station_goal/ship/New(goods_type, goods_name, target)
	src.goods_type = goods_type
	src.goods_name = goods_name
	src.target = target
	name = "Ship [target] [goods_name] home"
	text = "Make them in the microgravity lab and send them on the freighter from the cargo pads. Each one pays [bonus] credits more than usual."

/datum/station_goal/ship/sold(atom/movable/A)
	if (!goods_type || !istype(A, goods_type))
		return 0
	var/count = 1
	if (istype(A, /obj/item/stack))
		var/obj/item/stack/S = A
		count = S.amount
	shipped += count
	return count * bonus

/datum/station_goal/ship/met()
	return shipped >= target

/datum/station_goal/ship/progress()
	return "[shipped] of [target] shipped"

/datum/station_goal/research
	var/tier = 2

/datum/station_goal/research/New()
	name = "Reach research tier [tier]"
	text = "Science earns points from analysed goods and lab batches."

/datum/station_goal/research/met()
	return station_science().tier() >= tier

/datum/station_goal/research/progress()
	var/datum/station_science/S = station_science()
	return "tier [S.tier()], [S.points] points"

/datum/station_goal/budget
	var/target = 6000

/datum/station_goal/budget/New()
	name = "End the shift with [target] credits"
	text = "Cargo sells what the station makes and buys only what it needs."

/datum/station_goal/budget/met()
	return station_cargo().budget >= target

/datum/station_goal/budget/progress()
	return "[station_cargo().budget] credits"

/// Returns a new station goal for this shift.
/proc/station_goal_pick()
	switch (rand(1, 4))
		if (1)
			return new /datum/station_goal/ship(/obj/item/stack/material/electronics, "semiconductor crystals", 30)
		if (2)
			return new /datum/station_goal/ship(/obj/item/stack/ore/diamond, "gem crystals", 3)
		if (3)
			return new /datum/station_goal/research
	return new /datum/station_goal/budget

/// Returns the station goal's line for the end-of-shift report, or null.
/proc/station_goal_report_line()
	var/datum/station_goal/G = station_events().goal
	if (!G)
		return null
	return "<b>Station goal</b>: [G.name] - [G.met() ? "met" : "not met"] ([G.progress()])."

#undef STATION_EVENT_FIRST
#undef STATION_EVENT_GAP_MIN
#undef STATION_EVENT_GAP_MAX
#undef STATION_EVENT_WARNING
#undef STATION_DEBRIS_BRUTE
#undef STATION_DEBRIS_SPREAD
#undef STATION_STORM_LENGTH
#undef STATION_STORM_PULSE
#undef STATION_STORM_DOSE

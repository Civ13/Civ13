// Boarding Operatives on the real station: native_probe.py --operatives appends
// this after native_probe.dm. A crew of ten takes the threat, players from
// among them become the raiders (mock players say yes to the offer), the boat
// flies to every boarding place, and the charge ends the round. It measures
// what the boat's build, a step of her flight and the blast cost.

/// While it is on, mock players accept every offer of a role.
var/global/station_crew_probe_accepts = FALSE

/datum/station_role_offer/ask(mob/M)
	if (!station_crew_probe_accepts)
		return ..()
	asked[M] = "Yes"
	accepted |= M

// Nor is there a client to say they are still there.
/datum/station_role_offer/still_there(mob/M)
	return !!M.mind && M.stat != DEAD

// Nobody is connected here: the raiders' new bodies would fall asleep as the disconnected do.
/mob/living/human/ssd_check()
	return FALSE

/// How often a blast as big as the scuttling charge's went off.
var/global/station_crew_probe_blasts = 0

/process/explosion/explosion(datum/explosiondata/data)
	if (data.devastation_range >= 5)
		station_crew_probe_blasts++
	return ..()

/// Returns the milliseconds since tick usage was usage, in this same tick.
/proc/station_crew_probe_ms(usage)
	return round((world.tick_usage - usage) * world.tick_lag, 0.01)

/// The number of open space tiles on the ground deck.
/datum/station_crew_probe/proc/open_tiles()
	. = 0
	for (var/turf/floor/space/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		.++

/datum/station_crew_probe/operatives_checks(obj/map_metadata/station_crew/M, datum/station_shift/S, list/mob/living/human/crew, turf/hall_tile, storey)
	mark("operatives threat")
	var/datum/crew_roster/R = crew_roster()
	for (var/mob/living/human/H in crew)
		H.ckey = H.mind.key
	var/datum/station_threat/operatives/threat = new
	require(!threat.can_run(station_crew_aboard()), "raiders came against a crew of [station_crew_aboard()]")
	for (var/key in list("probeextraa", "probeextrab", "probeextrac", "probeextrad"))
		var/mob/living/human/H = join("Service crew", key)
		H.ckey = key
		H.forceMove(hall_tile)
		H.loft_wake_on(storey)
		crew += H
	var/aboard = station_crew_aboard()
	require(threat.can_run(aboard), "raiders did not come against a crew of [aboard]")
	var/mob/living/human/captain = crew[1]
	require(objective_holds_type(captain, /obj/item/arming_key) && world_arming_keys().len == 2, "the Captain has no arming key, or there is no spare ([world_arming_keys().len] keys)")
	var/obj/structure/safe/safe = arming_key_safe()
	require(safe && storey_of(safe) == 4 && (locate(/obj/item/arming_key) in safe), "the spare arming key is not in the safe in the Captain's Office ([safe ? "storey [storey_of(safe)]" : "no safe"])")

	// Nobody wants to play: nothing is left behind.
	var/space = open_tiles()
	require(!threat.begin(aboard) && !raider_boat() && !operative_team() && open_tiles() == space, "a raid nobody joined left something behind")

	mark("operatives begin")
	sleep(world.tick_lag)
	var/usage = world.tick_usage
	var/list/places = raider_boat_places(1)
	var/places_ms = station_crew_probe_ms(usage)
	var/list/names = list()
	for (var/datum/boarding_place/P in places)
		names += P.name
	require(places.len >= 5, "boarding places: [json_encode(names)]")
	station_crew_probe_accepts = TRUE
	sleep(world.tick_lag)
	usage = world.tick_usage
	require(threat.begin(aboard), "the raid did not begin")
	var/begin_ms = station_crew_probe_ms(usage)
	station_crew_probe_accepts = FALSE
	var/datum/raider_boat/B = raider_boat()
	var/datum/team/operatives/T = operative_team()
	require(B && T && T.members.len == 3, "raiders: [T?.members.len]")
	require(station_crew_aboard() == aboard - 3 && !(captain.mind in T.members), "crew left aboard: [station_crew_aboard()] of [aboard]")
	var/list/raiders = list()
	for (var/datum/mind/D in T.members)
		var/mob/living/human/H = D.current
		raiders += H
		require(B.carries(H) && H.w_uniform && !R.member(D) && H.default_language, "[H.real_name] is not a raider aboard the boat")
	var/datum/compartment/cabin = compartment_at(B.cabin())
	require(cabin && !cabin.breaches && cabin.air().breathable(), "the boat's cabin is not a sealed room with air")
	require(T.reactor_site && !T.reactor_storey, "the raiders do not know where the reactor is")
	var/obj/structure/station_console/rooms/board = null
	for (var/obj/structure/station_console/rooms/C in world)
		board = C
	require(board && board.is_nameless(cabin), "the room board names the boat's cabin")

	mark("operatives flight")
	var/list/keep_clear = raider_boat_shuttle_lane()
	require(keep_clear, "no shuttle lane to keep clear of")
	var/most_ms = 0
	var/total_ms = 0
	var/steps = 0
	var/contact_at = 0
	for (var/datum/boarding_place/P in B.places)
		if (!(B.leg == "latched" && P == B.lane))
			var/why = B.fly_to(P)
			require(!why, "the boat would not go to [P.name]: [why]")
		while (B.under_way())
			sleep(world.tick_lag)
			usage = world.tick_usage
			B.fly_step()
			var/ms = station_crew_probe_ms(usage)
			most_ms = max(most_ms, ms)
			total_ms += ms
			steps++
			require(steps < 3000, "the boat never got to [P.name] ([B.leg])")
			for (var/turf/D in B.body.cells())
				require(D.x < keep_clear[1] || D.x > keep_clear[3] || D.y < keep_clear[2] || D.y > keep_clear[4], "the boat was in the shuttle's lane at [D.x],[D.y]")
			var/list/seen = station_contact()
			if (seen)
				contact_at = max(contact_at, seen[3])
		require(B.leg == "latched" && B.lane == P, "the boat did not latch on at [P.name] ([B.leg])")
		// Her hatch, the hull and a room's clear floor are in one line.
		var/up = P.hatch_side == "north"
		var/turf/wall = locate(P.x + 5, up ? P.latch_y + 7 : P.latch_y - 1, 1)
		var/obj/structure/simple_door/habitat_hatch/raider_boat/D = locate() in get_step(wall, up ? SOUTH : NORTH)
		require(D && istype(wall, /turf/wall/sub_bulkhead/hull) && compartment_at(get_step(wall, up ? NORTH : SOUTH)), "no way in at [P.name]")
		for (var/mob/living/human/H in raiders)
			require(B.carries(H) && H.stat != DEAD, "[H.real_name] did not ride along to [P.name]")
	cabin = compartment_at(B.cabin())
	require(cabin && !cabin.breaches && cabin.air().breathable(), "the boat's cabin lost its air on the way")
	require(contact_at && contact_at <= 16, "the traffic console saw her from [contact_at] tiles")
	var/obj/structure/traffic_console/console = null
	for (var/obj/structure/traffic_console/C in world)
		console = C
	sleep(world.tick_lag)
	usage = world.tick_usage
	var/outline = station_contact_outline()
	var/outline_ms = station_crew_probe_ms(usage)
	require(length(outline) == world.maxx * world.maxy && findtext(outline, "w") && console.picture_data(captain)["c"], "the contact scope is empty")
	require(findtext(jointext(console.traffic_lines(), " "), "no transponder"), "the traffic console says nothing of her")

	mark("operatives breach")
	// Cut in with her own plastic explosive: the room and the boat become one, and no air is lost.
	var/datum/boarding_place/here = B.lane
	var/up = here.hatch_side == "north"
	var/turf/wall = locate(here.x + 5, up ? here.latch_y + 7 : here.latch_y - 1, 1)
	var/turf/inside = get_step(wall, up ? NORTH : SOUTH)
	var/obj/structure/simple_door/hatch = locate() in get_step(wall, up ? SOUTH : NORTH)
	hatch.Open()
	for (var/i in 1 to 50)
		if (!hatch.density && !hatch.isSwitchingStates)
			break
		sleep(1)
	var/obj/item/weapon/plastique/c4/C4 = null
	for (var/turf/D in B.body.cells())
		for (var/obj/structure/closet/crate/raider_breaching/K in D)
			C4 = locate() in K
	require(C4, "no plastic explosive aboard")
	// They stand well back, on the other side of the cabin.
	for (var/mob/living/human/H in raiders)
		H.forceMove(locate(B.body.px + 5, B.body.py + (up ? 1 : 5), 1))
	C4.explode(wall)
	sleep(20)
	for (var/mob/living/human/H in raiders)
		require(!H.incapacitated(), "[H.real_name] was hurt by the blast across the cabin (stat [H.stat], stunned [H.stunned], weakened [H.weakened], asleep [H.sleeping], health [H.health])")
	wall = locate(wall.x, wall.y, 1)
	compartment_flush()
	var/datum/compartment/room = compartment_at(inside)
	require(!wall.density && room && room == compartment_at(B.cabin()), "her plastic explosive did not open the hull ([wall.type])")
	var/cut_leaks = room.breaches

	mark("operatives charge")
	var/obj/structure/reactor_core/core = scuttling_reactor(1)
	require(core, "no reactor")
	var/obj/structure/scuttling_charge/charge = null
	for (var/turf/D in B.body.cells())
		charge ||= locate(/obj/structure/scuttling_charge) in D
	require(charge, "no scuttling charge aboard")
	var/mob/living/human/raider = raiders[1]
	var/turf/spot = null
	for (var/turf/D in orange(1, core))
		if (!spot && !D.density)
			var/clear = TRUE
			for (var/atom/movable/A in D) // any storey: the storey is checked below
				if (A.density && !storey_of(A))
					clear = FALSE
			if (clear)
				spot = D
	require(spot, "nowhere beside the reactor to put the charge")
	charge.forceMove(spot)
	require(!charge.clamp_refusal(), "the charge will not clamp at [spot.x],[spot.y]: [charge.clamp_refusal()]")
	for (var/turf/D in orange(1, charge))
		if (!D.density && !(locate(/obj/structure/reactor_core) in D))
			raider.forceMove(D)
			raider.loft_wake_on(0)
	charge.attack_hand(raider)
	require(charge.anchored, "the charge did not clamp down ([raider.stat], [raider.incapacitated()], [raider.x],[raider.y] and [charge.x],[charge.y])")
	var/obj/item/arming_key/key = locate() in safe
	charge.attackby(key, raider)
	require(charge.armed && charge.tick_timer && charge.seconds_left() >= 265, "the arming key did not arm the charge")

	mark("operatives away")
	var/why = B.lie_off()
	require(!why, "the boat would not cast off: [why]")
	wait_for(src, "boat_out", 900, "the boat never got away")
	require(B.leg == "holding" && !station_contact(), "the boat is still in sight ([B.leg])")

	mark("operatives blast")
	space = open_tiles()
	var/rooms = length(compartment_rooms())
	charge.goes_off_at = world.time
	world.Profile(PROFILE_RESTART) // a blast sleeps at each death, so only the profiler can tell its cost
	charge.tick()
	require(QDELETED(charge) && T.scuttled, "the charge did not go off")
	wait_for(src, "blast_done", 200, "the blast never came")
	var/blast_ms = 0
	for (var/list/row in json_decode(world.Profile(PROFILE_REFRESH, "json")))
		if (row["name"] in list("/process/explosion/proc/explosion", "/process/explosion/explosion"))
			blast_ms = max(blast_ms, round(row["total"] * 1000, 0.1))
	world.Profile(PROFILE_STOP)
	require(blast_ms > 0 && station_crew_probe_blasts == 1, "the charge's blast went off [station_crew_probe_blasts] times, [blast_ms] ms")
	usage = world.tick_usage
	compartment_flush()
	var/rooms_ms = station_crew_probe_ms(usage)
	require(QDELETED(core) && !scuttling_reactor(1), "the reactor outlived the blast")
	var/holed = open_tiles() - space
	require(holed > 20, "the blast holed [holed] tiles")
	for (var/turf/floor/dirt/D in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		require(FALSE, "the blast left earth at [D.x],[D.y]")
	wait_for(src, "shift_over", 600, "the blast did not end the shift")
	require(M.update_win_condition() && ticker.finished && S.shuttle != "gone", "the round did not end")
	require(findtext(S.report, "The station was lost") && findtext(S.report, "The boarding operatives succeeded"), "the report says [S.report]")
	require(S.escaped.len == 2, "[S.escaped.len] got away in the boat")
	pass("operatives", list("places" = names, "crew" = aboard, "raiders" = T.members.len, "places_ms" = places_ms, "begin_ms" = begin_ms, "steps" = steps, "step_ms_most" = most_ms, "step_ms_mean" = round(total_ms / steps, 0.01), "seen_from" = contact_at, "outline_ms" = outline_ms, "cut_leaks" = cut_leaks, "blast_ms" = blast_ms, "rooms_again_ms" = rooms_ms, "holed_tiles" = holed, "rooms_before" = rooms, "rooms_after" = length(compartment_rooms())))
	return TRUE

/// TRUE when the room board has no name for room C.
/obj/structure/station_console/rooms/proc/is_nameless(datum/compartment/C)
	return !place_name(C, room_names())

/datum/station_crew_probe/proc/boat_out()
	return !raider_boat()?.under_way()

/datum/station_crew_probe/proc/blast_done()
	return station_crew_probe_blasts && !processes.explosion.nomads_work_active && !length(processes.explosion.work_queue)

/datum/station_crew_probe/proc/shift_over()
	return station_shift().over

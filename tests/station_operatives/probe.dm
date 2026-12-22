// Boarding Operatives (code/modules/station_operatives) in a running world: the
// raid's size and what a failed one leaves behind, the boat's boarding places
// and flight, the scuttling charge, and how it ends the shift.
//
// The world: one deck of station rooms in open space, x 14 to 60 and y 20 to
// 31, with the shuttle's dock at x 40 and her lane running east below the
// station's last room, so the boat could reach that room only from the north.
/obj/map_metadata/operatives_fixture/New()
	return
/obj/map_metadata/operatives_fixture/room_compartments()
	return TRUE
/obj/map_metadata/operatives_fixture/open_space_eva()
	return TRUE
/obj/map_metadata/operatives_fixture/arming_keys()
	return TRUE

// Work on the charge takes a tenth of its time here; the full time is kept for the checks.
/obj/structure/scuttling_charge
	var/tmp/last_work = 0
/obj/structure/scuttling_charge/work(mob/living/user, delay, text)
	last_work = delay
	return ..(user, delay / 10, text)

/// How many blasts have gone off.
var/global/op_blasts = 0
/process/explosion/explosion(datum/explosiondata/data)
	op_blasts++
	return ..()

/proc/op_done(result)
	text2file(result, "station_operatives_result.txt")
	del(world)
	sleep(1)

/proc/op_check(condition, message)
	if (!condition)
		op_done("FAIL: [message]")

/// A person with a mind and a key on record at x, y.
/proc/op_person(name, x, y)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.name = name
	H.real_name = name
	H.ckey = "opprobe[ckey(name)]"
	var/datum/mind/M = new(H.key)
	M.name = name
	M.current = H
	H.mind = M
	return H

/// Lays the station: outer hull, walls between the rooms, plating, a name for each room.
/proc/op_station()
	for (var/x in 14 to 60)
		for (var/y in 20 to 31)
			var/turf/T = locate(x, y, 1)
			if (x == 14 || x == 60 || y == 20 || y == 31)
				T.ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
			else if (x in list(25, 37, 47))
				T.ChangeTurf(/turf/wall/sub_bulkhead, FALSE, FALSE)
			else
				T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	op_room("Deck 1 - Stores", 20)
	op_room("Reactor Hall", 31)
	op_room("Deck 1 - Captain's Office", 45) // the real map names its rooms with the deck first
	op_room("Laundry", 54)

/proc/op_room(name, x)
	var/obj/structure/room_description/D = new(locate(x, 25, 1))
	D.room_name = name
	room_description_markers |= D

/// The number of open space tiles, and how many objects lie on the level.
/proc/op_census()
	. = list(0, 0)
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		if (istype(T, /turf/floor/space))
			.[1]++
		.[2] += T.contents.len

/// Flies the boat to where she is bound, a step at a call, checking each step. Returns the steps taken.
/proc/op_fly(datum/raider_boat/B, list/keep_clear)
	. = 0
	while (B.under_way())
		op_check(. < 200, "the boat ends her trip")
		B.fly_step()
		.++
		for (var/turf/T in B.body.cells())
			op_check(T.x < keep_clear[1] || T.x > keep_clear[3] || T.y < keep_clear[2] || T.y > keep_clear[4], "the boat never enters the shuttle's dock or lane")
		var/off = abs(B.lane.latch_y - B.body.py)
		op_check(!station_contact() || off <= 16, "the traffic console sees her only near the station")
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 74
	maxy = 50
	maxz = 1
	fps = 20
	turf = /turf/floor/space/orbit

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Operatives fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	op_done("FAIL: runtime [e] on [e.file]:[e.line]")
/world/New()
	OpenPort("none")
	generate_gameid()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	GLOB.nanomanager = new /datum/nanomanager
	makeDatumRefLists()
	map = new /obj/map_metadata/operatives_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	ticker = new
	season = "SUMMER"
	movementMachine = new
	processes.scheduler = new
	processes.scheduler.setup()
	processes.callproc = new
	processes.explosion = new
	processes.explosion.setup()
	Master.start_timer_loop()
	spawn(5)
		op_run()

/proc/op_run()
	op_station()
	var/obj/structure/reactor_core/molten_salt/R = new(locate(31, 26, 1))
	var/obj/structure/safe/safe = new(locate(44, 29, 1))
	new /obj/structure/safe(locate(48, 25, 1)) // nearer the office's marker, but next door
	var/obj/structure/station_shuttle_hull/hull = new(locate(40, 9, 1))
	hull.width = 4
	hull.height = 6
	var/obj/structure/escape_dock/dock = new(locate(40, 9, 1))
	dock.width = 4
	dock.height = 6
	var/datum/station_shuttle/F = station_shuttle()
	op_check(F && F.at_dock(), "the shuttle is built")
	crew_roster_start(station_crew_departments())
	op_check(operatives_refusal() && !raider_boat(), "no raid without a shift")
	var/datum/station_shift/S = station_shift_start()
	deltimer(S.ferry_timer)

	// The raid's size, and one that cannot start.
	var/datum/station_threat/operatives/threat = new
	op_check(!threat.can_run(8) && threat.can_run(9), "raiders come only against nine crew or more")
	op_check(operative_count_for(9) == 3 && operative_count_for(13) == 3 && operative_count_for(14) == 4 && operative_count_for(19) == 5 && operative_count_for(60) == 5, "three raiders, one more for every five crew, five at most")
	var/list/before = op_census()
	op_check(!threat.begin(9), "a raid nobody joins does not begin")
	op_check(!raider_boat() && !operative_team() && json_encode(op_census()) == json_encode(before), "a raid nobody joins leaves nothing behind")
	var/mob/living/human/loner = op_person("Loner Ash", 16, 25)
	before = op_census()
	op_check(!operatives_start(list(loner)) && !raider_boat() && !operative_team() && !QDELETED(loner) && json_encode(op_census()) == json_encode(before), "one raider is too few and leaves nothing behind")

	// Where she can board.
	var/list/keep_clear = raider_boat_shuttle_lane()
	op_check(json_encode(keep_clear) == json_encode(list(40, 9, 57, 14)), "the shuttle's dock and lane are kept clear ([json_encode(keep_clear)])")
	var/list/places = list()
	for (var/datum/boarding_place/P in raider_boat_places(1))
		places[P.name] = P
		op_check(P.hatch_side == "south" || P.x + 10 < 37, "no boarding place lies across the shuttle's dock or lane ([P.name])")
	op_check(places["Stores, south side"] && places["Reactor Hall, north side"] && places["Laundry, north side"] && !places["Laundry, south side"], "a place for each room and side she can reach ([jointext(places, "; ")])")

	// The raid.
	var/list/people = list(op_person("Raider One", 17, 23), op_person("Raider Two", 18, 23), op_person("Raider Three", 19, 23))
	var/datum/team/operatives/T = operatives_start(people)
	op_check(T && T.members.len == 3 && operative_team() == T && !threat.can_run(20), "three who agreed are raiders, and only one raid comes a shift")
	var/datum/raider_boat/B = raider_boat()
	var/leaders = 0
	var/list/raiders = list()
	for (var/datum/mind/M in T.members)
		var/datum/antagonist/operative/A = M.has_antag_datum(/datum/antagonist/operative)
		leaders += A.leader
		raiders += M.current
		op_check(B.carries(M.current), "every raider starts aboard the boat")
		op_check(objective_holds_type(M.current, /obj/item/boat_key) && objective_holds_type(M.current, /obj/item/weapon/radio/walkietalkie/headset/crew/raiders), "every raider has a boat key and a headset")
	op_check(leaders == 1, "one raider leads")
	op_check(length(B.helm()?.orders(B)) == B.places.len, "the flight console offers every place")
	var/datum/compartment/cabin = compartment_at(B.cabin())
	op_check(cabin && !cabin.breaches && cabin.air().breathable(), "the boat's cabin is a sealed room with air")
	op_check(B.leg == "holding" && !station_contact() && !station_contact_line(), "the station does not see her lying off")
	var/obj/structure/scuttling_charge/charge = null
	for (var/turf/D in B.body.cells())
		charge ||= locate(/obj/structure/scuttling_charge) in D
	op_check(charge && !charge.armed && !charge.anchored, "the scuttling charge is aboard, loose and safe")

	// Her flight.
	var/datum/boarding_place/goal = null
	for (var/datum/boarding_place/P in B.places)
		if (P.name == "Stores, south side")
			goal = P
	B.lane = null
	for (var/datum/boarding_place/P in B.places)
		if (P.name == "Laundry, north side")
			B.lane = P
	op_check(B.move_to(B.lane.x, B.lane.hold_y) || B.body.py == B.lane.hold_y, "she lies out in her own lane")
	op_check(!B.fly_to(B.lane), "she sets off")
	op_fly(B, keep_clear)
	op_check(B.leg == "latched", "she latches on north of the last room, the shuttle's lane on its other side")
	op_check(!B.fly_to(goal), "she goes on to another place")
	var/obj/structure/simple_door/hatch = B.hatches()[1]
	op_check(!hatch.canOpen(raiders[1]), "her hatches stay shut while she flies")
	op_fly(B, keep_clear)
	op_check(B.leg == "latched" && B.lane == goal && B.body.py + 7 == 20, "she latches on with her hatch against the hull")
	var/list/seen = station_contact()
	op_check(seen && !seen[3] && findtext(station_contact_line(), "no transponder"), "the traffic console shows a craft with no transponder")
	for (var/mob/living/human/H in raiders)
		op_check(B.carries(H) && H.stat != DEAD, "the raiders ride with her")
	cabin = compartment_at(B.cabin())
	op_check(cabin && !cabin.breaches && cabin.air().breathable(), "her cabin keeps its air on the way")

	// The way in.
	for (var/obj/structure/simple_door/D in B.hatches())
		if (D.y == 19)
			hatch = D
	op_check(hatch.canOpen(raiders[1]), "latched on, her hatch opens")
	hatch.Open()
	for (var/i in 1 to 50)
		if (!hatch.density && !hatch.isSwitchingStates)
			break
		sleep(1)
	var/turf/wall = locate(hatch.x, 20, 1)
	op_check(istype(wall, /turf/wall/sub_bulkhead/hull), "the station's hull is behind the hatch")
	wall.ex_act(2)
	op_check(wall.density, "a blast further off does not break a hull wall")
	wall.ex_act(1) // what plastic explosive does to the wall it is on: its blast, then the wall's own share
	wall.ex_act(1)
	sleep(10)
	wall = locate(hatch.x, 20, 1)
	op_check(istype(wall, /turf/floor/plating) && !wall.density, "plastic explosive opens the hull wall")
	compartment_flush()
	var/turf/store = locate(hatch.x, 24, 1)
	op_check(compartment_at(store) == compartment_at(B.cabin()) && !compartment_at(store).breaches, "the cut wall joins the room and the boat with no air lost")

	// The charge.
	var/mob/living/human/raider = raiders[1]
	charge.forceMove(locate(20, 25, 1))
	raider.forceMove(locate(20, 26, 1))
	charge.attack_hand(raider)
	op_check(!charge.anchored, "the charge clamps down only beside the reactor core")
	charge.forceMove(locate(31, 25, 1))
	raider.forceMove(locate(30, 25, 1))
	charge.attack_hand(raider)
	op_check(charge.anchored && charge.last_work == 100, "beside the reactor it clamps down in ten seconds")
	charge.attackby(new /obj/item/boat_key(raider.loc), raider)
	op_check(!charge.armed && !scuttling_charge_armed(), "only the arming key arms it")
	var/obj/item/arming_key/spare = arming_key_stow_spare()
	op_check(spare && spare.loc == safe && findtext(arming_key_whereabouts(), "safe"), "a spare arming key lies in the Captain's safe")
	op_check(!safe.check_unlocked() && safe.is_combination(safe.combination()) && safe.is_combination(replacetext(safe.combination(), "-", " ")) && !safe.is_combination("[safe.combination()]-5") && !safe.is_combination(""), "the safe is locked and knows its own combination")
	usr = raider
	safe.Topic("", list("listen" = "1"))
	op_check(!safe.check_unlocked(), "nobody hears the tumblers without a stethoscope")
	raider.put_in_active_hand(new /obj/item/clothing/accessory/stethoscope(raider.loc))
	op_check(safe.listen_time == 450, "listening for the combination takes 45 seconds")
	safe.listen_time = 5
	safe.Topic("", list("listen" = "1"))
	safe.Topic("", list("open" = "1"))
	op_check(safe.open, "a stethoscope opens it")
	safe.Topic("", list("open" = "1"))
	safe.Topic("", list("spin" = "1"))
	safe.Topic("", list("combination" = "1-2"))
	safe.Topic("", list("open" = "1"))
	op_check(!safe.open, "spinning the dial locks it, and a wrong combination does not open it")
	safe.Topic("", list("combination" = safe.combination()))
	safe.Topic("", list("open" = "1"))
	op_check(safe.open, "the combination opens it")
	usr = null
	op_check(findtext(json_encode(traitor_steal_targets()), "arming key") && traitor_steal_offered(list(/obj/item/arming_key, "", null)), "traitors may be sent after it")
	charge.attackby(spare, raider)
	op_check(charge.armed && charge.last_work == 50 && charge.seconds_left() == 270 && scuttling_charge_armed(), "the arming key starts four and a half minutes")
	charge.attack_hand(raider)
	op_check(charge.anchored && charge.armed, "an armed charge does not come off the reactor")
	sleep(30)
	op_check((charge.seconds_left() in list(266, 267)) && charge.tick_timer, "it counts down")
	charge.attackby(spare, raider)
	op_check(!charge.armed && charge.last_work == 30 && !scuttling_charge_armed() && !charge.tick_timer && !S.over, "the key stops it")

	// Without the key: tools.
	var/obj/item/weapon/crowbar/bar = new(raider.loc)
	var/obj/item/weapon/wirecutters/cutters = new(raider.loc)
	var/obj/item/stack/cable_coil/cable = new(raider.loc)
	charge.attackby(spare, raider)
	charge.attackby(cutters, raider)
	op_check(charge.armed && !charge.cut, "the circuit is out of reach under the cover")
	charge.attackby(bar, raider)
	charge.attackby(cutters, raider)
	op_check(!charge.armed && charge.cut && charge.last_work == 300, "a crowbar and wirecutters stop it")
	charge.attackby(spare, raider)
	op_check(!charge.armed, "a cut charge cannot be armed")
	charge.attackby(cable, raider)
	op_check(!charge.cut && !charge.armed, "cable splices the circuit")
	charge.attackby(cable, raider)
	op_check(charge.armed && charge.last_work == 900 && charge.seconds_left() == 540, "cable wires round the lock, for nine minutes")

	// The escape shuttle leaves while it counts down.
	S.shuttle = "docked"
	S.docked_at = world.time
	op_check(S.shuttle_departs() && S.shuttle == "gone" && !S.over && !S.report, "an armed charge keeps the shift open when the escape shuttle leaves")
	op_check(!B.lie_off(), "the boat casts off")
	op_fly(B, keep_clear)
	op_check(B.leg == "holding" && B.cast_off(), "she lies off again")
	compartment_flush()
	var/datum/compartment/holed = compartment_at(store)
	op_check(!holed || holed.breaches, "the hole she leaves vents the room")
	raider.forceMove(locate(16, 29, 1)) // left behind, out of the blast
	charge.goes_off_at = world.time
	charge.tick()
	op_check(QDELETED(charge) && T.scuttled && !scuttling_charge_armed(), "the charge goes off when its time is up")
	sleep(2) // the blast is queued for the next tick
	processes.callproc.fire()
	op_check(processes.explosion.work_queue.len == 1, "one blast is queued")
	// A death in the blast sleeps, and the scheduler runs the process again meanwhile.
	op_person("Bystander Fir", R.x + 1, R.y)
	op_blasts = 0
	spawn(0)
		processes.explosion.fire()
	processes.explosion.fire()
	for (var/i in 1 to 50)
		sleep(1)
		if (!processes.explosion.nomads_work_active)
			break
	op_check(op_blasts == 1, "the blast goes off once though somebody dies in it ([op_blasts] times)")
	op_check(QDELETED(R) && !scuttling_reactor(1), "the blast destroys the reactor")
	op_check(istype(locate(31, 25, 1), /turf/floor/space), "the blast holes the hall to open space, not to earth")
	for (var/i in 1 to 100)
		if (S.over)
			break
		sleep(1)
	op_check(S.over && S.ending && ticker.finished && map.round_finished, "the blast ends the shift")
	op_check(findtext(S.report, "The station was lost") && findtext(S.report, "The boarding operatives succeeded") && !findtext(S.report, "No antagonists"), "the report tells of the raid")
	op_check(length(S.escaped) == 2 && !(raider.mind in S.escaped), "those aboard the boat got away, the one left behind did not")
	var/datum/objective/raiders_away/away = locate() in T.objectives
	op_check(!away.check_completion(), "a raider alive and left behind fails the second objective")
	S.escaped |= raider.mind
	op_check(!away.check_completion(), "and so does one who left on the crew's shuttle")
	S.escaped -= raider.mind
	raider.death()
	op_check(away.check_completion(), "with every living raider away the second objective is met")

	// The boat taken apart.
	for (var/mob/living/human/H in B.aboard())
		H.forceMove(locate(16, 29, 1))
	B.scrap()
	op_check(!raider_boat() && !raider_boat_escapees().len, "the boat can be taken apart")
	var/left = 0
	for (var/obj/structure/raider_helm/H in world)
		if (!QDELETED(H))
			left++
	for (var/turf/floor/plating/dark/raider_boat/D in world)
		left++
	op_check(!left, "nothing of her is left")
	op_done("PASS: the raid, the boat, the scuttling charge and the end of the shift work")

// Full-source probe: fire on the storeys of a tile (fire_storeys.dm). A fire
// burns on the storey it was lit on, burns only what is there, spreads along
// the wooden boards of that storey, climbs through wooden boards over it, and
// is held by stone, earth and walls.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_fire_burn/storeys_probe.dm
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_flames_probe/New()
	map = src

/mob/living/simple_animal/storey_flames_probe
	health = 500
	maxHealth = 500
	var/burned = 0
/mob/living/simple_animal/storey_flames_probe/Life()
	return
/mob/living/simple_animal/storey_flames_probe/adjustBurnLoss(amount)
	burned += amount
/mob/living/simple_animal/storey_flames_probe/IgniteMob()
	return

/obj/item/storey_flames_probe
	flammable = TRUE
	var/burnt = 0
/obj/item/storey_flames_probe/fire_act()
	burnt++

var/storey_flames_failures = 0
var/storey_flames_runtime = FALSE
var/list/storey_flames_log = list()

/proc/flames_check(ok, label)
	storey_flames_log += "[ok ? "PASS" : "FAIL"]: [label]"
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"
	if (!ok)
		storey_flames_failures++

/world/Error(exception/e)
	storey_flames_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// A plain floor of the storey on T: boards, or stone when wooden is FALSE.
/proc/flames_floor(x, y, storey = 1, wooden = TRUE)
	var/obj/structure/loft/L = new(locate(x, y, 1))
	L.storey = storey
	L.wooden = wooden
	L.hide_level = storey_hide_level(storey)
	L.invisibility = L.hide_level
	return L

/proc/flames_mob(turf/T, obj/structure/loft/on = null)
	var/mob/living/simple_animal/storey_flames_probe/M = new(T)
	if (on)
		M.loft_floor = on
		M.invisibility = on.hide_level
	return M

// Every fire off the map, and every board ready to burn again.
/proc/flames_clear()
	for (var/obj/effect/fire/F in world)
		qdel(F)
	storey_fire_spent = null

// Runs F's spread many times; the chances are small.
/proc/flames_spread(obj/effect/fire/F, times = 400)
	for (var/i in 1 to times)
		F.storey_fire_spread()

/proc/storey_flames_run()
	config = new
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	map = new /obj/map_metadata/storey_flames_probe

	// An upper floor along row 5: a wall at 3, boards at 4 to 7, stone at 8, boards again at 9.
	var/obj/structure/loft/wall/W = new(locate(3, 5, 1))
	for (var/x in 4 to 7)
		flames_floor(x, 5)
	flames_floor(8, 5, 1, FALSE)
	flames_floor(9, 5)
	var/turf/T = locate(5, 5, 1)
	var/obj/structure/loft/L = loft_at(T, 1)
	var/mob/living/simple_animal/storey_flames_probe/down = flames_mob(T)
	var/mob/living/simple_animal/storey_flames_probe/up = flames_mob(T, L)
	var/obj/item/storey_flames_probe/item_up = new(T)
	item_up.loft_item_put_up(1)
	var/obj/item/storey_flames_probe/item_down = new(T)
	flames_check(storey_of(up) == 1 && storey_of(down) == 0 && storey_of(item_up) == 1 && storey_of(item_down) == 0, "fixture storeys")

	// ---- a fire lit upstairs burns upstairs ----
	var/obj/effect/fire/F = new(T, 1)
	flames_check(!QDELETED(F) && F.storey_fitting == 1 && storey_of(F) == 1, "a fire lit on the upper floor is on that storey")
	flames_check(F.invisibility == L.hide_level, "only the people of its storey see it")
	flames_check(fire_reaches(up, F) && !fire_reaches(down, F), "it reaches the people upstairs, not the room below")
	flames_check(fire_reaches(item_up, F) && !fire_reaches(item_down, F), "it reaches things upstairs, not in the room below")
	flames_check(!fire_reaches(L, F), "the boards themselves do not burn away")
	flames_check(storey_out_of_reach(down, F) && !storey_out_of_reach(up, F), "it is fought from its own storey")
	for (var/i in 1 to 40)
		F.burningproc_work()
	flames_check(up.burned > 0 && down.burned == 0, "its burning pass burns upstairs only")
	flames_check(item_up.burnt > 0 && item_down.burnt == 0, "its burning pass burns the things upstairs only")
	flames_check(istype(T, /turf/floor/dirt) && !storey_fire_at(T, 0), "the ground under it is left alone")
	flames_check(!QDELETED(L), "the floor still stands after the fire")

	// ---- spread along the boards ----
	flames_clear()
	F = new(T, 1)
	flames_spread(F)
	flames_check(storey_fire_at(locate(4, 5, 1), 1) && storey_fire_at(locate(6, 5, 1), 1), "it spreads to the boards beside it")
	flames_check(!storey_fire_at(locate(5, 4, 1), 1) && !storey_fire_at(locate(5, 6, 1), 0) && !storey_fire_at(locate(5, 6, 1), 1), "it does not spread off the floor")
	var/obj/effect/fire/far = storey_fire_at(locate(6, 5, 1), 1)
	flames_spread(far)
	var/obj/effect/fire/edge = storey_fire_at(locate(7, 5, 1), 1)
	flames_check(!!edge, "it runs on along the floor")
	if (edge)
		flames_spread(edge)
	flames_check(!storey_fire_at(locate(8, 5, 1), 1) && !storey_fire_at(locate(9, 5, 1), 1), "a stone floor is a firebreak")
	var/obj/effect/fire/near_wall = storey_fire_at(locate(4, 5, 1), 1)
	flames_spread(near_wall)
	flames_check(!storey_fire_at(locate(3, 5, 1), 1) && !QDELETED(W), "a wall of the storey stops it")
	var/any_ground = FALSE
	for (var/obj/effect/fire/G in world)
		if (!G.storey_fitting)
			any_ground = TRUE
	flames_check(!any_ground, "an upstairs fire does not spread downward")

	// ---- burnt boards do not catch again ----
	flames_check(storey_fire_is_spent(T, 1), "boards that burnt are spent")
	qdel(storey_fire_at(T, 1))
	flames_check(!storey_fire_can_catch(T, 1), "a spreading fire cannot relight spent boards")
	var/obj/effect/fire/relit = new(T, 1)
	flames_check(!QDELETED(relit) && relit.storey_fitting == 1, "someone can still light them again")

	// ---- climbing ----
	flames_clear()
	var/obj/effect/fire/ground = new(T)
	flames_check(ground.storey_fitting == 0 && fire_reaches(down, ground) && !fire_reaches(up, ground), "a ground fire burns the room, not upstairs")
	var/obj/effect/fire/top = new(locate(4, 5, 1), 1)
	flames_check(storey_covered(ground) && !storey_covered(top), "the floor over a ground fire covers it from rain; the top floor is open to it")
	qdel(top)
	storey_fire_spent = null
	flames_spread(ground)
	flames_check(!!storey_fire_at(T, 1), "a ground fire climbs through wooden boards over it")
	flames_check(!QDELETED(ground) && storey_fire_at(T, 0) == ground, "the fires of two storeys share a tile")
	ground.burningproc_work()
	flames_check(!!storey_fire_at(T, 1) && !QDELETED(ground), "a burning pass leaves the fire of the other storey alone")
	var/obj/effect/fire/second = new(T)
	ground.burningproc_work()
	flames_check(QDELETED(second), "two fires of one storey still merge")
	flames_clear()
	var/turf/stone = locate(8, 5, 1)
	var/obj/effect/fire/under_stone = new(stone)
	flames_spread(under_stone)
	flames_check(!storey_fire_at(stone, 1), "a stone floor holds a fire below it down")

	// ---- the roof ----
	var/obj/roof/R = new(T)
	flames_clear()
	ground = new(T)
	F = new(T, 1)
	flames_check(!fire_reaches(R, ground) && fire_reaches(R, F), "the roof burns from the top storey, not through the floors")
	var/turf/open = locate(2, 9, 1)
	var/obj/roof/R2 = new(open)
	var/obj/effect/fire/hut = new(open)
	flames_check(fire_reaches(R2, hut), "a one-storey house still burns its roof")

	// ---- where a fire lands ----
	flames_clear()
	var/obj/effect/fire/high = new(T, 2)
	flames_check(!QDELETED(high) && high.storey_fitting == 1, "past its floor a fire falls to the next floor down")
	var/obj/effect/fire/street = new(locate(5, 2, 1), 1)
	flames_check(!QDELETED(street) && street.storey_fitting == 0, "with no floor under it, it falls to the ground")
	var/obj/effect/fire/in_wall = new(locate(3, 5, 1), 1)
	flames_check(QDELETED(in_wall), "no fire starts in a wall of the storey")
	flames_check(storey_fire_lit_from(T) == 0, "a fire nobody lit starts on the ground")

	// ---- cellars and crawlspaces ----
	flames_clear()
	var/turf/C1 = locate(5, 9, 1)
	var/turf/C2 = locate(6, 9, 1)
	var/obj/structure/loft/cellar/cellar = storey_cellar_lay(C1, -1)
	storey_cellar_lay(C2, -1)
	var/mob/living/simple_animal/storey_flames_probe/digger = flames_mob(C1, cellar)
	var/mob/living/simple_animal/storey_flames_probe/walker = flames_mob(C1)
	var/obj/effect/fire/below = new(C1, -1)
	flames_check(!QDELETED(below) && storey_of(below) == -1, "a fire lit in a cellar burns in the cellar")
	flames_check(fire_reaches(digger, below) && !fire_reaches(walker, below), "it burns the people in the cellar, not on the ground over it")
	flames_check(storey_covered(below), "rain does not reach a cellar fire")
	flames_spread(below)
	flames_check(!storey_fire_at(C1, 0) && !storey_fire_at(C2, -1), "earth holds a cellar fire: it neither climbs nor spreads")
	var/obj/effect/fire/earth = new(locate(9, 9, 1), -1)
	flames_check(QDELETED(earth) && !storey_fire_at(locate(9, 9, 1), 0), "no fire starts in solid earth, or on the ground over it")
	ignite_turf(C1, 5, 10, -1)
	flames_check(digger.burned > 0 && walker.burned == 0, "flames set in a cellar burn the people there only")
	var/was = walker.burned
	ignite_turf(locate(9, 9, 1), 5, 10, -1)
	flames_check(walker.burned == was, "flames aimed into solid earth burn nobody")
	ignite_turf(C1, 5, 10, 0)
	flames_check(walker.burned > 0, "flames on the ground still burn the people on it")

	// Firedamp in the cellar goes up from a fire there, not from one on the ground over it.
	flames_clear()
	var/obj/effect/mine_damp/damp = new(C1, "firedamp", -1)
	var/obj/effect/fire/over_damp = new(C1)
	flames_check(!damp.flame_here(), "a ground fire does not set off firedamp in the cellar under it")
	qdel(over_damp)
	below = new(C1, -1)
	flames_check(damp.flame_here(), "a fire in the cellar sets off firedamp there")
	qdel(damp)

	var/turf/crawl = locate(2, 2, 1)
	var/obj/structure/loft/crawlspace/slats = new(crawl)
	flames_check(slats.storey == -1 && slats.wooden, "fixture crawlspace")
	new /obj/structure/loft/crawlspace(locate(3, 2, 1))
	var/obj/effect/fire/under = new(crawl, -1)
	flames_spread(under)
	flames_check(!!storey_fire_at(crawl, 0), "a fire under the floorboards comes up into the room")
	flames_check(!!storey_fire_at(locate(3, 2, 1), -1), "and runs along under the boards")

	// ---- a rooftop burns like its roof ----
	flames_clear()
	var/turf/top_wood = locate(2, 10, 1)
	var/turf/top_clay = locate(3, 10, 1)
	new /obj/roof(top_wood)
	new /obj/roof/clay(top_clay)
	for (var/turf/top_turf in list(top_wood, top_clay))
		var/obj/structure/loft/built/roof_top/top_piece = new(top_turf)
		top_piece.storey = 1
		top_piece.hide_level = storey_hide_level(1)
		top_piece.invisibility = top_piece.hide_level
	flames_check(storey_fire_can_catch(top_wood, 1), "the rooftop of a wooden roof carries a fire")
	flames_check(!storey_fire_can_catch(top_clay, 1), "the rooftop of a clay roof is a firebreak")
	var/obj/effect/fire/on_clay = new(top_clay, 1)
	flames_check(!QDELETED(on_clay) && on_clay.storey_fitting == 1, "a fire can still be lit on a clay rooftop")
	for (var/obj/roof/top_roof in world)
		qdel(top_roof)

	// ---- no storeys at all: as before ----
	flames_clear()
	for (var/obj/structure/loft/P in world)
		qdel(P)
	loft_pieces = null
	var/obj/effect/fire/plain = new(locate(10, 10, 1), 1)
	flames_check(!QDELETED(plain) && plain.storey_fitting == 0 && fire_reaches(down, plain), "a world with no storeys burns as it always did")

/world/New()
	OpenPort("none")
	spawn(0)
		try
			storey_flames_run()
		catch (var/exception/probe_error)
			flames_check(FALSE, "exception [probe_error.name] [probe_error.file]:[probe_error.line]")
		text2file(json_encode(list("failures" = storey_flames_failures, "runtime_error" = storey_flames_runtime, "checks" = storey_flames_log.len, "log" = storey_flames_log)), "result.json")
		del(world)

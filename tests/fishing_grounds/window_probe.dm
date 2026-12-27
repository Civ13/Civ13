// Native check of the fishing window's rules (fishing_window.dm), without a client: the page's messages
// go straight to the window's procs.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	fps = 20
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/window_probe/New()
	map = src

var/window_failures = 0
var/window_runtime = FALSE

/proc/window_check(ok, label)
	if (!ok)
		window_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	window_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		makeDatumRefLists()
		initialize_chemical_reagents()
		movementMachine = new
		GLOB.nanomanager = new
		new /obj/map_metadata/window_probe
		window_river_case()
		window_empty_case()
		window_ice_case()
		window_plain_case()
		window_pool_case() // after some time has passed: a pool last fished at 0 counts as never fished
	catch (var/exception/e)
		window_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = window_failures, "runtime_error" = window_runtime)), "result.json")
	del(world)

/// A person with a baited rod beside open water at x, and their window.
/proc/window_at(x, bait = 2)
	fishing_grounds = list()
	var/turf/T = locate(x, 6, 1)
	T.ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
	T = locate(x, 6, 1)
	var/mob/living/human/H = new(get_step(T, SOUTH))
	H.hand = 0
	var/obj/item/weapon/fishing/modern/rod = new(H.loc)
	rod.bait_uses = bait
	window_check(H.put_in_r_hand(rod), "the rod is in hand")
	return new /datum/angling(H, rod, T, null)

/proc/window_river_case()
	var/datum/angling/A = window_at(3)
	var/mob/living/human/H = A.fisher
	var/datum/fishing_ground/G = A.ground()
	window_check(H.angling == A && A.goes_on(), "the fisher has a window that goes on")
	window_check(A.fish.len >= 1 && A.fish.len <= 5, "[A.fish.len] fish show at a chance of [A.chance()]%")
	var/list/data = A.window_data()
	var/list/shown = data["fish"]
	window_check(shown.len == A.fish.len && data["bait"] == 2 && data["stand"] == "bank", "the page gets the fish, the bait and the bank: [json_encode(data)]")

	var/list/one = A.fish[1]
	var/before = G.stock
	window_check(!A.hook(one["id"]), "no fish can be hooked before a cast")
	window_check(!A.land() && G.stock == before, "no fish can be landed without a hook")
	window_check(A.cast_line() && A.line.bait_uses == 1, "a cast takes one use of the bait")
	window_check(!A.cast_line() && A.line.bait_uses == 1, "a line that is out cannot be cast again")
	window_check(!A.hook("999"), "a fish that does not show cannot be hooked")
	window_check(A.hook(one["id"]), "a fish that shows can be hooked")
	window_check(!A.land() && G.stock == before, "a fish landed before it could tire gets away, and stays in the water")

	A.cast_line()
	A.hook(one["id"])
	A.hooked_at = world.time - A.fight_time(one)
	var/shown_before = A.fish.len
	var/obj/item/caught = A.land()
	window_check(istype(caught, one["path"]) && caught.loc == H, "the fish that was hooked is in the fisher's other hand")
	window_check(G.stock < before || fish_shoal_at(A.water), "it came out of the fishing ground")
	A.restock()
	window_check(A.fish.len == shown_before - 1, "no other fish swims up at once")
	A.next_fish = 0
	A.restock()
	window_check(A.fish.len >= shown_before - 1 && A.fish.len >= 1, "another one does after a while")

	A.line.bait_uses = 3
	A.cast_line()
	one = A.fish[1]
	A.hook(one["id"])
	A.snap()
	window_check(!A.hooked && !A.line_out && !A.line.bait_uses, "a snapped line loses the fish and the bait")

	H.loc = locate(12, 12, 1)
	window_check(!A.goes_on(), "walking off ends it")
	A.beat()
	window_check(QDELETED(A) && !H.angling, "and the window is gone")

/// Bait brings more fish; a ground with nothing left shows none.
/proc/window_empty_case()
	var/datum/angling/A = window_at(6, 0)
	var/bare = A.chance()
	A.line.bait_uses = 1
	window_check(A.chance() > bare, "bait raises the chance from [bare]% to [A.chance()]%")
	var/datum/fishing_ground/G = A.ground()
	G.stock = 0
	A.restock()
	window_check(fish_shoal_at(A.water) || !A.fish.len, "a fished out ground shows no fish")
	qdel(A)

/proc/window_ice_case()
	fishing_grounds = list()
	var/turf/T = locate(9, 6, 1)
	T.ChangeTurf(/turf/floor/beach/water/ice, FALSE, FALSE)
	T = locate(9, 6, 1)
	var/obj/structure/ice_hole/hole = new(T)
	var/mob/living/human/H = new(get_step(T, SOUTH))
	H.hand = 0
	var/obj/item/weapon/fishing/modern/rod = new(H.loc)
	H.put_in_r_hand(rod)
	var/datum/angling/A = new(H, rod, T, hole)
	var/list/data = A.window_data()
	window_check(A.goes_on() && A.fish.len && data["stand"] == "ice", "a hole in the ice has a window of its own")
	hole.cut_at = trap_minutes_text(trap_now_minutes() - 21)
	window_check(!A.goes_on(), "it ends when the hole freezes over")
	qdel(A)

/proc/window_pool_case()
	var/turf/T = locate(3, 10, 1)
	var/obj/structure/sink/puddle/nomosquitoes/cave/pool = new(T)
	var/mob/living/human/H = new(get_step(T, SOUTH))
	H.hand = 0
	var/obj/item/weapon/fishing/modern/rod = new(H.loc)
	H.put_in_r_hand(rod)
	var/datum/angling/A = new(H, rod, T, pool)
	var/held = pool.cave_fish_left()
	var/list/data = A.window_data()
	window_check(A.goes_on() && A.fish.len >= 1 && A.fish.len <= held && data["water"] == "cave", "an underground pool shows [A.fish.len] of its [held] fish")
	var/list/one = A.fish[1]
	A.cast_line()
	A.hook(one["id"])
	A.hooked_at = world.time - A.fight_time(one)
	var/obj/item/caught = A.land()
	window_check(istype(caught, /obj/item/weapon/reagent_containers/food/snacks/rawfish/cave) && pool.cave_fish_left() == held - 1, "a blind fish leaves the pool")
	qdel(A)

/// Somebody without a window waits for a bite, as does whoever picks it in the window.
/proc/window_plain_case()
	var/datum/angling/A = window_at(9)
	var/mob/living/human/H = A.fisher
	var/obj/item/weapon/fishing/rod = A.line
	var/turf/floor/beach/water/water = A.water
	window_check(!angling_window_for(H), "a person nobody plays has no window")
	A.cast_line()
	A.line_in()
	window_check(rod.bait_uses == 1, "a use of the bait is left")
	A.sit_and_wait()
	window_check(!QDELETED(A) && !A.waiting && A.news && !rod.bait_uses, "sitting and waiting is a plain cast: [A.news]")
	qdel(A)
	rod.bait_uses = 2
	H.drop_l_hand()
	water.fish_cast(rod, H)
	window_check(!H.angling && !H.ocean_fishing && rod.bait_uses == 1, "without a window the cast is the plain one")

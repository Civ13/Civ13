// Probe: storey reach for slice 10 call sites (coin_mint, bathtubs, searchlight, dog).
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/s10p/New()
	map = src

/mob/living/human/s10p/human_subtile_authority(client/owner)
	return TRUE

var/list/s10p_log = list()

/proc/s10p_check(ok, label)
	s10p_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/s10p_human(x, y)
	var/mob/living/human/s10p/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/s10p_run()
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
	map = new /obj/map_metadata/s10p
	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	new /obj/structure/loft(locate(6, 5, 1))
	var/mob/living/human/s10p/up = s10p_human(5, 5)
	up.loft_floor = L1
	var/mob/living/human/s10p/down = s10p_human(5, 6)
	// storey_of filter: anvil on the ground under a loft person.
	var/obj/structure/anvil/AV = new(locate(6, 5, 1))
	s10p_check(mint_anvil_near(down) == AV, "mint_anvil_ground_ok")
	s10p_check(!mint_anvil_near(up), "mint_anvil_refused_from_loft")
	// storey filter: bathtub under the loft.
	var/obj/structure/shower/bathtub/T = new(locate(6, 5, 1))
	s10p_check(T.near_tub(down), "tub_ground_ok")
	s10p_check(!T.near_tub(up), "tub_refused_from_loft")
	// loft_reach_refused in a src-in-range verb.
	var/obj/structure/searchlight/SL = new(locate(6, 5, 1))
	SL.dir = NORTH
	usr = up
	SL.turn_searchlight()
	s10p_check(SL.dir == NORTH, "searchlight_refused_from_loft")
	usr = down
	SL.turn_searchlight()
	s10p_check(SL.dir != NORTH, "searchlight_ground_ok")
	// within_reach: dog bite.
	var/mob/living/simple_animal/complex_animal/dog/D = new(locate(5, 6, 1))
	D.stat = CONSCIOUS
	D.resting = FALSE
	D.next_shred = 0
	var/b = up.getBruteLoss()
	D.shred(up)
	s10p_check(up.getBruteLoss() == b, "dog_cannot_bite_loft")
	D.next_shred = 0
	var/mob/living/human/s10p/near = s10p_human(4, 6)
	b = near.getBruteLoss()
	D.shred(near)
	s10p_check(near.getBruteLoss() > b, "dog_bites_ground")

/world/New()
	OpenPort("none")
	var/error = null
	try
		s10p_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("failures" = error ? 1 : 0, "runtime_error" = error, "checks" = s10p_log.len, "log" = s10p_log)), "result.json")
	del(world)

// Storey reach probe for slice 15: martial company (within_reach) and the
// horse gin sweep (storey_out_of_reach filter) across a loft floor.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf/floor/plating/srs15_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/srs15_probe/New()
	map = src

/turf/floor/plating/srs15_probe

/mob/living/human/srs15/martial_company_present(mob/living/human/other)
	return TRUE

var/srs15_checks = 0
var/list/srs15_fails = list()

/proc/srs15_assert(ok, label)
	srs15_checks++
	if (!ok)
		srs15_fails += label

/proc/srs15_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/srs15_probe
	var/obj/structure/loft_stairs/S = new(locate(10, 10, 1))
	S.dir = NORTH
	for (var/x = 8 to 12)
		for (var/y = 11 to 13)
			new /obj/structure/loft(locate(x, y, 1))
	var/obj/structure/loft/L = loft_at(locate(10, 12, 1))

	// within_reach: martial company across the floor.
	var/mob/living/human/srs15/a = new(locate(10, 12, 1))
	var/mob/living/human/srs15/b = new(locate(11, 12, 1))
	a.stat = CONSCIOUS
	b.stat = CONSCIOUS
	a.martial_school = "hard_hand"
	b.martial_school = "hard_hand"
	srs15_assert(a.martial_partner_ok(b), "martial_same_storey_ok")
	b.loft_board(L)
	srs15_assert(storey_of(b) == 1, "b_on_loft")
	srs15_assert(!a.martial_partner_ok(b), "martial_not_through_the_floor")

	// storey filter: a horse up on the loft does not turn a gin below.
	var/obj/structure/workshop_machine/mover/horse_gin/G = new(locate(9, 12, 1))
	var/mob/living/simple_animal/horse/H = new(locate(10, 12, 1))
	H.loft_floor = L
	H.invisibility = storey_hide_level(1)
	srs15_assert(storey_of(H) == 1, "horse_on_loft")
	srs15_assert(G.idle_reason() != null, "gin_ignores_horse_upstairs")
	H.loft_floor = null
	H.invisibility = 0
	srs15_assert(G.idle_reason() == null, "gin_turned_by_horse_below")

/world/New()
	OpenPort("none")
	var/error = null
	try
		srs15_run()
	catch (var/exception/E)
		error = "[E.name] ([E.file]:[E.line])"
	if (!error && srs15_fails.len)
		error = jointext(srs15_fails, ", ")
	text2file(json_encode(list("checks" = srs15_checks, "failures" = (error ? 1 : 0), "error" = error)), "result.json")
	del(world)

// Check that rendering beeswax stops if the workpiece changes hands.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/render_comb_probe/New()
	map = src

var/render_comb_checks = 0
var/render_comb_failures = 0
var/render_comb_runtime = FALSE

/proc/render_comb_check(condition, label)
	render_comb_checks++
	if (!condition)
		render_comb_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	render_comb_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.dir_set_event = new
		movementMachine = new
		new /obj/map_metadata/render_comb_probe
		render_comb_cases()
	catch(var/exception/e)
		render_comb_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = render_comb_checks, "failures" = render_comb_failures, "runtime_error" = render_comb_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/render_comb_cases()
	var/turf/T = locate(4, 4, 1)
	var/mob/living/human/H = new(T)
	var/mob/living/human/recipient = new(T)
	var/obj/item/weapon/flame/candle/flame = new(T)
	flame.lit = TRUE
	var/obj/item/weapon/crushed_comb/comb = new(T)
	render_comb_check(H.put_in_active_hand(flame) && H.put_in_inactive_hand(comb), "the beekeeper holds a lit candle and a crushed comb")
	spawn(5)
		render_comb_check(!H.may_do_after && H.drop_from_inventory(comb) && recipient.put_in_active_hand(comb), "another player picks up the comb while the beekeeper warms it")
	comb.attackby(flame, H)
	render_comb_check(!QDELETED(comb) && recipient.get_active_hand() == comb && !(locate(/obj/item/weapon/beeswax) in H), "rendering cannot take the comb out of someone else's hand")
	qdel(comb)

	comb = new(T)
	render_comb_check(H.put_in_inactive_hand(comb), "another comb fits in the beekeeper's free hand")
	comb.attackby(flame, H)
	render_comb_check(QDELETED(comb) && (locate(/obj/item/weapon/beeswax) in H), "rendering wax from a comb kept in hand succeeds")

	var/obj/item/weapon/beeswax/wax = locate(/obj/item/weapon/beeswax) in H
	qdel(wax)
	comb = new(T)
	render_comb_check(H.put_in_inactive_hand(comb), "a no-drop comb starts in the beekeeper's hand")
	comb.nodrop = TRUE
	comb.attackby(flame, H)
	render_comb_check(!QDELETED(comb) && H.get_inactive_hand() == comb && !(locate(/obj/item/weapon/beeswax) in H), "rendering cannot consume a comb the beekeeper cannot release")
	comb.nodrop = FALSE
	qdel(comb)

	comb = new(T)
	comb.attackby(flame, H)
	render_comb_check(QDELETED(comb) && (locate(/obj/item/weapon/beeswax) in H), "using a candle on a comb on the ground still works")

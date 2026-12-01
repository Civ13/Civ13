// Native limber probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/limber.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/limber_probe/New()
	map = src
/mob/living/human/limber_probe
	var/obj/item/probe_hand = null
/mob/living/human/limber_probe/New()
	icon_update = FALSE
	return
/mob/living/human/limber_probe/get_active_hand()
	return probe_hand
/mob/living/human/limber_probe/get_inactive_hand()
	return null
/mob/living/human/limber_probe/restrained()
	return FALSE
/mob/living/human/limber_probe/put_in_hands(obj/item/W)
	return FALSE
var/limber_p_failures = 0
var/limber_p_runtime_error = FALSE
/proc/limber_p_check(condition, label)
	if (!condition)
		limber_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	limber_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		movementMachine = new
		new /obj/map_metadata/limber_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		limber_p_checks()
	catch(var/exception/e)
		limber_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = limber_p_failures, "runtime_error" = limber_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/limber_p_person(name, ckey, x)

/proc/limber_p_checks()
	var/obj/structure/closet/crate/cart/limber/L = new(locate(10, 10, 1))
	var/obj/structure/cannon/C = new(locate(11, 11, 1))
	var/obj/structure/cannon/modern/naval/n150/Ship = new(locate(20, 20, 1))
	var/obj/structure/cannon/mortar/Mortar = new(locate(20, 25, 1))
	limber_p_check(limberable_gun(C) && limberable_gun(new /obj/structure/cannon/hooped(locate(25, 5, 1))), "field cannons go on a limber")
	limber_p_check(!limberable_gun(Ship) && !limberable_gun(Mortar), "ship guns and mortars do not")
	var/empty_load = L.cart_load()
	C.forceMove(locate(15, 15, 1))
	limber_p_check(findtext(L.limber_refusal(C), "next to"), "a gun must stand next to the limber")
	C.forceMove(locate(11, 11, 1))
	limber_p_check(isnull(L.limber_refusal(C)) && L.limber_up(C), "a field gun next to it limbers up")
	limber_p_check(C.loc == L && L.limbered_gun() == C && L.icon_state == "limber_hooked", "the gun rides on the limber")
	limber_p_check(L.cart_load() == empty_load + 80, "the gun adds its weight to the load")
	var/obj/structure/cannon/Second = new(locate(9, 10, 1))
	limber_p_check(findtext(L.limber_refusal(Second), "already carries"), "a limber carries one gun")
	qdel(Second)
	limber_p_check(!L.open() && C.loc == L, "a limber never opens and never drops its gun")

	var/mob/living/simple_animal/horse/mare = new(locate(9, 10, 1))
	limber_p_check(L.hitch_to(mare) && L.dir == WEST, "a limber hitches behind a horse like a cart")
	mare.forceMove(locate(8, 10, 1))
	limber_p_check(L.loc == locate(9, 10, 1) && C.loc == L, "the team draws the limbered gun")
	limber_p_check(mare.hitch_drag() > 0, "the limbered gun slows the horse")

	limber_p_check(isnull(L.unlimber_refusal()) && L.unlimber() == C, "the gun unlimbers")
	limber_p_check(C.loc == locate(10, 10, 1) && C.dir == EAST && C.anchored && L.icon_state == "limber", "it is set down behind the limber, muzzle away from the team, braced")
	limber_p_check(findtext(L.unlimber_refusal(), "no gun"), "an empty limber has nothing to unlimber")
	C.forceMove(locate(10, 11, 1))
	L.limber_up(C)
	var/obj/structure/barricade/wall = new /obj/structure/barricade(locate(10, 10, 1))
	wall.density = TRUE
	limber_p_check(findtext(L.unlimber_refusal(), "no room"), "a gun needs room behind the limber")
	qdel(wall)
	qdel(L)
	limber_p_check(C.loc == locate(9, 10, 1) && C.anchored, "a destroyed limber leaves its gun on the ground")

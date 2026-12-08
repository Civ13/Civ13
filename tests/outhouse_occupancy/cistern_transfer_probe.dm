// Exercise the real cistern attack and retrieval paths with held inventory.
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

/obj/map_metadata/cistern_transfer_probe/New()
	map = src

var/cistern_transfer_checks = 0
var/cistern_transfer_failures = 0
var/cistern_transfer_runtime = FALSE

/proc/cistern_transfer_check(condition, label)
	cistern_transfer_checks++
	if (!condition)
		cistern_transfer_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	cistern_transfer_runtime = TRUE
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
		new /obj/map_metadata/cistern_transfer_probe
		cistern_transfer_cases()
		cistern_dismantle_cases()
		cistern_occupied_outhouse_case()
	catch(var/exception/e)
		cistern_transfer_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = cistern_transfer_checks, "failures" = cistern_transfer_failures, "runtime_error" = cistern_transfer_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/cistern_transfer_cases()
	var/turf/site = locate(4, 4, 1)
	var/obj/structure/toilet/T = new(site)
	var/mob/living/human/H = new(locate(4, 3, 1))
	var/obj/item/weapon/paper/letter = new(get_turf(H))
	var/obj/item/weapon/paper/unheld = new(get_turf(H))
	var/obj/item/weapon/paper/other_hand = new(get_turf(H))
	T.open = FALSE
	T.cistern = TRUE
	T.update_icon()
	letter.info = "Keep this note intact."
	cistern_transfer_check(H.put_in_active_hand(letter) && H.put_in_inactive_hand(other_hand), "the player holds two letters")
	letter.nodrop = TRUE
	T.attackby(letter, H)
	cistern_transfer_check(letter.loc == H && H.get_active_hand() == letter && !(letter in T.contents) && T.w_items == 0, "a protected letter stays in hand and uses no capacity")
	letter.nodrop = FALSE
	if (letter.loc != H)
		letter.forceMove(get_turf(H))
		cistern_transfer_check(H.get_active_hand() == letter || H.put_in_active_hand(letter), "recover the baseline test item")
		T.w_items = 0
	T.attackby(unheld, H)
	cistern_transfer_check(unheld.loc == get_turf(H) && H.get_active_hand() == letter && H.get_inactive_hand() == other_hand && T.w_items == 0, "a cistern cannot take a loose object or release a held one")
	if (unheld.loc != get_turf(H))
		unheld.forceMove(get_turf(H))
		T.w_items = 0
	if (H.get_active_hand() != letter)
		H.put_in_active_hand(letter)
	T.attackby(letter, H)
	cistern_transfer_check(letter.loc == T && !H.get_active_hand() && H.get_inactive_hand() == other_hand && T.w_items == letter.w_class, "normal stowing moves the exact letter and leaves the other hand alone")
	T.attack_hand(H)
	cistern_transfer_check(letter.loc == H && H.get_active_hand() == letter && H.get_inactive_hand() == other_hand && T.w_items == 0 && letter.info == "Keep this note intact.", "normal retrieval returns the same letter and frees the space")
	T.w_items = 5
	T.attackby(letter, H)
	cistern_transfer_check(letter.loc == H && H.get_active_hand() == letter && T.w_items == 5, "a full cistern still leaves the item in hand")

// The player takes a porcelain fixture down for renovation; its hidden
// compartment is ordinary storage and should not take documents with it.
/proc/cistern_dismantle_cases()
	var/turf/site = locate(6, 4, 1)
	var/mob/living/human/H = new(locate(6, 3, 1))
	var/obj/structure/toilet/T = new(site)
	T.open = FALSE
	T.cistern = TRUE
	var/obj/item/weapon/paper/letter = new(get_turf(H))
	var/obj/item/weapon/hammer/hammer = new(get_turf(H))
	letter.info = "Renovation notes."
	cistern_transfer_check(H.put_in_active_hand(letter), "the renovator holds the document")
	T.attackby(letter, H)
	cistern_transfer_check(letter.loc == T, "the document stays in the cistern while the fixture is installed")
	cistern_transfer_check(H.put_in_active_hand(hammer), "the renovator holds the hammer")
	T.attackby(hammer, H)
	cistern_transfer_check(QDELETED(T) && H.get_active_hand() == hammer, "hammer dismantles the fixture and stays in the player's hand")
	cistern_transfer_check(!QDELETED(letter) && letter.loc == site && letter.info == "Renovation notes.", "dismantling drops the original cistern document intact on the fixture tile")

/proc/cistern_occupied_outhouse_case()
	var/turf/site = locate(2, 4, 1)
	var/mob/living/human/H = new(locate(2, 3, 1))
	var/mob/living/human/visitor = new(site)
	var/obj/structure/toilet/outhouse/O = new(site)
	var/obj/item/weapon/hammer/hammer = new(get_turf(H))
	O.attack_hand(H)
	O.attack_hand(H)
	cistern_transfer_check(visitor.loc == O && H.put_in_active_hand(hammer), "the closed outhouse holds the visitor before renovation")
	if (visitor.loc != O)
		return
	O.attackby(hammer, H)
	cistern_transfer_check(!QDELETED(O) && !QDELETED(visitor) && visitor.loc == O, "the fixture stays intact while occupied")
	if (QDELETED(O))
		return
	O.attack_hand(H)
	cistern_transfer_check(visitor.loc == site, "the visitor can exit normally")
	O.attackby(hammer, H)
	cistern_transfer_check(QDELETED(O) && !QDELETED(visitor) && visitor.loc == site, "the empty outhouse can be dismantled without affecting the visitor")

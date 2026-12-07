// Interrupting a bell stand craft returns the whole copper stack.
/world
	hub = ""
	hub_password = ""
	maxx = 14
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/craft_refund_probe/New()
	map = src

var/craft_refund_probe_checks = 0
var/craft_refund_probe_failures = 0
var/craft_refund_probe_runtime_error = FALSE

/proc/craft_refund_probe_check(condition, label)
	craft_refund_probe_checks++
	if (!condition)
		craft_refund_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	craft_refund_probe_runtime_error = TRUE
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
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/craft_refund_probe
		craft_refund_probe_cases()
	catch(var/exception/e)
		craft_refund_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = craft_refund_probe_checks, "failures" = craft_refund_probe_failures, "runtime_error" = craft_refund_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/craft_refund_probe_cases()
	var/recipe_type = /obj/structure/bell_stand
	basic_crafting_recipes += "[recipe_type]" // Setup only: skip the research unlock in this isolated world.
	var/datum/stack_recipe/R = new("bell stand", recipe_type, 3, 1, 1, 20)
	craft_refund_probe_bell(R, 2, 7, FALSE, TRUE)
	craft_refund_probe_bell(R, 4, 0, FALSE, TRUE)
	craft_refund_probe_bell(R, 6, 49, TRUE, TRUE)
	craft_refund_probe_bell(R, 8, 0, FALSE, FALSE)

/proc/craft_refund_probe_bell(datum/stack_recipe/R, x, existing, full_hands, cancel)
	var/turf/start = locate(x, 2, 1)
	var/turf/finish = locate(x, cancel ? 3 : 2, 1)
	var/mob/living/human/H = new(start)
	H.hand = 0
	var/obj/item/stack/material/woodplank/W = new(start, 8, FALSE)
	var/obj/item/stack/material/copper/C = new(start, 3, FALSE)
	var/obj/item/stack/material/copper/pile
	if (existing)
		pile = new(finish, existing, FALSE)
	craft_refund_probe_check(H.put_in_r_hand(W) && H.put_in_l_hand(C) && H.get_active_hand() == W, "wood and copper start in the builder's hands")
	if (cancel)
		spawn(3)
			craft_refund_probe_check(!H.may_do_after && QDELETED(C) && !H.l_hand, "all three copper were booked before the build was interrupted")
			if (full_hands)
				H.put_in_l_hand(new /obj/item(finish))
			H.forceMove(finish)
	W.produce_recipe(R, 1, H, null, TRUE)
	if (!cancel)
		craft_refund_probe_check(W.amount == 5 && !H.l_hand && (locate(/obj/structure/bell_stand) in start), "normal craft uses three wood and three copper and makes one stand")
		return
	var/total = 0
	var/within_cap = TRUE
	for (var/obj/item/stack/material/copper/nearby in finish)
		total += nearby.amount
		if (nearby.amount > nearby.max_amount)
			within_cap = FALSE
	var/obj/item/stack/material/copper/refund = H.l_hand
	if (istype(refund))
		total += refund.amount
	craft_refund_probe_check(total == existing + 3 && within_cap, "refund keeps all copper without overfilling a stack (started with [existing] on floor)")
	craft_refund_probe_check(full_hands ? !istype(refund) : (istype(refund) && refund.amount == 3 && (!pile || pile.amount == existing)), "refund uses the free hand or leaves the items on the builder's tile")
	craft_refund_probe_check(W.amount == 8 && !(locate(/obj/structure/bell_stand) in start) && !(locate(/obj/structure/bell_stand) in finish) && !H.craft_secondary_takes, "interrupted craft leaves wood intact, makes no stand, and clears the refund")

// Isolated test of the real secondary clothing action, including its wait.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 4
	maxy = 4
	maxz = 1

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/client/New()
	del(src)

/obj/map_metadata/clothing_rags_probe/New()
	return

/mob/living/human/clothing_rags_probe
	var/refuse_left_rags = FALSE
	var/refuse_right_rags = FALSE

/mob/living/human/clothing_rags_probe/New()
	species = new /datum/species/human

/mob/living/human/clothing_rags_probe/update_icons()
	return

/mob/living/human/clothing_rags_probe/put_in_l_hand(obj/item/W)
	if (refuse_left_rags && istype(W, /obj/item/stack/material/rags))
		return FALSE
	return ..()

/mob/living/human/clothing_rags_probe/put_in_r_hand(obj/item/W)
	if (refuse_right_rags && istype(W, /obj/item/stack/material/rags))
		return FALSE
	return ..()

var/rag_failures = 0
var/rag_runtime_error = FALSE

/world/Error(exception/e)
	rag_runtime_error = TRUE
	world.log << "[e] [e.file]:[e.line]"

/proc/rag_check(condition, label)
	if (!condition)
		rag_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new /decl/observ/moved
		GLOB.dir_set_event = new /decl/observ/dir_set
		GLOB.destroyed_event = new /decl/observ/destroyed
		GLOB.name_set_event = new /decl/observ/name_set
		map = new /obj/map_metadata/clothing_rags_probe
		rag_probe()
	catch (var/exception/e)
		rag_check(FALSE, "[e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = rag_failures, "runtime_error" = rag_runtime_error, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/rag_probe()
	var/turf/T = locate(2, 2, 1)
	var/mob/living/human/clothing_rags_probe/H = new(T)
	H.hand = TRUE
	var/obj/item/other = new(T)
	var/obj/item/stack/material/rags/loose = new(T, 7, FALSE)
	var/obj/item/clothing/suit/C = new(T)
	if (!H.put_in_l_hand(C) || !H.put_in_r_hand(other))
		throw EXCEPTION("cannot prepare the player's hands")
	C.secondary_attack_self(H)
	var/obj/item/stack/material/rags/result = H.l_hand
	rag_check(istype(result) && result.amount == 4 && QDELETED(C), "four rags replace the torn suit in the same hand")
	rag_check(H.r_hand == other && loose.amount == 7, "the off hand and existing ground stack are untouched")
	qdel(result)
	qdel(other)
	qdel(loose)

	H.refuse_left_rags = TRUE
	C = new(T)
	H.put_in_l_hand(C)
	C.secondary_attack_self(H)
	result = H.r_hand
	rag_check(istype(result) && result.amount == 4 && !H.l_hand && QDELETED(C), "a usable off hand catches the rags")
	qdel(result)

	H.refuse_right_rags = TRUE
	C = new(T)
	H.put_in_l_hand(C)
	C.secondary_attack_self(H)
	result = locate() in T
	rag_check(istype(result) && result.amount == 4 && !H.l_hand && !H.r_hand && QDELETED(C), "the full yield stays on the floor only if neither hand can take it")
	qdel(result)

	C = new(T)
	H.put_in_l_hand(C)
	spawn(2)
		H.hand = FALSE
	C.secondary_attack_self(H)
	rag_check(!QDELETED(C) && H.l_hand == C && !(locate(/obj/item/stack/material/rags) in T), "switching hands during the action leaves the clothes intact and creates no rags")

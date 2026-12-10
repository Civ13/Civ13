// Headless probe for crafting from nearby containers, the parts cabinet and the agent's view of storage.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/craft_storage/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/mob/living/human/cstore_probe/New()
	species = new /datum/species/human
	return
/mob/living/human/cstore_probe/update_icons()
	return
/obj/structure/storage_container/basket/cstore_locked/storage_access_allowed(mob/user)
	return FALSE

var/cstore_failures = 0
var/cstore_runtime_error = FALSE
/proc/cstore_check(condition, label)
	if (!condition)
		cstore_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	cstore_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		if (!GLOB.nanomanager)
			GLOB.nanomanager = new
		cstore_checks()
	catch(var/exception/e)
		cstore_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = cstore_failures, "runtime_error" = cstore_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/cstore_checks()
	var/turf/here = locate(5, 5, 1)
	var/mob/living/human/cstore_probe/H = new(here)
	var/mob/living/human/cstore_probe/other = new(locate(1, 1, 1))

	// The parts cabinet keeps parts and nothing else.
	var/obj/structure/storage_container/parts_cabinet/cab = new(locate(6, 5, 1))
	var/obj/item/machine_part/gear/gear = new(locate(6, 5, 1), "iron")
	var/obj/item/pebble = new /obj/item(locate(6, 5, 1))
	pebble.name = "pebble"
	cstore_check(cab.storage.can_be_inserted(gear, TRUE), "a parts cabinet takes a gear set")
	cstore_check(!cab.storage.can_be_inserted(pebble, TRUE), "but not a pebble")
	var/obj/item/stack/wooden_dowels/dowels = new(locate(6, 5, 1))
	dowels.amount = 5
	cstore_check(cab.storage.can_be_inserted(dowels, TRUE), "and takes wooden dowel sets")
	cab.storage.handle_item_insertion(gear, TRUE)
	cab.storage.handle_item_insertion(dowels, TRUE)
	cab.update_icon()
	cstore_check(gear.loc == cab.storage && cab.icon_state == "parts_cabinet_full", "a stocked cabinet shows its full sprite")
	var/list/kinds = cab.parts_cabinet_kinds()
	cstore_check(kinds.len == 2, "the dispenser lists each kind once ([kinds.len])")

	// Reach: the cabinet beside you counts, even for parts you never put in (its drawers are labelled).
	cstore_check(cab.storage in craft_storage_holders(H), "a cabinet beside you is a crafting container")
	cstore_check(craft_storage_holder_of(H, gear) == cab.storage, "its gear set is usable for crafting")
	var/list/candidates = craft_need_candidates(H)
	cstore_check((gear in candidates) && (dowels in candidates), "hand crafting candidates include the cabinet's parts")
	cstore_check(craft_need_items(/obj/item/machine_part/gear, 1, candidates), "a recipe's gear set input is met from the cabinet")

	// A basket only offers what this character has seen in it.
	var/obj/structure/storage_container/basket/B = new(locate(4, 5, 1))
	var/obj/item/stack/material/wood/logs = new(locate(4, 5, 1))
	logs.amount = 10
	logs.recipes = list("headless placeholder") // the real list is picked per user when a menu opens
	B.storage.handle_item_insertion(logs, TRUE)
	cstore_check(logs.loc == B.storage, "logs go in a basket")
	cstore_check(!craft_storage_holder_of(H, logs), "logs someone else stored, never seen, do not count")
	storage_mark_seen(logs, H)
	cstore_check(craft_storage_holder_of(H, logs) == B.storage, "once seen they do")
	cstore_check(logs in H.crafting_stacks_within_reach(), "the Crafting window lists the stored logs")
	cstore_check(logs.crafting_window_reachable(H) && !logs.crafting_stack_accessible(H), "reachable for the window, but not craftable until taken out")

	// Locked and far containers never count.
	var/obj/structure/storage_container/basket/cstore_locked/L = new(locate(5, 6, 1))
	var/obj/item/machine_part/spring/spring = new(locate(5, 6, 1), "iron")
	L.storage.handle_item_insertion(spring, TRUE)
	storage_mark_seen(spring, H)
	cstore_check(!(L.storage in craft_storage_holders(H)) && !craft_storage_holder_of(H, spring), "a locked container is out of reach")
	var/obj/structure/storage_container/parts_cabinet/far = new(locate(10, 10, 1))
	var/obj/item/machine_part/shaft/shaft = new(locate(10, 10, 1), "iron")
	far.storage.handle_item_insertion(shaft, TRUE)
	cstore_check(!craft_storage_holder_of(H, shaft), "a cabinet across the room is out of reach")
	cstore_check(!craft_storage_holder_of(other, gear), "and nobody else's reach covers this cabinet")

	// Paying from storage: a stack pays in place, a whole part leaves its drawer.
	cstore_check(craft_storage_use_stack(dowels, 2) && dowels.amount == 3 && dowels.loc == cab.storage, "dowels are paid from the drawer")
	craft_storage_spend(H, gear)
	cstore_check(QDELETED(gear) && !(gear in cab.storage.contents), "a spent gear set is gone from the drawer")

	// Into a hand and back.
	cstore_check(craft_storage_take_to_hand(H, logs) && (H.l_hand == logs || H.r_hand == logs), "stored logs come out into a free hand")
	cstore_check(logs.crafting_stack_accessible(H), "and are craftable there")
	cstore_check(craft_storage_put_back(H, logs, B.storage) && logs.loc == B.storage && !H.l_hand && !H.r_hand, "and go straight back")

	// Handles count from storage, and are taken out when used.
	var/obj/item/weapon/material/handle/handle = new(locate(6, 5, 1), "wood")
	cab.storage.handle_item_insertion(handle, TRUE)
	cstore_check(crafting_handle_on(H) == handle, "a handle in the cabinet counts for a hafted tool")
	crafting_handle_release(H, handle)
	cstore_check(handle.loc == here, "and is taken out of the drawer when the tool is made")

	// What an agent sees: a container's known contents, and a click that takes one out.
	var/obj/item/machine_part/bearing/bush = new(locate(6, 5, 1), "iron")
	cab.storage.handle_item_insertion(bush, TRUE)
	var/list/rows = agent_known_contents(H, agent_storage_holder(cab))
	var/listed = FALSE
	for (var/list/row in rows)
		if (row["ref"] == agent_ref(bush))
			listed = TRUE
	cstore_check(listed, "an agent's observation lists the cabinet's bushing")
	cstore_check(!length(agent_known_contents(H, agent_storage_holder(L))), "and nothing of a locked basket")
	cstore_check(agent_structure_storage_click(H, bush), "a click on it with an empty hand takes it from the cabinet")
	cstore_check(!agent_structure_storage_click(H, shaft), "but not from a cabinet across the room")

	// A bench next to the cabinet reaches it even when the worker stands on the far side.
	var/obj/structure/component_workbench/joiner/J = new(locate(7, 5, 1))
	var/mob/living/human/cstore_probe/W = new(locate(8, 5, 1))
	cstore_check(!(cab.storage in craft_storage_holders(W)) && (cab.storage in craft_storage_holders(W, J)), "a bench reaches the storage beside it")

	// The workbench must leave items alone when the worker's free hook cannot grip them.
	var/obj/item/organ/external/hook = W.prosthesis_free_stump("r_hand")
	hook.prosthesis = TRUE
	hook.prosthesis_type = "hook"
	var/obj/item/held = new /obj/item(get_turf(W))
	cstore_check(W.put_in_l_hand(held) && W.prosthetic_grip("r_hand") == "hook", "the worker has only a right hook free")
	var/obj/structure/storage_container/basket/bench_basket = new(locate(8, 6, 1))
	var/obj/item/weapon/pen/pen = new(get_turf(bench_basket))
	bench_basket.storage.handle_item_insertion(pen, TRUE)
	storage_mark_seen(pen, W)
	cstore_check(craft_storage_holder_of(W, pen, J) == bench_basket.storage, "the workbench sees the pen in the basket")
	cstore_check(J.load_from_storage(W) == 1 && dowels.loc == J && dowels.amount == 3, "the hook loads the cabinet's dowels with their count intact")
	cstore_check(pen.loc == bench_basket.storage, "a pen the hook cannot grip stays in its basket (on the floor: [isturf(pen.loc)])")
	cstore_check(W.l_hand == held && !W.r_hand, "loading does not disturb the worker's held item")

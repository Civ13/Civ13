// Run: python3 tests/ecology_spawning/run_linux.py . tests/earmuff_muffling/paired_removal.dm 150
// Exercise the worn item's normal drag and click handlers against real ear slots.
/world
	hub = ""
	hub_password = ""
	maxx = 9
	maxy = 9
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/ear_drag_probe/New()
	map = src

var/ear_drag_checks = 0
var/ear_drag_failures = 0
var/ear_drag_runtime_error = FALSE

/proc/ear_drag_check(condition, label)
	ear_drag_checks++
	if (!condition)
		ear_drag_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	ear_drag_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/ear_drag_pair(x, ear_slot, drag_proxy)
	var/mob/living/human/user = new(locate(x, 4, 1))
	user.hand = 0
	usr = user
	var/obj/item/clothing/ears/earmuffs/muffs = new
	var/other_slot = ear_slot == slot_l_ear ? slot_r_ear : slot_l_ear
	var/label = drag_proxy ? "opposite ear" : "main ear"
	ear_drag_check(user.put_in_r_hand(muffs) && user.equip_to_slot_if_possible(muffs, ear_slot), "[label]: equip the real earmuffs from the hand")
	var/obj/item/clothing/ears/offear/proxy = user.get_equipped_item(other_slot)
	ear_drag_check(istype(proxy) && !user.r_hand, "[label]: the opposite slot shows the pair's display item")
	if (!istype(proxy))
		return
	var/obj/item/dragged = drag_proxy ? proxy : muffs
	var/obj/screen/inventory/hand_slot = new("Right Hand", null, slot_r_hand, null, null, user)
	var/obj/item/occupied = new
	user.put_in_r_hand(occupied)
	dragged.MouseDrop(hand_slot)
	ear_drag_check(user.r_hand == occupied && user.get_equipped_item(ear_slot) == muffs && user.get_equipped_item(other_slot) == proxy, "[label]: a full hand leaves both ears alone")
	user.drop_r_hand()
	dragged.MouseDrop(hand_slot)
	ear_drag_check(user.r_hand == muffs && muffs.loc == user, "[label]: dragging the pair into a hand gives the real earmuffs")
	ear_drag_check(!user.l_ear && !user.r_ear && QDELETED(proxy), "[label]: removing the pair clears both ears and retires the display item")
	ear_drag_check(user.r_hand == muffs && user.equip_to_slot_if_possible(muffs, other_slot), "[label]: the same earmuffs can be equipped again in the other slot")
	usr = null

/proc/ear_drag_click_control()
	var/mob/living/human/user = new(locate(6, 4, 1))
	user.hand = 0
	usr = user
	var/obj/item/clothing/ears/earmuffs/muffs = new
	user.put_in_r_hand(muffs)
	user.equip_to_slot_if_possible(muffs, slot_l_ear)
	var/obj/item/clothing/ears/offear/proxy = user.r_ear
	proxy?.attack_hand(user)
	ear_drag_check(user.r_hand == muffs && !user.l_ear && !user.r_ear && QDELETED(proxy), "clicking the opposite ear still removes the real pair")
	usr = null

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
		new /obj/map_metadata/ear_drag_probe
		ear_drag_pair(2, slot_l_ear, FALSE)
		ear_drag_pair(4, slot_r_ear, TRUE)
		ear_drag_click_control()
	catch(var/exception/e)
		ear_drag_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = ear_drag_checks, "failures" = ear_drag_failures, "runtime_error" = ear_drag_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

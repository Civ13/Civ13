// Headless probe for the stack count shown on inventory slots (code/modules/storage_window/stack_count.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/stack_count/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 6
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/mob/living/human/stackcount_probe/New()
	species = new /datum/species/human
	return
/mob/living/human/stackcount_probe/update_icons()
	return

/obj/map_metadata/stackcount_probe/New()
	map = src

var/stackcount_failures = 0
var/stackcount_assertions = 0
var/stackcount_runtime_error = FALSE
/proc/stackcount_check(condition, label)
	stackcount_assertions++
	if (!condition)
		stackcount_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	stackcount_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		stackcount_text_checks()
		stackcount_badge_checks()
		stackcount_sweep_checks()
		stackcount_rope_pickup_checks()
		stackcount_passing_checks()
	catch(var/exception/e)
		stackcount_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = stackcount_assertions, "failures" = stackcount_failures, "runtime_error" = stackcount_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/stackcount_text_checks()
	stackcount_check(stack_count_text(2) == "2", "2 reads 2")
	stackcount_check(stack_count_text(50) == "50", "50 reads 50")
	stackcount_check(stack_count_text(9999) == "9999", "9999 keeps four figures")
	stackcount_check(stack_count_text(10000) == "10k", "10000 reads 10k")
	stackcount_check(stack_count_text(12999) == "12k", "12999 reads 12k")
	stackcount_check(stack_count_text(999999) == "999k", "999999 reads 999k")
	stackcount_check(stack_count_text(1000000) == "1m", "a million reads 1m")
	for (var/n in list(2, 50, 500, 2500, 9999, 10000, 999999, 1000000, 5000000000))
		stackcount_check(length(stack_count_text(n)) <= 4, "[n] fits four figures")
	// Every glyph a count can use is in the sheet, in both colours.
	var/list/states = icon_states('icons/mob/screen/stack_count.dmi')
	for (var/prefix in list("n", "f"))
		for (var/glyph in list("0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "k", "m"))
			stackcount_check("[prefix][glyph]" in states, "the sheet has [prefix][glyph]")

/proc/stackcount_badge_checks()
	var/turf/here = locate(3, 3, 1)
	var/obj/item/stack/material/stone/A = new(here, 50)
	var/obj/item/stack/material/stone/B = new(locate(4, 3, 1), 12)
	A.update_slot_count()
	stackcount_check(!A.slot_count_badge && !length(A.vis_contents), "a stack on the ground shows no number")

	var/obj/item/weapon/storage/backpack/bag = new(here)
	bag.handle_item_insertion(A, TRUE)
	bag.handle_item_insertion(B, TRUE)
	stackcount_check(A.loc == bag && A.slot_count_badge && (A.slot_count_badge in A.vis_contents), "a stack of 50 in a bag shows a number")
	stackcount_check(A.slot_count_badge == stack_count_badge(50, A.slot_count_full()), "it is the badge for 50")
	stackcount_check(A.slot_count_badge.overlays.len == 2, "50 is two figures")
	stackcount_check(B.slot_count_badge && B.slot_count_badge != A.slot_count_badge, "12 shows a different number")
	stackcount_check(stack_count_badge(12, FALSE) != stack_count_badge(12, TRUE), "a full stack has its own badge")
	stackcount_check(length(A.vis_contents) == 1, "one badge only")
	stackcount_check(!A.slot_count_badge.mouse_opacity, "the number cannot be clicked")

	// The number is never saved with the item.
	var/list/saved = A.get_saved_vars()
	stackcount_check(!("vis_contents" in saved) && !("slot_count_badge" in saved), "the number is left out of saves")

	// Using the stack changes the number at once.
	var/before = A.slot_count_badge
	stackcount_check(A.use(8) && A.amount == 42, "use still works")
	stackcount_check(A.slot_count_badge != before && A.slot_count_badge == stack_count_badge(42, FALSE), "using 8 shows 42")
	stackcount_check(length(A.vis_contents) == 1, "still one badge after the change")

	// Two stacks showing the same count share one badge.
	B.amount = 42
	B.update_slot_count()
	stackcount_check(B.slot_count_badge == A.slot_count_badge, "equal counts share a badge")

	// One thing shows nothing.
	B.amount = 1
	B.update_slot_count()
	stackcount_check(!B.slot_count_badge && !length(B.vis_contents), "a single thing shows no number")

	// A full stack is the amber set.
	if (A.max_amount)
		A.amount = A.max_amount
		A.update_slot_count()
		stackcount_check(A.slot_count_badge == stack_count_badge(A.max_amount, TRUE), "a full stack shows the full colour")

	// Taking it out onto the ground clears it.
	bag.remove_from_storage(A, here)
	stackcount_check(isturf(A.loc) && !A.slot_count_badge && !length(A.vis_contents), "taken out onto the ground, the number goes")

	// Splitting keeps both halves right.
	bag.handle_item_insertion(A, TRUE)
	A.amount = 20
	A.update_slot_count()
	var/obj/item/stack/half = A.split(5)
	stackcount_check(A.amount == 15 && A.slot_count_badge == stack_count_badge(15, FALSE), "the rest of a split stack shows 15")
	stackcount_check(istype(half) && half.amount == 5 && half.slot_count_badge == stack_count_badge(5, FALSE), "the split-off part shows 5")

	// Merging updates both.
	half.merge(A)
	stackcount_check(A.amount == 20 && A.slot_count_badge == stack_count_badge(20, FALSE), "merged back shows 20")

	// A deleted stack releases its badge before crossing into the garbage queue.
	var/atom/movable/stack_count_badge/kept = A.slot_count_badge
	var/obj/item/stack/material/stone/other = new(here, 20, FALSE)
	other.forceMove(bag)
	other.update_slot_count()
	stackcount_check(other.slot_count_badge == kept && (kept in A.vis_contents) && (kept in other.vis_contents), "the two live stacks display the same cached badge")
	qdel(A)
	stackcount_check(!QDELETED(kept) && other.slot_count_badge == kept && (kept in other.vis_contents), "deleting one stack keeps the other stack's shared badge")
	stackcount_check(!A.slot_count_badge && !(kept in A.vis_contents) && !(A in kept.vis_locs), "the queued stack and the globally cached badge have released both visual links")

/proc/stackcount_sweep_checks()
	var/turf/here = locate(2, 2, 1)
	var/mob/living/human/stackcount_probe/H = new(here)
	var/obj/item/stack/material/stone/S = new(here, 30)
	S.forceMove(H)
	H.refresh_slot_counts()
	stackcount_check(S.slot_count_badge == stack_count_badge(30, FALSE), "the sweep shows a carried stack's number")
	stackcount_check(H.slot_count_tracked && (S in H.slot_count_tracked), "the sweep remembers it")

	// Code that changes amount directly is caught by the next sweep.
	S.amount -= 7
	H.refresh_slot_counts()
	stackcount_check(S.slot_count_badge == stack_count_badge(23, FALSE), "a direct amount change shows on the next sweep")

	// A stack that left some other way loses its number on the next sweep.
	S.forceMove(here)
	stackcount_check(S.slot_count_badge, "moved without a hook, the number is still there")
	H.refresh_slot_counts()
	stackcount_check(!S.slot_count_badge && !length(S.vis_contents), "the next sweep clears it")
	stackcount_check(!H.slot_count_tracked, "nothing left to remember")

	// The open bag's contents are swept too.
	var/obj/item/weapon/storage/backpack/bag = new(here)
	S.forceMove(bag)
	H.s_active = bag
	H.refresh_slot_counts()
	stackcount_check(S.slot_count_badge == stack_count_badge(23, FALSE), "the open bag's stacks are swept")
	H.s_active = null

	var/list/saved = H.get_saved_vars()
	stackcount_check(!("slot_count_tracked" in saved), "the sweep list is left out of saves")

/proc/stackcount_rope_pickup_checks()
	ticker = new /datum/controller/gameticker
	makeDatumRefLists()
	GLOB.name_set_event = new
	GLOB.stat_set_event = new
	movementMachine = new
	new /obj/map_metadata/stackcount_probe
	var/mob/living/human/user = new(locate(5, 5, 1))
	user.hand = 0
	var/obj/item/stack/material/rope/pile = new(user.loc, 2, FALSE)
	stackcount_check(user.put_in_l_hand(pile) && pile.slot_count_badge == stack_count_badge(2, FALSE), "two coils in the other hand show a badge for two")
	user.UnarmedAttack(pile, TRUE)
	var/obj/item/stack/material/rope/taken = user.get_active_hand()
	stackcount_check(istype(taken) && taken.amount == 1 && user.get_inactive_hand() == pile && pile.amount == 1, "an empty-hand click leaves exactly one coil in each hand")
	stackcount_check(!pile.slot_count_badge && !length(pile.vis_contents), "the remaining coil immediately clears its count badge")
	stackcount_check(taken && pile.name == taken.name && pile.desc == taken.desc && pile.gender == taken.gender, "the remainder immediately uses the same singular label as the taken coil")

	var/mob/living/human/picker = new(locate(5, 2, 1))
	picker.hand = 0
	var/obj/item/stack/material/rope/last = new(locate(5, 3, 1), 1, FALSE)
	picker.UnarmedAttack(last, TRUE)
	var/obj/item/stack/material/rope/last_taken = picker.get_active_hand()
	stackcount_check(QDELETED(last) && istype(last_taken) && last_taken.amount == 1, "taking the last coil from the ground removes its empty pile")

/// Part of a pile that goes from a hand into a bag, a crate or onto another tile leaves the rest where it lies. Dropped, it joins the rest.
/proc/stackcount_passing_checks()
	start_timers()
	var/turf/here = locate(2, 5, 1)
	var/mob/living/human/user = new(here)
	user.hand = 0
	usr = user
	var/obj/item/stack/material/stone/pile = new(here, 40, FALSE)
	var/obj/item/weapon/storage/backpack/bag = new(user)
	var/turf/beside = locate(2, 4, 1)
	for (var/round in 1 to 2) // into the empty bag, then on top of what is in there
		var/obj/item/stack/material/stone/part = new(null, 5, FALSE)
		stackcount_check(user.put_in_r_hand(part) && bag.handle_item_insertion(part, TRUE), "part of a pile goes into the bag ([round])")
		var/obj/item/stack/material/stone/packed = locate() in bag
		stackcount_check(packed && packed.amount == 5 * round && pile.amount == 40 && pile.loc == here, "the rest of the pile stays on the floor ([round])")
	var/obj/structure/closet/crate/box = new(beside)
	box.open()
	var/obj/item/stack/material/stone/load = new(null, 5, FALSE)
	user.put_in_r_hand(load)
	box.attackby(load, user)
	sleep(3)
	stackcount_check(box.opened && load.loc == beside && load.amount == 5 && pile.amount == 40, "laid into an open crate it leaves the rest as well")
	var/obj/item/stack/material/stone/dropped = new(null, 5, FALSE)
	user.put_in_r_hand(dropped)
	user.drop_item()
	stackcount_check(dropped.loc == here && dropped.amount == 5 && pile.amount == 40, "dropped, it first lies beside the pile")
	sleep(3)
	var/lying = 0
	var/heaps = 0
	for (var/obj/item/stack/material/stone/S in here)
		heaps++
		lying += S.amount
	stackcount_check(heaps == 1 && lying == 45, "a moment later they are one pile")

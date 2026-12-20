// Full-source probe: trash chutes, laundry chutes and dumbwaiters between
// storeys (storey_chutes.dm): what goes down a chute lands in its bin or on the
// floor at the bottom, laundry chutes take only laundry, and a dumbwaiter's car
// carries its things between the hatches of one shaft.

/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_chutes_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_chutes_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/storey_chutes_probe

/mob/living/human/storey_chutes_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_chutes_probe_checks = 0

/proc/storey_chutes_probe_assert(ok, label)
	storey_chutes_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_chutes_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_chutes_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_chutes_probe_run()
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
	map = new /obj/map_metadata/storey_chutes_probe
	storey_chutes_probe_assert(world.byond_version == 516 && world.byond_build == 1693, "pinned_native_engine")


	// A three-storey spot at (5, 5): the ground, a loft and a storey over it.
	var/turf/T = locate(5, 5, 1)
	new /obj/structure/loft(T)
	var/obj/structure/loft/top = new(T)
	top.storey = 2
	new /obj/structure/loft(locate(5, 6, 1))
	var/obj/structure/loft/top_side = new(locate(5, 6, 1))
	top_side.storey = 2

	var/obj/structure/chute_inlet/chute = new(T)
	chute.storey_fitting_put(2)
	var/obj/structure/chute_inlet/laundry/lchute = new(T)
	lchute.storey_fitting_put(1)
	storey_chutes_probe_assert(isnull(chute.chute_bin()) && chute.chute_bottom() == 0, "no_bin_falls_to_the_ground")

	var/mob/living/human/storey_chutes_probe/ann = storey_chutes_probe_actor(5, 6, "Ann")
	ann.loft_board(loft_walkable(locate(5, 6, 1), ann, 2))
	storey_chutes_probe_assert(storey_of(ann) == 2, "ann_up_two")

	// No bin yet: rubbish lands on the ground floor, seen from there.
	var/obj/item/weapon/paper/note = new(ann)
	ann.put_in_active_hand(note)
	storey_chutes_probe_assert(chute.chute_drop(note, ann) && note.loc == T && !note.loft_item && !note.invisibility, "falls_to_the_ground_floor")

	// A bin on the ground and one on the loft: the higher one under the hatch catches it.
	var/obj/structure/closet/crate/chute_bin/ground_bin = new(T)
	var/obj/structure/closet/crate/chute_bin/iron/loft_bin = new(T)
	loft_bin.storey_fitting_put(1)
	storey_chutes_probe_assert(chute.chute_bin() == loft_bin, "highest_bin_below")
	var/obj/item/weapon/paper/note2 = new(ann)
	ann.put_in_active_hand(note2)
	storey_chutes_probe_assert(chute.chute_drop(note2, ann) && note2.loc == loft_bin, "into_the_loft_bin")
	storey_chutes_probe_assert(lchute.chute_bin() == null, "laundry_chute_ignores_trash_bins")

	// An open bin: it lands on that storey's floor beside it.
	loft_bin.open()
	var/obj/item/weapon/paper/note3 = new(ann)
	ann.put_in_active_hand(note3)
	storey_chutes_probe_assert(chute.chute_drop(note3, ann) && note3.loc == T && note3.loft_item && storey_from_hide_level(note3.invisibility) == 1, "open_bin_lands_on_its_storey")
	loft_bin.close()
	qdel(loft_bin)
	storey_chutes_probe_assert(chute.chute_bin() == ground_bin, "down_to_the_ground_bin")

	// Too big, or not laundry for a laundry chute.
	var/obj/item/weapon/storage/backpack/pack = new(ann)
	pack.w_class = ITEM_SIZE_HUGE
	storey_chutes_probe_assert(chute.chute_refusal(pack), "too_big_refused")
	var/obj/item/weapon/paper/note4 = new(ann)
	storey_chutes_probe_assert(lchute.chute_refusal(note4) && !lchute.chute_refusal(new /obj/item/clothing/under/towel(ann)), "laundry_only")

	// A hamper on the ground catches laundry from the loft.
	var/obj/structure/closet/crate/chute_bin/laundry/hamper = new(T)
	storey_chutes_probe_assert(lchute.chute_bin() == hamper, "laundry_finds_hamper")

	// Dumbwaiter: hatches on the ground and the loft of (10, 10).
	var/turf/D = locate(10, 10, 1)
	new /obj/structure/loft(D)
	var/obj/structure/closet/crate/dumbwaiter/down = new(D)
	var/obj/structure/closet/crate/dumbwaiter/up = new(D)
	up.storey_fitting_put(1)
	storey_chutes_probe_assert(down.dumbwaiter_car() == down && up.dumbwaiter_car() == down && !up.has_car, "first_hatch_takes_the_car")
	storey_chutes_probe_assert(!up.can_open() && down.can_open(), "only_the_car_hatch_opens")
	up.update_icon()
	storey_chutes_probe_assert(up.icon_state == "dumbwaiter_away", "away_look")
	var/obj/item/weapon/paper/dish = new(down)
	down.open()
	storey_chutes_probe_assert(!dumbwaiter_haul(down, up, null), "open_hatch_holds_the_car")
	down.close()
	dish.forceMove(down)
	storey_chutes_probe_assert(dumbwaiter_haul(down, up, null) && dish.loc == up && up.has_car && !down.has_car, "car_carries_things_up")
	storey_chutes_probe_assert(up.dumbwaiter_car() == up && down.icon_state == "dumbwaiter_away", "car_now_up")
	qdel(up)
	storey_chutes_probe_assert(down.has_car && dish.loc == D && dish.loft_item, "taking_down_the_car_hatch_spills_and_hands_on")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_chutes_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_chutes_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)

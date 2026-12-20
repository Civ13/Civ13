// Full-source probe: fitted locks (fitted_locks.dm). Keyed locks go on with
// their tool, lock and unlock with their own key only and have a thumb-turn on
// the far side; latches lock themselves; padlocks fit chests and crowbars force
// them; seals break, knots untie, hidden catches stop strangers; key blanks cut
// copies; key cards read their own card and copy only with an encoder; a door's inside decides where it can be taken off its hinges.
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 12
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/door_locks_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/door_locks_probe/New()
	map = src

/turf/floor/plating/door_locks_probe

var/door_locks_probe_checks = 0
var/door_locks_runtime = null

/world/Error(exception/e)
	if (!door_locks_runtime)
		door_locks_runtime = "runtime [e] ([e.file]:[e.line])"

/proc/door_locks_assert(ok, label)
	door_locks_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/door_locks_actor(tx, ty, name)
	var/mob/living/human/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.real_name = name
	H.name = name
	H.hand = 0
	H.a_intent = I_HELP
	return H

// A door between two solid tiles north and south: people pass east-west.
/proc/door_locks_door(tx, ty, path = /obj/structure/simple_door/key_door/anyone/wood)
	var/turf/N = locate(tx, ty + 1, 1)
	var/turf/S = locate(tx, ty - 1, 1)
	N.density = TRUE
	S.density = TRUE
	var/obj/structure/simple_door/D = new path(locate(tx, ty, 1))
	sleep(10)
	return D

/proc/door_locks_open(obj/structure/simple_door/D)
	D.Open()
	sleep(12)

/proc/door_locks_hands(mob/living/human/H, obj/item/active, obj/item/other)
	H.drop_l_hand()
	H.drop_r_hand()
	if (active)
		H.put_in_r_hand(active)
	if (other)
		H.put_in_l_hand(other)

// Feed the choices through the same typed prompt as the construction dialog.
/proc/door_locks_compass_probe()
	var/turf/T = locate(8, 9, 1)
	var/obj/structure/simple_door/key_door/anyone/roman/D = new(T)
	var/mob/living/human/builder = door_locks_actor(8, 8, "Builder")
	builder.set_dir(EAST)
	D.set_dir(EAST)
	var/datum/agent_character/A = new
	agent_characters[builder] = A
	var/list/answers = list("East (in front of you)" = EAST, "West (behind you)" = WEST, "North (to your left)" = NORTH, "South (to your right)" = SOUTH, "Neither (an inner door or a gate)" = -1)
	for (var/answer in answers)
		A.pending_choice = answer
		A.pending_choice_until = world.time + 30
		D.door_choose_inside(builder)
		var/side = answers[answer]
		door_locks_assert(!A.pending_choice && D.inner_dir == side && D.dir == EAST, "prompt accepts [answer] on an east-facing Roman door")
		if (side > 0)
			door_locks_assert(D.door_side_of(get_step(T, side)) == side && D.door_side_of(get_step(T, turn(side, 180))) != side, "hinges can be reached from the chosen [answer] face")
			door_locks_assert(D.door_side_of(get_step(T, turn(side, 90))) != side && D.door_side_of(get_step(T, turn(side, -90))) != side, "neither edge grants access to the [answer] hinges")
		else
			door_locks_assert(!D.door_inner_side(), "Neither leaves both sides available")
		var/map_storage/storage = new("door_compass_probe")
		storage.saving_z = D.z
		var/savefile/F = new()
		F["/format_version"] << 2
		var/ref = storage.BuildVarDirectory(F, D, 1)
		storage.clear_bookkeeping()
		var/obj/structure/simple_door/restored = storage.Load_Entry(F, ref, starting_loc = null)
		door_locks_assert(istype(restored, D.type) && restored.inner_dir == side && restored.dir == EAST, "save and load preserve [answer] and physical orientation")
		storage.clear_bookkeeping()
		qdel(restored)
	// Use the actual removal action from both faces of the same unlocked door.
	A.pending_choice = "North (to your left)"
	A.pending_choice_until = world.time + 30
	D.door_choose_inside(builder)
	agent_characters -= builder
	var/obj/item/weapon/hammer/hammer = new
	door_locks_hands(builder, hammer, null)
	D.attackby(hammer, builder)
	door_locks_assert(!QDELETED(D), "south approach cannot take down north-facing hinges")
	builder.forceMove(get_step(T, NORTH))
	D.attackby(hammer, builder)
	door_locks_assert(QDELETED(D), "north approach takes down north-facing hinges")
	qdel(builder)

/proc/door_locks_probe_run()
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
	map = new /obj/map_metadata/door_locks_probe
	door_locks_compass_probe()

	var/obj/structure/simple_door/D = door_locks_door(5, 5)
	var/mob/living/human/west = door_locks_actor(4, 5, "West")
	var/mob/living/human/east = door_locks_actor(6, 5, "East")
	var/obj/item/weapon/screwdriver/driver = new
	var/obj/item/weapon/hammer/hammer = new

	// No inside on open ground; the builder's choice sets one.
	door_locks_assert(D.door_inner_side() == 0, "no_inside_by_default")
	D.inner_dir = WEST
	door_locks_assert(D.door_inner_side() == WEST, "chosen_inside")
	door_locks_assert(findtext(D.door_facing_text(west), "You are on the inside"), "facing_text_inside")
	door_locks_assert(findtext(D.door_facing_text(east), "You are on the outside"), "facing_text_outside")
	D.inner_dir = -1
	door_locks_assert(D.door_inner_side() == 0, "neither_side")
	D.inner_dir = 0

	// A warded lock: take its key, fit it with a screwdriver from the west.
	var/obj/item/fitted_lock/warded/lock = new
	door_locks_hands(west, lock, null)
	lock.attack_self(west)
	var/obj/item/weapon/key/warded/key = west.l_hand
	door_locks_assert(istype(key) && key.code && key.code == lock.code, "key_taken_out")
	D.attackby(lock, west)
	door_locks_assert(!D.door_lock && !QDELETED(lock), "lock_needs_tool")
	door_locks_hands(west, lock, driver)
	D.attackby(lock, west)
	door_locks_assert(D.door_lock && QDELETED(lock), "lock_fitted")
	door_locks_assert(D.door_lock.side == WEST && D.door_inner_side() == EAST, "keyhole_outside_hinges_inside")

	// The key locks it; nobody opens it by hand from the keyhole side.
	door_locks_hands(west, key, null)
	D.attackby(key, west)
	door_locks_assert(D.door_lock.locked && D.door_lock_engaged(), "key_locks")
	door_locks_assert(!D.canOpen(west), "locked_from_outside")
	var/obj/item/weapon/key/tumbler/wrong = new
	wrong.code = key.code
	door_locks_hands(west, wrong, null)
	D.attackby(wrong, west)
	door_locks_assert(D.door_lock.locked, "wrong_family_fails")

	// Outside, the hinges are out of reach.
	door_locks_hands(west, hammer, null)
	D.attackby(hammer, west)
	door_locks_assert(!QDELETED(D), "no_take_down_from_outside")

	// The thumb-turn opens it from inside.
	door_locks_assert(lock_hand_access(D, east) && !D.door_lock.locked, "thumb_turn_opens")
	door_locks_assert(lock_hand_lock(D, east) && D.door_lock.locked, "thumb_turn_locks")

	// A blank filed to the key opens it too.
	var/obj/item/weapon/key/blank/blank = new
	door_locks_hands(west, blank, key)
	blank.attackby(key, west)
	var/obj/item/weapon/key/warded/copy = west.r_hand
	door_locks_assert(istype(copy) && copy.code == key.code && !copy.blank, "blank_cut")
	D.attackby(copy, west)
	door_locks_assert(!D.door_lock.locked, "copy_unlocks")

	// A pen label is display only: the key keeps its name underneath, still fits,
	// copies carry it, and an empty label restores the original name.
	var/key_name = key.name
	var/key_code = key.code
	key.set_key_label("Workshop")
	door_locks_assert(key.name == "[key_name] (Workshop)" && key.key_label == "Workshop", "label_shown")
	key.set_key_label("Storeroom")
	door_locks_assert(key.name == "[key_name] (Storeroom)", "label_replaced_not_stacked")
	door_locks_assert(key.code == key_code && key.key_family == "warded", "label_keeps_cut")
	door_locks_hands(west, key, null)
	D.attackby(key, west)
	door_locks_assert(D.door_lock.locked, "labelled_key_locks")
	D.attackby(key, west)
	door_locks_assert(!D.door_lock.locked, "labelled_key_unlocks")
	var/obj/item/weapon/key/blank/blank2 = new
	door_locks_hands(west, blank2, key)
	blank2.attackby(key, west)
	var/obj/item/weapon/key/warded/copy2 = west.r_hand
	door_locks_assert(istype(copy2) && copy2.code == key_code && copy2.name == key.name && copy2.key_label == "Storeroom", "copy_keeps_label")
	copy2.set_key_label("")
	door_locks_assert(copy2.name == key_name && !copy2.key_label && key.key_label == "Storeroom", "empty_label_clears_one_key")
	var/obj/item/weapon/pen/pen = new
	door_locks_hands(west, pen, null)
	key.loc = west.loc
	door_locks_assert(key.key_label_reachable(pen, west), "label_reachable_beside_writer")
	var/obj/structure/closet/crate/box = new(locate(3, 5, 1))
	key.loc = box
	door_locks_assert(!key.key_label_reachable(pen, west), "label_not_reachable_in_container")
	key.loc = west.loc
	door_locks_hands(west, null, pen)
	door_locks_assert(!key.key_label_reachable(pen, west), "label_needs_pen_in_hand")
	qdel(pen)
	qdel(box)

	// A latch locks itself when the door shuts.
	var/obj/structure/simple_door/L = door_locks_door(8, 5)
	var/mob/living/human/latcher = door_locks_actor(7, 5, "Latcher")
	var/obj/item/fitted_lock/latch/latch = new
	door_locks_hands(latcher, latch, driver)
	L.attackby(latch, latcher)
	door_locks_assert(L.door_lock && L.door_lock.kind == "latch" && !L.door_lock.locked, "latch_fitted")
	L.Open()
	sleep(12)
	L.Close()
	sleep(12)
	door_locks_assert(L.door_lock.locked, "latch_locks_on_shut")

	// A key card lock: its card works it, a lockpick finds no keyhole, a button opens
	// it from inside, and a blank card copies only with an encoder held.
	var/obj/structure/simple_door/CD = door_locks_door(2, 7)
	var/mob/living/human/clerk = door_locks_actor(1, 7, "Clerk")
	var/mob/living/human/guest = door_locks_actor(3, 7, "Guest")
	var/obj/item/fitted_lock/card/reader = new
	door_locks_hands(clerk, reader, null)
	reader.attack_self(clerk)
	var/obj/item/weapon/key/card/card = clerk.l_hand
	door_locks_assert(istype(card) && card.code == reader.code && card.key_family == "card", "card_taken_out")
	door_locks_hands(clerk, reader, driver)
	CD.attackby(reader, clerk)
	door_locks_assert(CD.door_lock && CD.door_lock.kind == "card" && CD.door_lock.name() == "key card lock", "card_lock_fitted")
	door_locks_hands(clerk, card, null)
	CD.attackby(card, clerk)
	door_locks_assert(CD.door_lock.locked && !CD.canOpen(clerk), "card_locks")
	var/obj/item/weapon/key/tumbler/cut = new
	cut.code = card.code
	door_locks_hands(clerk, cut, null)
	CD.attackby(cut, clerk)
	door_locks_assert(CD.door_lock.locked, "cut_key_fails_card_lock")
	door_locks_assert(!pick_lock(CD, CD.door_lock, new /obj/item/weapon/lockpick, clerk) && CD.door_lock.locked, "card_lock_unpickable")
	door_locks_assert(lock_hand_access(CD, guest) && !CD.door_lock.locked, "card_button_opens_inside")
	var/obj/item/weapon/key/blank/card/blankcard = new
	door_locks_hands(clerk, card, null)
	clerk.put_in_l_hand(blankcard)
	blankcard.attackby(card, clerk)
	door_locks_assert(!QDELETED(blankcard) && blankcard.blank, "card_copy_needs_encoder")
	var/obj/item/card_encoder/encoder = new
	door_locks_hands(clerk, card, encoder)
	blankcard.loc = clerk.loc
	blankcard.attackby(card, clerk)
	var/obj/item/weapon/key/card/cardcopy = locate(/obj/item/weapon/key/card) in clerk.contents - card
	if (!cardcopy)
		for (var/obj/item/weapon/key/card/other in clerk.loc)
			cardcopy = other
	door_locks_assert(QDELETED(blankcard) && istype(cardcopy) && cardcopy.code == card.code, "card_copied_with_encoder")
	door_locks_hands(clerk, cardcopy, null)
	CD.attackby(cardcopy, clerk)
	door_locks_assert(CD.door_lock.locked, "card_copy_locks")

	// A padlock goes on a crate with no tool; a crowbar breaks it.
	var/obj/structure/closet/crate/C = new(locate(2, 2, 1))
	var/mob/living/human/thief = door_locks_actor(2, 3, "Thief")
	var/obj/item/fitted_lock/padlock/pad = new
	door_locks_hands(thief, pad, null)
	pad.attack_self(thief)
	var/obj/item/weapon/key/padkey = thief.l_hand
	C.attackby(pad, thief)
	door_locks_assert(C.fitted_lock && C.fitted_lock.kind == "padlock", "padlock_on_crate")
	C.attackby(padkey, thief)
	door_locks_assert(C.fitted_lock.locked, "crate_locked")
	door_locks_hands(thief, null, null)
	C.attack_hand(thief)
	door_locks_assert(!C.opened, "locked_crate_stays_shut")
	var/obj/item/weapon/crowbar/bar = new
	door_locks_hands(thief, bar, null)
	thief.a_intent = I_HARM
	C.attackby(bar, thief)
	thief.a_intent = I_HELP
	door_locks_assert(!C.fitted_lock, "crowbar_breaks_lock")

	// A clay seal stops nobody but breaks when opened.
	var/obj/structure/storage_container/basket/B = new(locate(10, 10, 1))
	var/mob/living/human/potter = door_locks_actor(10, 9, "Potter")
	var/obj/item/fitted_lock/seal/seal = new
	door_locks_hands(potter, seal, null)
	B.attackby(seal, potter)
	door_locks_assert(B.fitted_lock && B.fitted_lock.locked && !B.fitted_lock.blocks(), "seal_fitted")
	door_locks_assert(B.storage_access_allowed(thief) && !B.fitted_lock.locked, "seal_breaks")

	// A knot ties shut and unties by hand.
	var/obj/structure/closet/crate/K = new(locate(3, 9, 1))
	var/mob/living/human/sailor = door_locks_actor(3, 10, "Sailor")
	var/obj/item/fitted_lock/knot/knot = new
	door_locks_hands(sailor, knot, null)
	K.attackby(knot, sailor)
	door_locks_assert(lock_hand_lock(K, sailor) && K.fitted_lock.locked && K.fitted_lock.tied_by == "Sailor", "knot_tied")
	door_locks_assert(lock_hand_access(K, sailor) && !K.fitted_lock.locked, "knot_untied")

	// A hidden catch: its maker walks in; a stranger is stopped.
	var/obj/structure/closet/crate/H = new(locate(7, 9, 1))
	var/mob/living/human/maker = door_locks_actor(7, 10, "Maker")
	var/obj/item/fitted_lock/hidden_catch/hidden = new
	door_locks_hands(maker, hidden, hammer)
	H.attackby(hidden, maker)
	door_locks_assert(H.fitted_lock && H.fitted_lock.kind == "catch", "catch_fitted")
	door_locks_assert(lock_hand_access(H, maker, TRUE), "maker_knows_catch")
	door_locks_assert(!lock_hand_access(H, thief, TRUE), "stranger_stopped")

	// A jail door built without a key takes a padlock; its key locks it.
	var/obj/structure/simple_door/key_door/custom/jail/steeljail/J = door_locks_door(10, 5, /obj/structure/simple_door/key_door/custom/jail/steeljail)
	var/mob/living/human/jailer = door_locks_actor(9, 5, "Jailer")
	var/obj/item/fitted_lock/padlock/jailpad = new
	door_locks_hands(jailer, jailpad, null)
	jailpad.attack_self(jailer)
	var/obj/item/weapon/key/jailpadkey = jailer.l_hand
	J.attackby(jailpad, jailer)
	door_locks_assert(J.door_lock && J.door_lock.kind == "padlock", "padlock_on_keyless_jail")
	J.attackby(jailpadkey, jailer)
	door_locks_assert(J.door_lock.locked && !J.canOpen(jailer), "jail_padlocked")
	J.attackby(jailpadkey, jailer)
	door_locks_assert(!J.door_lock.locked && J.canOpen(jailer), "jail_padlock_unlocked")
	var/turf/JT = J.loc
	J.jail_dismantle()
	door_locks_assert(locate(/obj/item/fitted_lock/padlock) in JT, "jail_dismantle_returns_padlock")

	// A jail door keyed when built still takes a padlock, but no other lock;
	// each key works its own lock.
	var/obj/structure/simple_door/key_door/custom/jail/steeljail/KJ = door_locks_door(10, 2, /obj/structure/simple_door/key_door/custom/jail/steeljail)
	KJ.custom_code = 4321
	var/mob/living/human/warden = door_locks_actor(9, 2, "Warden")
	var/obj/item/fitted_lock/warded/wardlock = new
	door_locks_hands(warden, wardlock, driver)
	KJ.attackby(wardlock, warden)
	door_locks_assert(!KJ.door_lock && !QDELETED(wardlock), "keyed_jail_refuses_warded")
	var/obj/item/fitted_lock/padlock/hasp = new
	door_locks_hands(warden, hasp, null)
	hasp.attack_self(warden)
	var/obj/item/weapon/key/haspkey = warden.l_hand
	KJ.attackby(hasp, warden)
	door_locks_assert(KJ.door_lock && KJ.door_lock.kind == "padlock", "keyed_jail_takes_padlock")
	var/obj/item/weapon/key/cellkey = new
	cellkey.code = 4321
	door_locks_hands(warden, cellkey, null)
	KJ.attackby(cellkey, warden)
	door_locks_assert(KJ.locked && !KJ.door_lock.locked, "cell_key_works_own_lock")
	door_locks_hands(warden, haspkey, null)
	KJ.attackby(haspkey, warden)
	door_locks_assert(KJ.locked && KJ.door_lock.locked, "padlock_key_works_padlock")

	// From inside, with the door unlocked, it comes down and the lock with it.
	door_locks_hands(east, hammer, null)
	var/turf/T = D.loc
	D.attackby(hammer, east)
	door_locks_assert(QDELETED(D), "taken_down_from_inside")
	door_locks_assert(locate(/obj/item/fitted_lock/warded) in T, "lock_returned")

/world/New()
	OpenPort("none")
	var/error = null
	try
		door_locks_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	if (!error && door_locks_runtime)
		error = door_locks_runtime
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = door_locks_probe_checks, "error" = door_locks_runtime ? door_locks_runtime : error, "byond_build" = byond_build)), "receipt.json")
	del(world)

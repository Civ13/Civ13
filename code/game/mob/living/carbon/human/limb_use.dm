// What moves the arms in everyday play: emotes, using what is in the hand,
// touching things, putting clothes on, throwing, eating, talking, standing about
// (the movements: limb_everyday.dm, limb_fight.dm; the engine: limb_acts.dm).
//
// A held thing says how it is used with use_act, and a thing that stands about how
// it is touched with touch_act. A new book or lever that sits under one of the
// types below moves its user right with nothing added here.

/obj
	/// The movement a person makes when they touch this with an empty hand, or null for none (limb_everyday.dm).
	var/touch_act = "reach"

/obj/item
	touch_act = null
	/// The movement a person makes when they use this in their hand, or null for none (limb_everyday.dm).
	var/use_act = null
	/// How long the end of that movement is kept up, in tenths of a second. 0 for a single movement.
	var/use_hold = 0

// Not touched by hand, or they start a movement of their own.
/obj/effect/touch_act = null
/obj/covers/touch_act = null
/obj/structure/simple_door/touch_act = null
/obj/structure/window/touch_act = null
/obj/structure/bed/touch_act = null
/obj/structure/multiz/touch_act = null
/obj/structure/closet/touch_act = "open door"
/obj/structure/curtain/touch_act = "open door"

/obj/machinery/conveyor_switch/touch_act = "pull lever"
/obj/structure/boat_spawn_lever/touch_act = "pull lever"
/obj/structure/castle_trap_lever/touch_act = "pull lever"
/obj/structure/castle_winch/touch_act = "pull lever"
/obj/structure/cellar_pump/touch_act = "pull lever"
/obj/structure/gem_lever/touch_act = "pull lever"
/obj/structure/mechanism/lever/touch_act = "pull lever"
/obj/structure/moldymen_lever/touch_act = "pull lever"
/obj/structure/train_lever/touch_act = "pull lever"
/obj/structure/train_hopper_lever/touch_act = "pull lever"
/obj/structure/vessel_lever/touch_act = "pull lever"
/obj/structure/voyage/lever/touch_act = "pull lever"
/obj/structure/vehicle_lever_board/touch_act = "pull lever"
/obj/structure/gatecontrol/touch_act = "pull lever"
/obj/structure/fluid_pipe/valve/touch_act = "pull lever"
/obj/structure/train_tank_valve/touch_act = "pull lever"
/obj/structure/strait_winch/touch_act = "pull lever"
/obj/structure/power_protection/line_switch/touch_act = "pull lever"

/obj/structure/button/touch_act = "press"
/obj/structure/elevator_button/touch_act = "press"
/obj/structure/lift_call/touch_act = "press"
/obj/structure/light_switch/touch_act = "press"
/obj/structure/computer/touch_act = "press"
/obj/structure/modular_computer/touch_act = "press"
/obj/structure/airlock_panel/touch_act = "press"
/obj/structure/grid_panel/touch_act = "press"
/obj/structure/vending/touch_act = "press"
/obj/structure/telecom/touch_act = "press"
/obj/structure/radar_station/touch_act = "press"
/obj/structure/postwar_appliance/touch_act = "press"
/obj/structure/smart_sensor/touch_act = "press"

/obj/item/bank_paper/use_act = "read"
/obj/item/breeders_notebook/use_act = "read"
/obj/item/herd_book/use_act = "read"
/obj/item/land_deed/use_act = "read"
/obj/item/sea_treasure_map/use_act = "read"
/obj/item/sheet_music/use_act = "read"
/obj/item/sticker_album/use_act = "read"
/obj/item/train_list/use_act = "read"
/obj/item/train_ticket_book/use_act = "read"
/obj/item/weapon/book/use_act = "read"
/obj/item/weapon/cartography_map/use_act = "read"
/obj/item/weapon/clipboard/use_act = "read"
/obj/item/weapon/farmers_almanac/use_act = "read"
/obj/item/weapon/folder/use_act = "read"
/obj/item/weapon/map/use_act = "read"
/obj/item/weapon/map_tdm/use_act = "read"
/obj/item/weapon/newspaper/use_act = "read"
/obj/item/weapon/paper/use_act = "read"
/obj/item/weapon/paper_bundle/use_act = "read"
/obj/item/weapon/person_record/use_act = "read"
/obj/item/weapon/photo/use_act = "read"
/obj/item/weapon/storage/photo_album/use_act = "read"

/obj/item/bank_paper/use_hold = 60
/obj/item/breeders_notebook/use_hold = 100
/obj/item/herd_book/use_hold = 100
/obj/item/land_deed/use_hold = 60
/obj/item/sea_treasure_map/use_hold = 60
/obj/item/sheet_music/use_hold = 60
/obj/item/sticker_album/use_hold = 100
/obj/item/train_list/use_hold = 60
/obj/item/train_ticket_book/use_hold = 60
/obj/item/weapon/book/use_hold = 150
/obj/item/weapon/cartography_map/use_hold = 100
/obj/item/weapon/clipboard/use_hold = 60
/obj/item/weapon/farmers_almanac/use_hold = 100
/obj/item/weapon/folder/use_hold = 60
/obj/item/weapon/map/use_hold = 100
/obj/item/weapon/map_tdm/use_hold = 100
/obj/item/weapon/newspaper/use_hold = 150
/obj/item/weapon/paper/use_hold = 60
/obj/item/weapon/paper_bundle/use_hold = 100
/obj/item/weapon/person_record/use_hold = 60
/obj/item/weapon/photo/use_hold = 30
/obj/item/weapon/storage/photo_album/use_hold = 100

/obj/item/extraction_valuable/geiger_counter/use_act = "look down"
/obj/item/gps_receiver/use_act = "look down"
/obj/item/hourglass/use_act = "look down"
/obj/item/navigation_instrument/use_act = "look down"
/obj/item/navigation_instrument/sextant/use_act = "look far"
/obj/item/weapon/abacus/use_act = "look down"
/obj/item/weapon/barometer/use_act = "look down"
/obj/item/weapon/compass/use_act = "look down"
/obj/item/weapon/hygrometer/use_act = "look down"
/obj/item/weapon/thermometer/use_act = "look down"

/obj/item/extraction_valuable/geiger_counter/use_hold = 25
/obj/item/gps_receiver/use_hold = 40
/obj/item/hourglass/use_hold = 25
/obj/item/navigation_instrument/use_hold = 30
/obj/item/weapon/abacus/use_hold = 40
/obj/item/weapon/barometer/use_hold = 25
/obj/item/weapon/compass/use_hold = 30
/obj/item/weapon/hygrometer/use_hold = 25
/obj/item/weapon/thermometer/use_hold = 25

/obj/item/weapon/megaphone/use_act = "radio"
/obj/item/weapon/radio/use_act = "radio"
/obj/item/weapon/telephone/use_act = "phone"
/obj/item/weapon/whistle/use_act = "radio"

/obj/item/weapon/megaphone/use_hold = 20
/obj/item/weapon/radio/use_hold = 30
/obj/item/weapon/telephone/use_hold = 60
/obj/item/weapon/whistle/use_hold = 8

/obj/item/flashlight/use_act = "hold out"
/obj/item/weapon/deck/use_act = "cards"
/obj/item/weapon/dice/use_act = "dice"
/obj/item/weapon/flame/lighter/use_act = "strike"
/obj/item/weapon/haircomb/use_act = "comb"
/obj/item/weapon/reagent_containers/glass/rag/use_act = "wring"

/// Moves the arms of a person who uses the thing in their hand. A longer job that begins at once shows its own work instead.
/mob/living/human/proc/limb_use(obj/item/thing)
	if (!istype(thing) || !thing.use_act)
		return FALSE
	if (thing.use_hold)
		return limb_hold(thing.use_act, thing, thing.use_hold)
	return limb_act(thing.use_act, thing == l_hand)

/// Moves the arm of a person who touches a thing beside them with an empty hand.
/mob/living/human/proc/limb_touch(atom/thing)
	if (istype(thing, /mob/living/simple_animal))
		return a_intent == I_HELP && limb_act("reach")
	var/obj/O = thing
	return istype(O) && O.touch_act && limb_act(O.touch_act)

/// Returns TRUE for the left hand when a gesture is better made with that: the right one is full and the left one is not.
/mob/living/human/proc/limb_free_hand()
	return !!(r_hand && !l_hand)

/// Plays the movement of an emote, with the person it is meant for. Returns TRUE when it plays.
/mob/living/human/proc/limb_emote(act, mob/living/with)
	switch (act)
		if ("choke")
			act = "gasp" // the act of that name is done to somebody else
		if ("charge")
			act = "order"
		if ("medic")
			act = "shout"
		if ("twitch", "twitch_s")
			act = "shiver"
		if ("point")
			if (dance_rig && dance_rig.acting)
				return TRUE // pointed() has shown it
		if ("handsup")
			return limb_hold("hands up", null, 200)
	if (!limb_gesture_moves(act))
		return FALSE
	if (with && with != src)
		return limb_together(with, act)
	return limb_act(act, limb_free_hand())

/// Plays a movement two people make at each other, such as a handshake. The other one only joins in when they face this one. Returns TRUE when it plays.
/mob/living/human/proc/limb_together(mob/living/other, act, join = TRUE)
	if (!istype(other) || other == src)
		return FALSE
	if (!lying && !buckled && get_turf(other) != get_turf(src))
		face_atom(other)
	var/mob/living/human/H = other
	if (join && istype(H) && (get_dir(H, src) & H.dir))
		H.limb_act(act, H.limb_free_hand())
	return limb_act(act, limb_free_hand())

/// Points at a thing, ahead or out to the side it's on. Returns TRUE when it plays.
/mob/living/human/proc/limb_point_at(atom/A)
	var/way = dance_facing(dir)
	var/turf/T = get_turf(A)
	var/to_it = T && T != get_turf(src) ? get_dir(src, T) : way
	if ((to_it & way) || (way & (EAST | WEST)))
		return limb_act("point", limb_free_hand())
	// Whoever faces south has the west on their right.
	return limb_act("point out", !!(to_it & (way == SOUTH ? EAST : WEST)))

/// Moves the hands of a person who talks, now and then.
/mob/living/human/proc/limb_speak(message, whispering = FALSE)
	if (!istext(message) || !length(message) || (dance_rig && dance_rig.mode != LIMBS_IDLE && dance_rig.mode != LIMBS_SEAT))
		return FALSE
	if (whispering)
		return limb_act("whisper", limb_free_hand())
	if (dd_hassuffix(message, "!"))
		return prob(60) && limb_act("shout", limb_free_hand())
	return prob(35) && limb_act("talk", limb_free_hand())

/// Moves the hands to where a piece of clothing goes as it is put on, or taken off.
/mob/living/human/proc/limb_dressed(slot)
	// A whole outfit put on at once is not shown piece by piece.
	if (dance_rig && dance_rig.acting && dance_rig.act_began == world.time)
		return FALSE
	switch (slot)
		if (slot_head)
			return limb_act("hat")
		if (slot_wear_mask, slot_eyes, slot_l_ear, slot_r_ear)
			return limb_act("mask")
		if (slot_shoes)
			return limb_act("shoes")
		if (slot_gloves)
			return limb_act("gloves")
		if (slot_wear_suit, slot_w_uniform)
			return limb_act("pull on")
		if (slot_belt, slot_l_store, slot_r_store, slot_wear_id)
			return limb_act("draw hip")
		if (slot_back, slot_shoulder)
			return limb_act("draw back")
	return FALSE

/// Returns the slot a worn or stowed thing is in, or null when it's in a hand or not on this person.
/mob/living/human/proc/limb_worn_slot(obj/item/thing)
	for (var/slot in list(slot_belt, slot_back, slot_shoulder, slot_l_store, slot_r_store, slot_head, slot_wear_mask, slot_eyes, slot_shoes, slot_gloves, slot_wear_suit, slot_w_uniform, slot_wear_id))
		if (get_equipped_item(slot) == thing)
			return slot
	return null

/// Moves the hand that has just taken a thing: off a table, out of a bag, from the belt, off the back.
/mob/living/human/proc/limb_took(slot, obj/item/weapon/storage/from_bag)
	if (slot)
		return limb_dressed(slot)
	if (!from_bag)
		return FALSE
	slot = limb_worn_slot(from_bag)
	if (slot == slot_wear_suit || slot == slot_w_uniform || istype(from_bag.loc, /obj/item/clothing))
		return limb_act("draw chest")
	return slot ? limb_dressed(slot) : limb_act("reach")

/// Lifts a glass or a scope to the eyes, or shades them with a hand, for as long as this person looks into the distance.
/mob/living/human/proc/limb_look_far(obj/item/glass, obj/item/weapon/gun/scoped)
	if (!looking)
		for (var/stance in list("look far", "shade eyes", "aim"))
			limb_release(stance)
		return
	if (istype(scoped))
		limb_hold("aim", scoped)
	else if (glass)
		limb_hold("look far", glass)
	else if (!l_hand || !r_hand)
		limb_hold("shade eyes", null)

/// Shows somebody standing about as they do: a breath, a look round, the weight moved over. Called from Life().
/mob/living/human/proc/limb_idle()
	if ((dance_rig && (dance_rig.mode != LIMBS_SEAT || dance_rig.acting || dance_rig.holding)) || stat || a_intent == I_HARM || looking || (aiming && aiming.active) || world.time - l_move_time < (water_overlay ? 10 : 100))
		return
	if (limb_afloat())
		limb_act("tread")
		return
	if (bodytemperature < 283 && prob(50))
		limb_act("shiver")
		return
	limb_act(pick("breathe", "breathe", "shift weight", "shift weight", "look round", "look round", "scratch", "roll shoulders"), limb_free_hand())

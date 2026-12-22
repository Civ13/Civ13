// Field music (docs/musket-drill.md): drum, fife and bugle.
//
// A leader carrying a field instrument gives orders that carry further and
// a little stronger, like a whistle (leader_orders.dm). Anyone carrying one
// who has just heard an order can sound it again: allies around the
// musician get the same order at the same strength for what is left of it.
// That is how a drummer or bugler carried an officer's word down a long line.
//
// Gunsmithing (1713) makes all three.

#define FIELD_MUSIC_RELAY_COOLDOWN (20 SECONDS)

/obj/item/field_music
	name = "field instrument"
	icon = 'icons/obj/military_music.dmi'
	item_icons = list(
		slot_l_hand_str = 'icons/obj/military_music.dmi',
		slot_r_hand_str = 'icons/obj/military_music.dmi',
		)
	slot_flags = SLOT_BELT
	w_class = ITEM_SIZE_SMALL
	force = WEAPON_FORCE_HARMLESS
	throwforce = WEAPON_FORCE_HARMLESS
	var/order_reach = 3 // tiles an order sounded on it carries past a voice
	var/call_sound = 'sound/effects/whistle.ogg'
	var/call_word = "plays"
	var/tmp/ready_at = 0

/obj/item/field_music/persistence_runtime_var(key)
	return key == "ready_at" || ..()

/obj/item/field_music/New()
	..()
	item_state = icon_state
	item_state_slots = list(slot_l_hand_str = "[icon_state]_l", slot_r_hand_str = "[icon_state]_r")

/obj/item/field_music/drum
	name = "field drum"
	desc = "A rope-tensioned side drum on a sling, with its sticks. A leader carrying it gives orders that carry further; anyone carrying it can beat an order they just heard down the line."
	icon_state = "field_drum"
	w_class = ITEM_SIZE_NORMAL
	order_reach = 5
	call_sound = 'sound/effects/doorknock2.ogg'
	call_word = "beats"

/obj/item/field_music/fife
	name = "fife"
	desc = "A small wooden flute whose shrill note cuts through gunfire. A leader carrying it gives orders that carry further; anyone carrying it can pipe an order they just heard down the line."
	icon_state = "fife"
	order_reach = 3
	call_sound = 'sound/effects/football_whistle.ogg'
	call_word = "pipes"

/obj/item/field_music/bugle
	name = "bugle"
	desc = "A brass bugle on a cord. Its calls carry furthest of all. A leader carrying it gives orders that carry further; anyone carrying it can sound an order they just heard down the line."
	icon_state = "bugle"
	order_reach = 6
	call_sound = 'sound/effects/blowing_horn.ogg'
	call_word = "sounds"

// The field instrument on this human that reaches furthest, or null.
/// Returns the carried field music item with the longest order reach, or null.
/mob/living/human/proc/field_music_carried()
	var/obj/item/field_music/best = null
	for (var/obj/item/field_music/F in contents)
		if (!best || F.order_reach > best.order_reach)
			best = F
	return best

// Sounds the last order this human heard to allies around them. Returns how
// many allies got it, or 0.
/// Has user sound the order they last heard on the instrument. Returns 0 if they cannot.
/obj/item/field_music/proc/relay(mob/living/human/user)
	if (!istype(user) || user.stat != CONSCIOUS)
		return 0
	if (world.time < ready_at)
		to_chat(user, SPAN_WARNING("Give the last call a moment to carry."))
		return 0
	var/order = user.order_heard
	if (!order || world.time >= user.order_heard_until)
		to_chat(user, SPAN_WARNING("You have no fresh order to sound."))
		return 0
	ready_at = world.time + FIELD_MUSIC_RELAY_COOLDOWN
	playsound(get_turf(user), call_sound, 100, FALSE, 5)
	limb_music_tune(src, user, 24, 2)
	user.visible_message(SPAN_NOTICE("[user] [call_word] the call to [order] on \the [src]!"))
	var/remaining = user.order_heard_until - world.time
	var/strength = user.order_heard_strength
	var/count = 0
	for (var/mob/living/human/H in range(order_reach + 7, get_turf(user)))
		if (H == user || H.stat == DEAD || !user.is_order_ally(H))
			continue
		H.receive_leader_order(order, strength, remaining, user, TRUE)
		count++
	return count

/obj/item/field_music/attack_self(mob/living/human/user)
	relay(user)

#undef FIELD_MUSIC_RELAY_COOLDOWN

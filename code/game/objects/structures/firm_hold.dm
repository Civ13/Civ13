// Moving heavy furniture with a firm hold, and bolting it down.
//
// Furniture stands by its own weight. Nobody bolted it down when it was made, so no tool is needed to move it:
// with grab intent and an empty hand, pull it, and once the hold is firm it comes along. Only a wrench that
// bolted a thing down makes a wrench necessary to free it. Pipes, engines, wall lamps and other things that
// really are fastened keep firm_hold_time at 0 and need a wrench as before.

#define HOLD_LIGHT 1.5 SECONDS // one person lifts it: a chair, a mat, a lampstand
#define HOLD_HEAVY 3 SECONDS // one person drags it: a table, a bed, a loom
#define HOLD_MASSIVE 5 SECONDS // one person barely shifts it: an anvil, a bell, a piano

/obj/structure
	/// How long it takes to get a firm hold of this, or 0 when it is fastened and only a wrench frees it.
	var/firm_hold_time = 0
	/// TRUE once a wrench fastened such a thing to the floor. Saved.
	var/wrenched_down = FALSE
	/// TRUE while somebody is getting a firm hold of it.
	var/tmp/being_held = FALSE

/// Whether a firm hold frees this from where it stands. It is still anchored until then.
/atom/movable/proc/pulls_free()
	return FALSE

/obj/structure/pulls_free()
	return firm_hold_time && anchored && !wrenched_down && !not_movable && !powersource && !wall_mount_dir

/// Called when user starts to pull this and pulls_free() allowed it. Returns FALSE (after telling them) when it stays.
/atom/movable/proc/pulled_free(mob/user)
	return FALSE

/obj/structure/pulled_free(mob/user)
	if (user.a_intent != I_GRAB || user.get_active_hand())
		to_chat(user, SPAN_NOTICE("\The [src] is heavy. To get a firm hold of it, pull it with grab intent and an empty hand."))
		return FALSE
	if (being_held || !may_shift(user))
		return FALSE
	being_held = TRUE
	user.visible_message(SPAN_NOTICE("[user] takes hold of \the [src]."), SPAN_NOTICE("You take hold of \the [src] and tighten your grip."))
	var/held = do_after(user, firm_hold_time, src)
	being_held = FALSE
	if (!held || QDELETED(src) || !user.Adjacent(src) || user.get_active_hand() || user.pulling || pulledby || !pulls_free() || !may_shift(user))
		return FALSE
	anchored = FALSE
	anchor_toggled()
	user.visible_message(SPAN_NOTICE("[user] drags \the [src] off its spot."), SPAN_NOTICE("You drag \the [src] off its spot. Right-click it to set it in place again."))
	return TRUE

/// Whether user may drag this off or destroy it. Tells them why not.
/obj/structure/proc/may_shift(mob/user)
	if (in_use)
		to_chat(user, SPAN_WARNING("Someone is working at \the [src]."))
		return FALSE
	if (buckled_mob)
		to_chat(user, SPAN_WARNING("[buckled_mob] is on \the [src]."))
		return FALSE
	if (magic_repo_id && (magic_repo_move_refused(user) || magic_repo_unfasten_refused(user))) // repository_wards.dm
		return FALSE
	return !barracks_safe_room_take_refused(user, src) // barracks_safe_rooms.dm

/// Gives a loose piece of heavy furniture its Set in Place command. Commands are not saved, so loading does this too.
/obj/structure/proc/offer_set_in_place()
	if (firm_hold_time && !anchored)
		verbs |= /obj/structure/proc/set_in_place
	else
		verbs -= /obj/structure/proc/set_in_place

/// Lets the user make a loose heavy thing stand firmly again without a tool.
/obj/structure/proc/set_in_place()
	set name = "Set in Place"
	set category = null
	set src in oview(1)
	settle_in_place(usr)

/obj/structure/proc/settle_in_place(mob/living/human/H)
	if (!istype(H) || H.incapacitated() || !isturf(loc) || !within_reach(H, src))
		return
	if (anchored)
		to_chat(H, SPAN_NOTICE("\The [src] already stands firmly."))
		return
	if (!can_stand_here(H))
		return
	if (H.pulling == src)
		H.stop_pulling()
	anchored = TRUE
	anchor_toggled()
	H.visible_message(SPAN_NOTICE("[H] sets \the [src] in place."), SPAN_NOTICE("You set \the [src] in place."))
	placed_by(H)

/// Whether this may be fastened or set down on its tile. Tells user why not.
/obj/structure/proc/can_stand_here(mob/user)
	return TRUE

// Keeps flipped tables from being stacked on one tile to get past the barrier checks.
/obj/structure/table/can_stand_here(mob/user)
	for (var/obj/structure/table/T in storey_contents(get_turf(src), src))
		if (T != src && T.anchored)
			to_chat(user, SPAN_WARNING("You can't anchor \the [src] here, there's already \a [T] anchored here."))
			return FALSE
	return TRUE

/// Called when user has fastened this or set it in place.
/obj/structure/proc/placed_by(mob/user)
	return

/obj/structure/bed/placed_by(mob/user)
	note_persistence_bed_placement(user) // character_rest.dm

/// Bolts down furniture that stood by its own weight, for user holding a wrench. Returns FALSE when the wrench frees or fastens it as usual.
/obj/proc/bolts_down(mob/user)
	return FALSE

/obj/structure/bolts_next()
	return firm_hold_time && anchored && !wrenched_down

/obj/structure/bolts_down(mob/user)
	if (!bolts_next())
		wrenched_down = firm_hold_time && !anchored
		return FALSE
	wrenched_down = TRUE
	playsound(loc, 'sound/items/Ratchet.ogg', 100, TRUE)
	to_chat(user, SPAN_NOTICE("You bolt \the [src] to the floor."))
	return TRUE

/// Tells user how this heavy thing stands and how to move it.
/obj/structure/proc/examine_standing(mob/user)
	if (!firm_hold_time || not_movable || wall_mount_dir)
		return
	offer_set_in_place()
	if (!anchored)
		to_chat(user, SPAN_NOTICE("It is loose. Right-click it to set it in place, or bolt it down with a wrench."))
	else if (wrenched_down)
		to_chat(user, SPAN_NOTICE("It is bolted to the floor. A wrench frees it."))
	else
		to_chat(user, SPAN_NOTICE("To move it, pull it with grab intent and an empty hand. A wrench bolts it down."))

//////////////////////////////////////////////////////////////////////////////
// What stands by its own weight

// Seats of vehicles, guns and aircraft are chairs too, so only the kinds that stand on a floor are named here.
/obj/structure/bed
	firm_hold_time = HOLD_HEAVY
/obj/structure/bed/hammock
	firm_hold_time = 0
/obj/structure/bed/chair
	firm_hold_time = 0
/obj/structure/bed/chair/comfy
	firm_hold_time = HOLD_LIGHT
/obj/structure/bed/chair/comfy/diner_booth
	firm_hold_time = 0
/obj/structure/bed/chair/wood
	firm_hold_time = HOLD_LIGHT
/obj/structure/bed/chair/wood/rowing_bench
	firm_hold_time = 0
/obj/structure/bed/chair/wood/bleacher
	firm_hold_time = 0
/obj/structure/bed/chair/steel
	firm_hold_time = HOLD_LIGHT
/obj/structure/bed/chair/stone
	firm_hold_time = HOLD_HEAVY
/obj/structure/bed/chair/throne
	firm_hold_time = HOLD_HEAVY
/obj/structure/bed/chair/luxury
	firm_hold_time = HOLD_LIGHT
/obj/structure/bed/chair/executive
	firm_hold_time = HOLD_LIGHT
/obj/structure/bed/chair/sofa
	firm_hold_time = HOLD_HEAVY

/obj/structure/table
	firm_hold_time = HOLD_HEAVY
/obj/structure/table/modern/retable // it belongs to its altar
	firm_hold_time = 0
/obj/structure/bookcase
	firm_hold_time = HOLD_HEAVY
/obj/structure/filingcabinet
	firm_hold_time = HOLD_HEAVY
/obj/structure/writing_desk
	firm_hold_time = HOLD_HEAVY
/obj/structure/faith_offering_box
	firm_hold_time = HOLD_LIGHT
/obj/structure/TV/grandfather
	firm_hold_time = HOLD_HEAVY
/obj/structure/piano
	firm_hold_time = HOLD_MASSIVE
/obj/structure/gong
	firm_hold_time = HOLD_HEAVY
/obj/structure/bell
	firm_hold_time = HOLD_MASSIVE
/obj/structure/feast_mat
	firm_hold_time = HOLD_LIGHT
/obj/structure/barter_mat
	firm_hold_time = HOLD_LIGHT

/obj/structure/loom
	firm_hold_time = HOLD_HEAVY
/obj/structure/spinning
	firm_hold_time = HOLD_HEAVY
/obj/structure/cotton_gin
	firm_hold_time = HOLD_HEAVY
/obj/structure/silkworm_tray
	firm_hold_time = HOLD_LIGHT
/obj/structure/mill
	firm_hold_time = HOLD_HEAVY
/obj/structure/dehydrator
	firm_hold_time = HOLD_HEAVY
/obj/structure/compost
	firm_hold_time = HOLD_HEAVY
/obj/structure/hydroponics_tray/planter
	firm_hold_time = HOLD_HEAVY
/obj/structure/pot
	firm_hold_time = HOLD_HEAVY
/obj/structure/brazier
	firm_hold_time = HOLD_HEAVY
/obj/structure/molding_box
	firm_hold_time = HOLD_HEAVY
/obj/structure/anvil
	firm_hold_time = HOLD_MASSIVE
/obj/structure/gunbench
	firm_hold_time = HOLD_HEAVY
/obj/structure/repair
	firm_hold_time = HOLD_HEAVY
/obj/structure/lapping_wheel
	firm_hold_time = HOLD_HEAVY
/obj/structure/workshop_machine/potters_wheel
	firm_hold_time = HOLD_HEAVY
/obj/structure/workshop_machine/sewing_machine
	firm_hold_time = HOLD_HEAVY
/obj/structure/martial_gear/wooden_dummy
	firm_hold_time = HOLD_HEAVY
/obj/structure/martial_gear/wrestling_mat
	firm_hold_time = HOLD_LIGHT

/obj/structure/light_fixture/bronze_lampstand
	firm_hold_time = HOLD_LIGHT
/obj/structure/light_fixture/pricket_stand
	firm_hold_time = HOLD_LIGHT
/obj/structure/light_fixture/floor_candelabrum
	firm_hold_time = HOLD_LIGHT

#undef HOLD_LIGHT
#undef HOLD_HEAVY
#undef HOLD_MASSIVE

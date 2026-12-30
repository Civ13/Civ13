/// A movable thing that is not a creature: items, structures, effects and map markers.
///
/// Carries size, throw and damage values and the hooks shared by [/obj/item] and [/obj/structure].
/obj
	//Used to store information about the contents of the object.
	var/list/matter
	var/w_class // Size of the object.
	animate_movement = 2
	var/throwforce = TRUE
	var/sharp = FALSE		// whether this object cuts
	var/edge = FALSE		// whether this object is more likely to dismember
	var/in_use = FALSE // If we have a user using us, this will be set on. We will check if the user has stopped using us, and thus stop updating and LAGGING EVERYTHING!
	var/damtype = "brute"
	var/armor_penetration = FALSE //probability of penetrating body armor
	var/heavy_armor_penetration = FALSE //how many mm of steel armor will this penetrate
	var/special_id = FALSE
	var/scoped_invisible = FALSE
	var/is_teleporter = FALSE
	var/is_cover = FALSE
	var/code = 0
	var/cooldownw = DEFAULT_ATTACK_COOLDOWN //how long till you can attack again
	var/cratevalue = 0 //How much the crate costs when importing
	var/flammable = FALSE

	var/secondary_action = FALSE //If it has a secondary action binded to a hotkey, e.g. braking on vehicles
	var/powerneeded = 0 //how much power it draws from a nearby engine. 0 means no power needed.
	LAZY_VAR(/obj/structure/cable, powersource)
	var/powered = FALSE
	var/unacidable = FALSE	//For acids interactions, called at Chemistry-Reagents-Compounds.dm

	var/can_buckle = FALSE
	var/buckle_movable = FALSE
	var/buckle_dir = FALSE
	var/buckle_lying = -1 //bed-like behavior, forces mob.lying = buckle_lying if != -1
	var/buckle_require_restraints = FALSE //require people to be handcuffed before being able to buckle. eg: pipes
	LAZY_VAR(/mob/living, buckled_mob)
	var/sinkable = TRUE // If the obj can sink in deep water

	var/explosion_resistance

	var/origin_tech = null	//Used by R&D to determine what research bonuses it grants.
	var/reliability = 100	//Used by SOME devices to determine how reliable they are.
	/// TRUE when this object's vital-loop callback is purely ambient/cosmetic and may stride or pause outside active Sparse Bubble Atlas regions.
	var/tmp/ambient_dormant_ok = FALSE

/obj/examine(mob/user,distance=-1)
	..(user,distance)
	if (magic_repo_id)
		magic_repo_examine(user) // repository.dm; only its keepers learn anything
	if (arcane_altar_deity)
		arcane_altar_examine(user) // arcane_altars.dm; only its god's magic users learn anything
	if (arcane_ward_charges)
		arcane_ward_examine(user) // arcane_ward.dm
	machine_examine_recipe_parts(src, user) // machine_slots.dm: parts of things built from machine parts
	furniture_examine_joints(src, user) // furniture_joints.dm: pegged furniture's joints
	var/obj/structure/driven = src
	if (istype(driven) && driven.drive_draw > 0)
		mechanical_drive_examine(driven, user) // mechanical_power.dm: torque, power and stalls of its drive
	if (istype(driven))
		driven.examine_standing(user) // firm_hold.dm
	return distance == -1 || within_reach(src, user, distance)

/// Lets what M rides take a facing key (Ctrl+direction) for itself. Returns TRUE when it was used.
/obj/proc/rider_face(mob/M, ndir)
	return FALSE

/// Shared touch admission for structures and stationary guns. Keep caller-specific
/// can_touch wrappers and the original rejection/feedback order.
/obj/proc/can_physically_interact(var/mob/user)
	if (!user)
		return FALSE
	if (!Adjacent(user))
		return FALSE
	if (user.restrained() || user.buckled)
		to_chat(user, SPAN_NOTICE("You need your hands and legs free for this."))
		return FALSE
	if (user.stat || user.paralysis || user.sleeping || user.lying || user.weakened)
		return FALSE
	return TRUE

/// A matrix turned by x degrees.
/obj/proc/matrixangle(x)
	var/matrix/M = matrix()
	M.Turn(x)
	return M

/obj/Destroy()
	if (faith_credit_by)
		faith_credit_take_back() // faith_houses.dm
	if (powersource)
		var/obj/structure/cable/C = powersource
		powersource.update_power(-powerneeded, 1, src)
		powersource.connections -= src
		SET_LAZY(powersource, null)
		C.update_power_leads()
	processing_objects -= src
	return ..()

/obj/Topic(href, href_list, var/datum/topic_state/state = default_state)
	if (..())
		return TRUE

	// In the far future no checks are made in an overriding Topic() beyond if (..()) return
	// Instead any such checks are made in CanUseTopic()
	if (CanUseTopic(usr, state, href_list) == STATUS_INTERACTIVE)
		CouldUseTopic(usr)
		return FALSE

	CouldNotUseTopic(usr)
	return TRUE

/obj/CanUseTopic(var/mob/user, var/datum/topic_state/state)
	if (user.CanUseObjTopic(src))
		return ..()
	to_chat(user, SPAN_DANGER("\icon[getFlatIcon(src)]Access Denied!"))
	return STATUS_CLOSE
/// Hook to refresh the turf this object stands on. TRUE by default.
/obj/proc/updateturf()
	return TRUE
// for cover floors

/// Returns TRUE when this mob may use object topics. TRUE by default.
/mob/proc/CanUseObjTopic()
	return TRUE

/// Records that user used this object's window.
/obj/proc/CouldUseTopic(var/mob/user)
	user.AddTopicPrint(src)
	if (ishuman(user))
		var/mob/living/human/H = user
		H.limb_window(src) // furniture_use.dm

/// Records this mob's hidden print on target.
/mob/proc/AddTopicPrint(var/obj/target)
	target.add_hiddenprint(src)

/mob/living/AddTopicPrint(var/obj/target)
	if (Adjacent(target))
		target.add_fingerprint(src)
	else
		target.add_hiddenprint(src)


/// Called when user is refused this object's window. Does nothing by default.
/obj/proc/CouldNotUseTopic(var/mob/user)
	// Nada

/// Hook called when this item is used on obj O by user. Does nothing by default.
/obj/item/proc/is_used_on(obj/O, mob/user)

/// Per-tick processing for objects in processing_objects; the default removes the object from the list.
/obj/proc/process()
	processing_objects -= src
	return FALSE

/// Refreshes this object's window for everyone using it nearby, including usr.
/obj/proc/updateUsrDialog()
	// Windows drawn by the interface manager refresh themselves; the rest are
	// redrawn for whoever is still using this object.
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)
	if (in_use)
		var/is_in_use = FALSE
		var/list/nearby = viewers(1, src)
		for (var/mob/M in nearby)
			if ((M.client && M.using_object == src))
				is_in_use = TRUE
				attack_hand(M)

		// check for TK users

/*		if (istype(usr, /mob/living/human))
			if (istype(usr.l_hand, /obj/item/tk_grab) || istype(usr.r_hand, /obj/item/tk_grab/))
				if (!(usr in nearby))
					if (usr.client && usr.using_object==src)
						is_in_use = TRUE
						attack_hand(usr)*/
		in_use = is_in_use

/// Refreshes this object's window for everyone still using it nearby.
/obj/proc/updateDialog()
	// Check that people are actually using the machine. If not, don't update anymore.
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)
	if (in_use)
		var/list/nearby = viewers(1, src)
		var/is_in_use = FALSE
		for (var/mob/M in nearby)
			if ((M.client && M.using_object == src))
				is_in_use = TRUE
				interact(M)
		if (!is_in_use)
			in_use = FALSE

/obj/attack_ghost(mob/user)
	ui_interact(user)
	..()

/// Redraws the object's icon. Does nothing by default.
/obj/proc/update_icon()
	return

/// Clears the object this mob is using.
/mob/proc/unset_using_object()
	// A manned gun is let go of properly (Reset Machine, closing a window,
	// opening another machine), so the gunner's drawn offset is restored
	// instead of being left shifted.
	var/obj/item/weapon/gun/projectile/automatic/stationary/HMG = using_object
	if (istype(HMG) && HMG.used_by_mob == src)
		HMG.stopped_using(src, FALSE)
	SET_WEAK(using_object, null)

/// Sets AM as the object this mob is using, releasing any previous one.
/mob/proc/set_using_object(var/atom/movable/AM)
	if (using_object)
		unset_using_object()
	SET_WEAK(using_object, AM)
	if (isobj(AM))
		var/obj/O = AM
		O.in_use = TRUE

/// Releases the drone this mob is controlling and returns their view to themselves.
/mob/proc/unset_using_drone()
	if (using_drone)
		using_drone.is_moving = FALSE
		using_drone.controller = null
		using_drone = null
	if (client)
		client.eye = src
		client.perspective = MOB_PERSPECTIVE

/// Sets RC as the drone controller this mob is using, releasing any previous one.
/mob/proc/set_using_drone(var/obj/item/drone_controller/RC)
	if (using_drone)
		unset_using_drone()
	if (RC)
		using_drone = RC
		using_drone.controller = src
		if (client)
			client.eye = using_drone.connected_drone
			client.perspective = EYE_PERSPECTIVE

/// Refreshes the item's dialog for the mob holding it.
/obj/item/proc/updateSelfDialog()
	var/mob/M = loc
	if (istype(M) && M.client && M.using_object == src)
		attack_self(M)

/// Hides the object (under flooring) or shows it again.
/obj/proc/hide(var/hide)
	// What stands on a storey is hidden by its storey's own level, not by flooring: the turf changing under it leaves that be (multiz/loft_storeys.dm).
	if (storey_from_hide_level(invisibility))
		return
	invisibility = hide ? INVISIBILITY_MAXIMUM : initial(invisibility)

/// Whether the object sits under the floor (level 1).
/obj/proc/hides_under_flooring()
	return level == TRUE

/// Set TRUE on objects that override hear_talk() so speech skips non-listening objects.
/obj/var/hears_speech = FALSE
/obj/structure/telecom/station/hears_speech = TRUE

/// Called when M says text nearby. Does nothing by default.
/obj/proc/hear_talk(mob/M as mob, text, verb, datum/language/speaking)
	//if (talking_atom)
		//talking_atom.catchMessage(text, M)
/*
	var/mob/mo = locate(/mob) in src
	if (mo)
		var/rendered = "<span class='game say'><span class='name'>[M.name]: </span> <span class='message'>[text]</span></span>"
		mo.show_message(rendered, 2)
		*/
	return

/// Called when M emotes nearby. Does nothing by default.
/obj/proc/see_emote(mob/M as mob, text, var/emote_type)
	return

/// Shows a message to the object. Does nothing by default.
/obj/proc/show_message(msg, type, alt, alt_type)//Message, type of message (1 or 2), alternative message, alt message type (1 or 2)
	return

/// DAM_EDGE, DAM_SHARP and DAM_LASER flags for damage this object deals.
/obj/proc/damage_flags()
	. = 0
	if(has_edge(src))
		. |= DAM_EDGE
	if(is_sharp(src))
		. |= DAM_SHARP
		if(damtype == BURN)
			. |= DAM_LASER

/// The object's second use-in-hand action. Does nothing by default.
/obj/proc/secondary_attack_self(mob/living/human/user)
	return

/// Configured cadence in seconds, not wall time since the previous callback.
/// Legacy process signatures may take actors/items: never forward this argument.
/obj/proc/process_interval(configured_seconds)
	return process()

/// Preserve a probability calibrated per two-second legacy object callback.
/// Independent-event survival composes across configured intervals.
/proc/object_interval_probability(percent, configured_seconds)
	if (configured_seconds <= 0 || percent <= 0)
		return 0
	if (percent >= 100)
		return 100
	if (configured_seconds == 2)
		return percent
	return 100 * (1 - (1 - percent / 100) ** (configured_seconds / 2))

/// Something a character can pick up, carry, wear or use in the hand.
///
/// Covers pick-up and drop, equip slots, attack values, storage size and the in-hand and worn icons.
/obj/item
	name = "item"
	icon = 'icons/obj/items.dmi'
	w_class = ITEM_SIZE_NORMAL
	layer = 3.01 // stops supply drop items from appearing under their crate
	mouse_drag_pointer = MOUSE_ACTIVE_POINTER

	var/nodrop = FALSE
	var/list/actions = list() //list of /datum/action's that this item has.
	var/image/blood_overlay = null //this saves our blood splatter overlay, which will be processed not to go over the edges of the sprite
	var/image/shit_overlay = null
	var/image/piss_overlay = null
	var/abstract = FALSE
	var/health = null
	var/maxhealth
	var/burning = null
	var/hitsound = null
	var/storage_cost = null
	var/slot_flags = 0		//This is used to determine on which slots an item can fit.
	var/no_attack_log = FALSE			//If it's an item we don't want to log attack_logs with, set this to TRUE
	pass_flags = PASSTABLE
	var/obj/item/master = null
	var/list/attack_verb = list() //Used in attackby() to say how something was attacked "[x] has been [z.attack_verb] by [y] with [z]"
	var/force = FALSE
	var/amount = 1
	var/value = 0 //the cost of an item.

	var/fertilizer_value = 0 // the value as fertilizer

	var/sharpness = 0
	var/tool_flags = 0 // TOOL_* qualities, see code/__defines/tools.dm and is_tool()
	var/tool_material // material name of a plain tool that is not a material item, see tool_material_name()

	var/heat_protection = FALSE //flags which determine which body parts are protected from heat. Use the HEAD, UPPER_TORSO, LOWER_TORSO, etc. flags. See setup.dm
	var/cold_protection = FALSE //flags which determine which body parts are protected from cold. Use the HEAD, UPPER_TORSO, LOWER_TORSO, etc. flags. See setup.dm
	var/max_heat_protection_temperature //Set this variable to determine up to which temperature (IN KELVIN) the item protects against heat damage. Keep at null to disable protection. Only protects areas set by heat_protection flags
	var/min_cold_protection_temperature //Set this variable to determine down to which temperature (IN KELVIN) the item protects against cold damage. FALSE is NOT an acceptable number due to if (varname) tests!! Keep at null to disable protection. Only protects areas set by cold_protection flags

	var/datum/action/item_action/action = null
	var/action_button_name //It is also the text which gets displayed on the action button. If not set it defaults to 'Use [name]'. If it's not set, there'll be no button.
	var/action_button_is_hands_free = FALSE //If TRUE, bypass the restrained, lying, and stunned checks action buttons normally test for

	//This flag is used to determine when items in someone's inventory cover others. IE helmets making it so you can't see glasses, etc.
	//It should be used purely for appearance. For gameplay effects caused by items covering body parts, use body_parts_covered.
	var/flags_inv = FALSE
	var/body_parts_covered = FALSE //see setup.dm for appropriate bit flags

	var/item_flags = FALSE //Miscellaneous flags pertaining to equippable objects.

	//var/heat_transfer_coefficient = TRUE //0 prevents all transfers, TRUE is invisible
	var/permeability_coefficient = TRUE // for chemicals/diseases
	var/siemens_coefficient = TRUE // for electrical admittance/conductance (electrocution checks and shit)
	var/slowdown = FALSE // How much clothing is slowing you down. Negative values speeds you up
	var/canremove = TRUE //Mostly for Ninja code at this point but basically will not allow the item to be removed if set to 0. /N
	var/list/armor = list(melee = FALSE, arrow = FALSE, gun = FALSE, energy = FALSE, bomb = FALSE, bio = FALSE, rad = FALSE)

	var/icon_override = null  //Used to override hardcoded clothing dmis in human clothing proc.

	//** These specify item/icon overrides for _slots_

	var/list/item_state_slots = list() //overrides the default item_state for particular slots.

	/// Used to specify the icon file to be used when the item is worn. If not set the default icon for that slot will be used.
	/// If icon_override or sprite_sheets are set they will take precedence over this, assuming they apply to the slot in question.
	/// Only slot_l_hand/slot_r_hand are implemented at the moment. Others to be implemented as needed.
	var/list/item_icons = list()

	var/dropsound = 'sound/effects/drop_default.ogg'

	// Weight variable
	var/weight = 0
	var/heavy = FALSE

	var/list/basematerials = list()

	var/equiptimer = 0 //if it takes some time to equip to a active hand (e.g. guns)

	var/dried_type = null //Item, that will appear after drying (or dehydrating) process
	var/dry_size = null //How many units will a drying item take in a dehydrator or dryer; dehydrator have 4 rows with 3 units each
	
	var/is_contraband = FALSE //For now, used by dogs to detect the contraband item

/obj/item/New()
	maxhealth = health
	..()
	maxhealth = health
	if (!istype(src, /obj/item/ammo_casing))
		register_abandoned_item()
	storey_made_settle() // storey_world_queries.dm: made up on a storey, it stays there

/obj/item/equipped()
	reset_abandonment()
	..()
	var/mob/M = loc
	if (!istype(M))
		return
	if (M.l_hand)
		M.l_hand.update_held_icon()
	if (M.r_hand)
		M.r_hand.update_held_icon()

/obj/item/Destroy()
	// The lighting part of Destroy() clears loc raw, so the tile's Exited() never runs for a deleted item.
	if (isturf(loc))
		item_pile_mark(loc) // the identical items hidden under it need a new top one (item_piles.dm)
	// Shared inventory badges must not retain a queued item through vis_locs.
	if (slot_count_badge)
		vis_contents -= slot_count_badge
		slot_count_badge = null
	if (extraction_surface_source?.service) extraction_surface_source.service.observe_disposal(src)
	unregister_abandoned_item()
	arcane_enchant_forget() // arcane_enchant.dm
	if (relic_id)
		divine_relic_forget() // divine_relics.dm
	actions = list()
	if (ismob(loc))
		var/mob/m = loc
		m.drop_from_inventory(src)
		m.update_inv_r_hand()
		m.update_inv_l_hand()
		loc = null
	return ..()

/// Whether the item has a cutting edge; a gun counts when its bayonet does.
/obj/item/proc/has_edge()
	. = FALSE
	if (edge)
		. = TRUE
	else
		if (istype(src, /obj/item/weapon/gun))
			var/obj/item/weapon/gun/G = src
			if (G.bayonet)
				. = TRUE

///Checks if the item is being held by a mob, and if so, updates the held icons
/obj/item/proc/update_held_icon()
	if (ismob(loc))
		var/mob/M = loc
		if (M.l_hand == src)
			M.update_inv_l_hand()
		else if (M.r_hand == src)
			M.update_inv_r_hand()

/obj/item/ex_act(severity)
	switch(severity)
		if (1.0)
			qdel(src)
			return
		if (2.0)
			if (prob(50))
				qdel(src)
				return
		if (3.0)
			if (prob(5))
				qdel(src)
				return
		else
	return

/obj/item/examine(mob/user, var/distance = -1)
	var/size
	switch(w_class)
		if (1.0)
			size = "tiny"
		if (2.0)
			size = "small"
		if (3.0)
			size = "normal-sized"
		if (4.0)
			size = "bulky"
		if (5.0)
			size = "huge"
	var/decay_notice = abandonment_notice()
	. = ..(user, distance, "", "It is a [size] item.[decay_notice]")
	arcane_examine(user)
	if (relic_id)
		divine_relic_examine(user) // divine_relics.dm
	substance_examine(user) // faction_substances.dm
	heap_examine(user) // item_heaps.dm
	var/turf/site = loc
	if (isturf(site) && length(site.item_pile_labels?[src]))
		var/count_text = item_pile_count_text(user, site, src, group_only = TRUE)
		if (count_text)
			to_chat(user, "There are [count_text] in this group.")
	coating_examine(user) // poison_coatings.dm
	crafted_examine(user) // crafting_quality.dm
	attack_style_examine(user) // attack_styles.dm

/obj/item/attack_hand(mob/user as mob)
	if (extraction_surface_source)
		var/obj/effect/extraction_surface_source/S = extraction_surface_source
		var/mob/living/human/H = user
		if (istype(H) && S.service) S.service.claim_root(S, H, src)
		return
	if (isturf(loc) && anchored) return
	if (!user) return
	if (is_stool(src) && stool_sitter())
		user_unbuckle_mob(user) // whoever sits on it gets up first
		return
	if (magic_repo_id && magic_repo_move_refused(user)) return // repository_wards.dm
	if (barracks_safe_room_take_refused(user, src)) return // barracks_safe_rooms.dm
	if (istype(user, /mob/living/human))
		var/mob/living/human/HM = user
		if (HM.werewolf && HM.body_build.name != "Default") return
	// Out of a bag through the storage strip: the storage window's move time.
	var/hand_slot = 0
	var/mob/living/human/holder = user
	var/obj/item/weapon/storage/source = loc
	var/obj/item/weapon/storage/drawn_from
	if (istype(source))
		if (istype(holder) && holder.client && (source in storage_window_carried_holders(holder)))
			hand_slot = holder.hand ? slot_l_hand : slot_r_hand
			if (holder.get_equipped_item(hand_slot) || !inventory_drag_hand_usable(hand_slot, holder))
				return
		if (!storage_strip_take_wait(user, src))
			return
	if (do_after(user,equiptimer, src, needhand = !hand_slot, can_move = equiptimer))
		if (hand_slot && (QDELETED(source) || loc != source || !(source in storage_window_carried_holders(holder)) || !source.storage_contents_accessible() || holder.get_equipped_item(hand_slot) || holder.restrained() || !inventory_drag_hand_usable(hand_slot, holder)))
			return
		if (src in range(1,user))
			var/turf/stoop_from = isturf(loc) ? loc : null
			var/worn_slot = istype(holder) && loc == holder ? holder.limb_worn_slot(src) : null
			if (hasorgans(user))
				var/mob/living/human/H = user
				var/obj/item/organ/external/temp = H.organs_by_name["r_hand"]
				if (hand_slot ? hand_slot == slot_l_hand : user.hand)
					temp = H.organs_by_name["l_hand"]
				if (temp && !temp.is_usable())
					to_chat(user, SPAN_NOTICE("You try to move your [temp.name], but cannot!"))
					return
				if (!temp)
					to_chat(user, SPAN_NOTICE("You try to use your hand, but realise it is no longer attached!"))
					return
			pickup(user)
			if (istype(loc, /obj/item/weapon/storage))
				var/obj/item/weapon/storage/S = loc
				if (S.remove_from_storage(src))
					drawn_from = S

			throwing = FALSE
			if (loc == user)
				if (!user.unEquip(src))
					return
			else
				if (isliving(loc))
					return
			if (hand_slot)
				inventory_drag_put_in_hand(hand_slot, holder)
			else
				user.put_in_active_hand(src)
			if (drawn_from)
				restore_lanyard_draw(drawn_from, holder)
			pickup(user)
			if (istype(holder) && loc == holder)
				holder.limb_took(worn_slot, drawn_from)
			if (stoop_from && loc == user && ishuman(user))
				var/mob/living/human/stooper = user
				stooper.body_motion_stoop(stoop_from)
				haul_from = stoop_from // faction_work_orders.dm
				haul_from_storey = storey_of(stooper)
		else
			if (!isturf(src.loc))
				if (hasorgans(user))
					var/mob/living/human/H = user
					var/obj/item/organ/external/temp = H.organs_by_name["r_hand"]
					if (hand_slot ? hand_slot == slot_l_hand : user.hand)
						temp = H.organs_by_name["l_hand"]
					if (temp && !temp.is_usable())
						to_chat(user, SPAN_NOTICE("You try to move your [temp.name], but cannot!"))
						return
					if (!temp)
						to_chat(user, SPAN_NOTICE("You try to use your hand, but realise it is no longer attached!"))
						return
				pickup(user)
				if (istype(loc, /obj/item/weapon/storage))
					var/obj/item/weapon/storage/S = loc
					if (S.remove_from_storage(src))
						drawn_from = S

				throwing = FALSE
				if (loc == user)
					if (!user.unEquip(src))
						return
				else
					if (isliving(loc))
						return
				if (hand_slot)
					inventory_drag_put_in_hand(hand_slot, holder)
				else
					user.put_in_active_hand(src)
				if (drawn_from)
					restore_lanyard_draw(drawn_from, holder)
				pickup(user)
				if (loc == holder)
					holder.limb_took(null, drawn_from)
	return

/// Due to storage type consolidation this should get used more now.
/// I have cleaned it up a little, but it could probably use more.  -Sayu
/obj/item/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (extraction_surface_source) return
	if (istype(W,/obj/item/weapon/storage))
		var/obj/item/weapon/storage/S = W
		if (S.use_to_pickup)
			if (S.collection_mode) //Mode is set to collect all items on a tile and we clicked on a valid one.
				if (isturf(loc))
					var/list/rejections = list()
					var/success = FALSE
					var/failure = FALSE

					for (var/obj/item/I in loc)
						if (I.type in rejections) // To limit bag spamming: any given type only complains once
							continue
						if (!S.can_be_inserted(I))	// Note can_be_inserted still makes noise when the answer is no
							rejections += I.type	// therefore full bags are still a little spammy
							failure = TRUE
							continue
						success = TRUE
						S.handle_item_insertion(I, TRUE)	//The TRUE stops the "You put the [src] into [S]" insertion message from being displayed.
					if (success && !failure)
						to_chat(user, SPAN_NOTICE("You put everything in [S]."))
					else if (success)
						to_chat(user, SPAN_NOTICE("You put some things in [S]."))
					else
						to_chat(user, SPAN_NOTICE("You fail to pick up anything with \the [S]."))

			else if (S.can_be_inserted(src))
				S.handle_item_insertion(src)

	return

/// M speaks text into the item (radios and the like). Does nothing by default.
/obj/item/proc/talk_into(mob/M as mob, text)
	return

/// Called when user moves while carrying the item from old_loc. Does nothing by default.
/obj/item/proc/moved(mob/user as mob, old_loc as turf)
	return

/// Extra reason the item cannot be dropped. FALSE by default.
/obj/item/proc/nodrop_special_check()
	return FALSE

/// Extra reason the item cannot be thrown. FALSE by default.
/obj/item/proc/nothrow_special_check()
	return FALSE

/// apparently called whenever an item is removed from a slot, container, or anything else.
/obj/item/proc/dropped(mob/user as mob)
	loft_item_settle(user) // loft_storeys.dm: put down up on a loft, it stays there
	reset_abandonment()
	grip_tightened = FALSE
	plane = GAME_PLANE
	spawn (1)
		if (dropsound)
			if (!istype(src, /obj/item/clothing/mask/smokable) && !istype(src, /obj/item/weapon/paper) && !istype(src, /obj/item/weapon/pen))
				if (istype(loc, /turf) && (w_class > ITEM_SIZE_TINY || dropsound != 'sound/effects/drop_default.ogg'))
					playsound(loc, dropsound, 100, TRUE)
		if (istype(src, /obj/item/weapon/leech))
			new/mob/living/simple_animal/leech(src.loc)
			qdel(src)

/// called just as an item is picked up (loc is not yet changed)
/obj/item/proc/pickup(mob/user)
	heap_split_one() // item_heaps.dm: take one item, leave the rest
	clear_throw_launch()
	throw_flight_token = null
	reset_abandonment()
	if (buckled_mob && is_stool(src))
		unbuckle_mob()

/// called when this item is removed from a storage item, which is passed on as S. The loc variable is already set to the new destination before this is called.
/obj/item/proc/on_exit_storage(obj/item/weapon/storage/S as obj)
	reset_abandonment()
	lanyard_tied = FALSE

/// called when this item is added into a storage item, which is passed on as S. The loc variable is already set to the storage item.
/obj/item/proc/on_enter_storage(obj/item/weapon/storage/S as obj)
	loft_item_lift() // loft_storeys.dm
	reset_abandonment()
	if(istype(src,/obj))
		var/obj/O = src
		if(O.invisibility >= 100)
			O.invisibility = FALSE //Removes item's invisibility to prevent unclickable items in storage
	return

/// called when we're equipped to a slot
/obj/item/proc/on_changed_slot()
	for (var/obj/item/I in contents)
		I.on_changed_slot()

/// called when "found" in pockets and storage items. Returns TRUE if the search should end.
/obj/item/proc/on_found(mob/finder as mob)
	return

/// called after an item is placed in an equipment slot
/// user is mob that equipped it
/// slot uses the slot_X defines found in setup.dm
/// for items that can be placed in multiple slots
/// note this isn't called during the initial dressing of a player
/obj/item/proc/equipped(var/mob/user, var/slot)
	loft_item_lift() // loft_storeys.dm
	if (relic_id)
		divine_relic_handled() // divine_relics.dm
	layer = 20
	plane = HUD_PLANE
	if (user.client)	user.client.screen |= src
	if (user.pulling == src) user.stop_pulling()
	return

///Defines which slots correspond to which slot flags
var/list/global/slot_flags_enumeration = slot_flags_enumeration_table()
/// Returns the table that maps each inventory slot to its slot flag.
/proc/slot_flags_enumeration_table()
	return list(
	"[slot_wear_mask]" = SLOT_MASK,
	"[slot_back]" = SLOT_BACK,
	"[slot_wear_suit]" = SLOT_OCLOTHING,
	"[slot_gloves]" = SLOT_GLOVES,
	"[slot_shoes]" = SLOT_FEET,
	"[slot_shoulder]" = SLOT_SHOULDER,
	"[slot_belt]" = SLOT_BELT,
	"[slot_head]" = SLOT_HEAD,
	"[slot_l_ear]" = SLOT_EARS|SLOT_TWOEARS,
	"[slot_r_ear]" = SLOT_EARS|SLOT_TWOEARS,
	"[slot_w_uniform]" = SLOT_ICLOTHING,
	"[slot_wear_id]" = SLOT_ID,
	"[slot_eyes]" = SLOT_EYES,
	"[slot_accessory]" = SLOT_ACCESSORY,
	)

///the mob M is attempting to equip this item into the slot passed through as 'slot'. Return TRUE if it can do this and FALSE if it can't.
///If you are making custom procs but would like to retain partial or complete functionality of this one, include a 'return ..()' to where you want this to happen.
///Set disable_warning to TRUE if you wish it to not give you outputs.
///Should probably move the bulk of this into mob code some time, as most of it is related to the definition of slots and not item-specific
/obj/item/proc/mob_can_equip(M as mob, slot, disable_warning = FALSE)

	if (!slot) return FALSE
	if (!M) return FALSE

	if (!ishuman(M)) return FALSE

	var/mob/living/human/H = M
	var/list/mob_equip = list()
	if (H.species.hud && H.species.hud.equip_slots)
		mob_equip = H.species.hud.equip_slots

	if (H.species && !(slot in mob_equip))
		return FALSE

	if (H.crab && (slot == slot_shoes || slot == slot_gloves))
		return FALSE

	//First check if the item can be equipped to the desired slot.
	if ("[slot]" in slot_flags_enumeration)
		var/req_flags = slot_flags_enumeration["[slot]"]
		if (!(req_flags & slot_flags))
			return FALSE

	//Next check that the slot is free
	if (H.get_equipped_item(slot))
		return FALSE

	//Next check if the slot is accessible.
	var/mob/_user = disable_warning? null : H
	if (!H.slot_is_accessible(slot, src, _user))
		return FALSE
	var/obj/item/clothing/under/uniform = H.w_uniform
	//Lastly, check special rules for the desired slot.
	switch(slot)
		if (slot_l_ear, slot_r_ear)
			var/slot_other_ear = (slot == slot_l_ear)? slot_r_ear : slot_l_ear
			if ((w_class > ITEM_SIZE_TINY) && !(slot_flags & SLOT_EARS))
				return FALSE
			if ((slot_flags & SLOT_TWOEARS) && H.get_equipped_item(slot_other_ear))
				return FALSE
		if (slot_wear_id)
			if (!H.w_uniform && (slot_w_uniform in mob_equip))
				if (!disable_warning)
					to_chat(H, "<span class='warning'>You need clothes before you can hang this [name].</span>")
				return FALSE
		if (slot_l_store, slot_r_store)
			if (!H.w_uniform && (slot_w_uniform in mob_equip))
				if (!disable_warning)
					to_chat(H, "<span class='warning'>You need clothes to put things in your pockets.</span>")
				return FALSE
			if (w_class > ITEM_SIZE_SMALL && (!(slot_flags & SLOT_POCKET)))
				return FALSE
			if (istype(src, /obj/item/weapon/gun))
				var/obj/item/weapon/gun/G = src
				if (G.silencer || !G.pocket)
					to_chat(H, "<span class='warning'>[G] doesn't fit in your pockets!</span>")
					return
		if (slot_handcuffed)
			if (!istype(src, /obj/item/weapon/handcuffs))
				return FALSE
		if (slot_legcuffed)
			if (!istype(src, /obj/item/weapon/legcuffs))
				return FALSE
		if (slot_in_backpack) //used entirely for equipping spawned mobs or at round start
			var/allow = FALSE
			if (H.back && istype(H.back, /obj/item/weapon/storage/backpack))
				var/obj/item/weapon/storage/backpack/B = H.back
				if (B.can_be_inserted(src,1))
					allow = TRUE
			if (!allow)
				return FALSE
		if (slot_accessory)
			if (!H.w_uniform && (slot_w_uniform in mob_equip))
				if (!disable_warning)
					to_chat(H, "<span class='warning'>You need clothes before you can attach this [name].</span>")
				return FALSE
			if (uniform.accessories.len && !uniform.can_attach_accessory(src))
				if (!disable_warning)
					to_chat(H, "<span class='warning'>You already have an accessory of this type attached to your [uniform].</span>")
				return FALSE
	return TRUE

/// Whether M can take the item off slot; disable_warning hides the message.
/obj/item/proc/mob_can_unequip(mob/M, slot, disable_warning = FALSE)
	if (!slot) return FALSE
	if (!M) return FALSE
	if (istype(src, /obj/item/clothing/shoes/football) || istype(src, /obj/item/clothing/under/football))
		return FALSE
	if (!canremove)
		return FALSE
	if (!M.slot_is_accessible(slot, src, disable_warning? null : M))
		return FALSE
	return TRUE

/obj/item/verb/verb_pickup()
	set src in oview(1)
	set category = null
	set name = "Pick up"

	if (!(usr)) //BS12 EDIT
		return
	// Same gate as clicking the item (ClickOn): sitting in a chair turns off
	// canmove but still lets you reach, so canmove is not checked here.
	if (usr.stat || usr.paralysis || usr.stunned || usr.weakened)
		return
	if (!Adjacent(usr))
		to_chat(usr, "<span class='warning'>You can't reach that.</span>")
		return
	if ((!istype(usr, /mob/living/human)))//Is humanoid, and is not a brain
		to_chat(usr, "<span class='warning'>You can't pick things up!</span>")
		return
	if ( usr.stat || usr.restrained() )//Is not asleep/dead and is not restrained
		to_chat(usr, "<span class='warning'>You can't pick things up!</span>")
		return
	if (anchored) //Object isn't anchored
		to_chat(usr, "<span class='warning'>You can't pick that up!</span>")
		return
	if (!usr.hand && usr.r_hand) //Right hand is not full
		to_chat(usr, "<span class='warning'>Your right hand is full.</span>")
		return
	if (usr.hand && usr.l_hand) //Left hand is not full
		to_chat(usr, "<span class='warning'>Your left hand is full.</span>")
		return
	if (!istype(loc, /turf)) //Object is on a turf
		to_chat(usr, "<span class='warning'>You can't pick that up!</span>")
		return
	//All checks are done, time to pick it up!
	usr.UnarmedAttack(src)
	return

///This proc is executed when someone clicks the on-screen UI button. To make the UI button show, set the 'icon_action_button' to the icon_state of the image of the button in screen1_action.dmi
///The default action is attack_self().
///Checks before we get to here are: mob is alive, mob is not restrained, paralyzed, asleep, resting, laying, item is on the mob.
/obj/item/proc/ui_action_click()
	attack_self(usr)

//RETURN VALUES
//handle_shield should return a positive value to indicate that the attack is blocked and should be prevented.
//If a negative value is returned, it should be treated as a special return value for bullet_act() and handled appropriately.
//For non-projectile attacks this usually means the attack is blocked.
//Otherwise should return FALSE to indicate that the attack is not affected in any way.
/// Chance for the item to block an attack on user; returns TRUE when it blocked. FALSE by default.
/obj/item/proc/handle_shield(mob/user, var/damage, atom/damage_source = null, mob/attacker = null, var/def_zone = null, var/attack_text = "the attack")
	return FALSE

/// user stabs M in the eyes with the item, unless a mask or helmet covers them.
/obj/item/proc/eyestab(mob/living/human/M as mob, mob/living/human/user as mob)

	var/mob/living/human/H = M
	if (istype(H))
		for (var/obj/item/protection in list(H.head, H.wear_mask))
			if (protection && (protection.body_parts_covered & EYES))
				// you can't stab someone in the eyes wearing a mask!
				to_chat(user, SPAN_WARNING("You're going to need to remove the eye covering first."))
				return

	if (!M.has_eyes())
		to_chat(user, SPAN_WARNING("You cannot locate any eyes on [M]!"))
		return

	user.append_attack_log("\[[time_stamp()]\]<font color='red'> Attacked [M.name] ([M.ckey],[M.stat]) with [name] (INTENT: [uppertext(user.a_intent)])</font>")
	M.append_attack_log("\[[time_stamp()]\]<font color='orange'> Attacked by [user.name] ([user.ckey]) with [name] (INTENT: [uppertext(user.a_intent)])</font>")
	msg_admin_attack("[user.name] ([user.ckey]) attacked [M.name] ([M.ckey]) with [name] (INTENT: [uppertext(user.a_intent)]) (<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[user.x];Y=[user.y];Z=[user.z]'>JMP</a>)", user.ckey, M.ckey) //BS12 EDIT ALG
	if (user.tactic == "rush")
		user.setClickCooldown(cooldownw*0.85)
	else
		user.setClickCooldown(cooldownw)
	user.do_attack_animation(M)

	add_fingerprint(user)

	if (istype(H))
		if (prob(80) && H != user)
			var/list/see = get_mobs_or_objects_in_view(7,src) | viewers(7,src) // The following to line 529 is a gutted mob.visible_message(), consider updating the proc to have a list of ignored mobs as an argument.

			for (var/I in see)
				if (ismob(I))
					if(I != M && I != user) // If we see M or user in the for loop, skip them.
						var/mob/X = I
						if (X.see_invisible >= invisibility) // Cannot view the invisible
							X.show_message("[M] tried to stab [user] in the eyes with \the [src] but missed!", TRUE)
			to_chat(M, SPAN_WARNING("[user] tried to stab you in the eyes with \the [src] but missed!"))
			to_chat(user, SPAN_WARNING("You tried to stab [M] in the eyes with \the [src] but missed!"))
			return

		var/obj/item/organ/eyes/eyes = H.internal_organs_by_name["eyes"]

		if (H != user)	
			var/list/see = get_mobs_or_objects_in_view(7,src) | viewers(7,src) // The following to line 531 is a gutted mob.visible_message(), consider updating the proc to have a list of ignored mobs as an argument.

			for (var/I in see)
				if (ismob(I))
					if(I != M && I != user) // If we see M or user in the for loop, skip them.
						var/mob/Xx = I
						if (Xx.see_invisible >= invisibility) // Cannot view the invisible
							Xx.show_message("[M] has been stabbed in the eyes by [user] with \the [src]!", TRUE)
			to_chat(M, SPAN_DANGER("[user] stabs you in the eyes with \the [src]!"))
			to_chat(user, SPAN_DANGER("You stab [M] in the eyes with \the [src]!"))
		else
			user.visible_message("<span class = 'danger'>[user] has stabbed \himself in the eye with \the [src]!</span>", "<span class = 'danger'>You stab yourself in the eyes with \the [src]!</span>")
		eyes.damage += rand(3,4)
		if (eyes.damage >= eyes.min_bruised_damage)
			if (prob(50))
				if (M.stat != 2)
					M.visible_message("[M] drops what they're holding and clutches at their eyes!", "You drop what you're holding and clutch at your eyes!")
					M.drop_item()
				M.eye_blurry += 10
				M.Paralyse(1)
				M.Weaken(3)
			if (eyes.damage >= eyes.min_broken_damage)
				if (M.stat != 2)
					to_chat(M, SPAN_WARNING("You go blind!"))
					M.dizziness += 5
		var/obj/item/organ/external/affecting = H.get_organ("head")
		if (affecting.take_damage(7))
			M:UpdateDamageIcon()
	else
		M.take_organ_damage(7)
	M.eye_blurry += rand(3,4)
	return

/// Removes all copies of the generated blood mask, retaining other overlays.
/obj/item/proc/remove_blood_appearance()
	if (!blood_overlay)
		return FALSE
	. = FALSE
	// BYOND stores appearances by value. Duplicates and old colours
	// can outlive the current image, but share its generated icon.
	for (var/i = overlays.len; i >= 1; i--)
		var/image/stain = overlays[i]
		if (stain.icon == blood_overlay.icon)
			overlays.Cut(i, i + 1)
			. = TRUE

/obj/item/clean_blood()
	. = ..()
	if (!blood_overlay && blood_DNA && blood_DNA.len)
		generate_blood_overlay()
	if (remove_blood_appearance())
		. = TRUE
	if (shit_overlay)
		overlays.Remove(shit_overlay)
		shit_overlay = null
	if (piss_overlay)
		overlays.Remove(piss_overlay)
		piss_overlay = null
	update_icon()
/obj/item/reveal_blood()
	if (was_bloodied && !fluorescent)
		fluorescent = TRUE
		blood_color = COLOR_LUMINOL
		if (!blood_overlay)
			generate_blood_overlay()
		blood_overlay.color = COLOR_LUMINOL
		update_icon()

/obj/item/add_blood(mob/living/human/M as mob)
	if (!..())
		return FALSE

/*	if (istype(src, /obj/item/weapon/melee/energy))
		return*/

	//if we haven't made our blood_overlay already
	if ( !blood_overlay )
		generate_blood_overlay()

	//apply the blood-splatter overlay if it isn't already in there
	if (!blood_DNA.len)
		remove_blood_appearance()
		blood_overlay.color = blood_color
		overlays += blood_overlay

	//if this blood isn't already in the list, add it
	if (istype(M))
		if (blood_DNA[M.dna.unique_enzymes])
			return FALSE //already bloodied with this blood. Cannot add more.
		blood_DNA[M.dna.unique_enzymes] = M.dna.b_type
	return TRUE //we applied blood to the item

var/global/list/item_blood_overlay_cache = list()

/// Makes the item's shared blood overlay image, once per icon and state.
/obj/item/proc/generate_blood_overlay()
	if (blood_overlay)
		return

	// One blended icon per icon and state, shared by every item that uses it;
	// each item still gets its own image because blood colour is set per item.
	// This used to scan every item in the world to hand the image to same-type items.
	var/cache_key = "[icon]|[icon_state]"
	var/icon/I = item_blood_overlay_cache[cache_key]
	if (!I)
		I = new /icon(icon, icon_state)
		I.Blend(new /icon('icons/effects/blood.dmi', rgb(255,255,255)),ICON_ADD) //fills the icon_state with white (except where it's transparent)
		I.Blend(new /icon('icons/effects/blood.dmi', "itemblood"),ICON_MULTIPLY) //adds blood and the remaining white areas become transparent
		item_blood_overlay_cache[cache_key] = I
	blood_overlay = image(I)

/// user holds the item up for everyone in view to inspect.
/obj/item/proc/showoff(mob/user)
	if (ishuman(user))
		var/mob/living/human/H = user
		H.limb_act("show", H.l_hand == src)
	for (var/mob/M in view(user))
		M.show_message("[user] holds up [src]. <a HREF=?src=\ref[M];lookitem=\ref[src]>Take a closer look.</a>",1)

/// Verb that shows the held item to people nearby.
/mob/living/human/verb/showoff()
	set name = "Show Held Item"
	set category = "IC"

	var/obj/item/I = get_active_hand()
	if (I && !I.abstract)
		I.showoff(src)

/// Drains the item's power. Unused; returns FALSE.
/obj/item/proc/pwr_drain()
	return FALSE // Process Kill

/obj/item/persistence_runtime_var(key)
	return key == "blood_overlay" || ..()

/// The item's weight.
/obj/item/proc/get_weight()
	return weight


///Kicking an item
/obj/item/kick_act(var/mob/living/user)
	if(!..())
		return
	if (ishuman(user))
		var/mob/living/human/H = user
		if (H.m_intent != "proning")
			var/turf/target = get_turf(src.loc)
			var/range = throw_range
			var/throw_dir = get_dir(user, src)
			for(var/i = 1; i < range; i++)
				var/turf/new_turf = get_step(target, throw_dir)
				target = new_turf
				if(new_turf && new_turf.density)
					break
			throw_at(target, rand(1,3), throw_speed)
			user.visible_message("[user] kicks \the [src.name].")
		else
			to_chat(user, SPAN_WARNING("You can't kick something while you're lying down!"))
			return
	else
		var/turf/target = get_turf(src.loc)
		var/range = throw_range
		var/throw_dir = get_dir(user, src)
		for(var/i = 1; i < range; i++)
			var/turf/new_turf = get_step(target, throw_dir)
			target = new_turf
			if(new_turf && new_turf.density)
				break
		throw_at(target, rand(1,3), throw_speed)
		user.visible_message("[user] kicks \the [src.name].")

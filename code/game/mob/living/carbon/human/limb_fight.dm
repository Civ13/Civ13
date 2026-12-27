// Blows, blocks, hits taken and working a gun, with the arm or leg that does it
// (engine: limb_acts.dm). Every attack comes through do_attack_animation(), every
// shot through body_motion_fire(), so new weapons get a fitting blow by themselves.
// Where the limbs can't be drawn, body_motion.dm still tilts the whole body.

/mob/living/human
	/// The blow the next attack animation shows, set by whoever knows better than the weapon does.
	var/tmp/limb_blow_next = null
	/// Which fist jabs next.
	var/tmp/limb_jab_left = FALSE

/// Returns the kind of blow an item in the hand strikes.
/mob/living/human/proc/limb_blow(obj/item/I)
	if (!I || istype(I, /obj/item/weapon/grab))
		switch (a_intent)
			if (I_DISARM)
				return "shove"
			if (I_GRAB)
				return "reach"
			if (I_HELP)
				return "touch"
		return "jab"
	if (istype(I, /obj/item/weapon/shield))
		return "shield bash"
	if (istype(I, /obj/item/weapon/gun))
		var/obj/item/weapon/gun/G = I
		return G.bayonet ? "bayonet" : (G.w_class >= ITEM_SIZE_LARGE ? "butt" : "chop")
	var/obj/item/weapon/material/twohanded/T = I
	var/both = istype(T) && T.wielded
	switch (I.current_attack_style())
		if (STAB)
			return both || limb_long(I) ? "thrust both" : "thrust"
		if (BASH)
			return both ? "chop both" : "chop"
	if (istype(I, /obj/item/weapon/material/spear) && !I.attack_style_options())
		return "thrust both"
	if (I.sharp && !I.edge)
		return "thrust"
	if (I.edge && I.w_class <= ITEM_SIZE_SMALL)
		return "stab"
	if (!I.edge || is_tool(I, TOOL_HATCHET) || istype(I, /obj/item/weapon/material/boarding_axe) || findtext("[I.type]", "axe"))
		return both ? "chop both" : (I.force >= 5 || I.edge ? "chop" : "tap")
	return both || limb_long(I) ? "slash both" : "slash"

/// Returns TRUE for a polearm, which takes both hands when the other is free.
/proc/limb_long(obj/item/I)
	return istype(I, /obj/item/weapon/material/spear)

/// Shows a blow at target with the limbs. Returns TRUE when they show it.
/mob/proc/limb_blow_at(atom/target)
	return FALSE

/mob/living/human/limb_blow_at(atom/target)
	var/blow = limb_blow_next || limb_blow(get_active_hand())
	limb_blow_next = null
	if (!target || target == src)
		return FALSE
	rise_from_ground(TRUE)
	var/left = hand
	if (blow == "jab")
		// Fists take turns, unless something is in one of them.
		if (!l_hand && !r_hand)
			limb_jab_left = !limb_jab_left
			left = limb_jab_left
		else
			left = !!r_hand
	if (findtext(blow, " both") && l_hand && r_hand)
		blow = copytext(blow, 1, -5)
	return limb_act(blow, left)

/// Shows a parry against attacker: the weapon or shield comes up, the body goes back.
/mob/living/human/proc/limb_guard()
	rise_from_ground(TRUE)
	if (istype(l_hand, /obj/item/weapon/shield) || istype(r_hand, /obj/item/weapon/shield))
		return limb_act("shield up", !istype(r_hand, /obj/item/weapon/shield))
	if (l_hand || r_hand)
		return limb_act("parry", get_active_hand() ? hand : !!l_hand)
	return limb_act("forearm", hand)

/// Shows a blow taken from attacker: the head snaps and the arms fly, unless this person is striking a blow of their own.
/mob/living/human/proc/limb_struck(atom/attacker)
	rise_from_ground(TRUE)
	if (dance_rig && dance_rig.acting)
		return FALSE
	var/way = limb_facing(dir)
	var/from = get_dir(src, attacker)
	if (way & (EAST | WEST))
		return limb_act((from & way) || !(from & (EAST | WEST)) ? "hit front" : "hit back", FALSE)
	// The hand on the side the blow came from. Facing south, the right hand is to the west.
	return limb_act("hit front", !!(from & (way == SOUTH ? EAST : WEST)))

// GUNS

/// Returns the name of the way a gun is held to fire: "level" long guns, "pistol", "two pistols", "low" for heavy ones, "bow".
/proc/limb_gun_hold(obj/item/I, hands_full)
	if (istype(I, /obj/item/weapon/gun/projectile/bow))
		return istype(I, /obj/item/weapon/gun/projectile/bow/sling) ? "sling" : "bow drawn"
	if (istype(I, /obj/item/weapon/gun/launcher) && I.w_class >= ITEM_SIZE_LARGE)
		return "tube"
	var/obj/item/weapon/gun/G = I
	if (!istype(G) || G.gtype == "pistol" || G.gtype == "revolver" || G.w_class <= ITEM_SIZE_SMALL || istype(G, /obj/item/weapon/gun/projectile/revolver))
		return hands_full ? "pistol" : "pistol both"
	return hands_full ? "pistol" : "level"

/// Raises a gun and kicks it back for a shot, and leaves it up for a moment. Returns TRUE when the limbs show it.
/mob/living/human/proc/limb_fired(obj/item/weapon/gun/G)
	if (l_hand != G && r_hand != G)
		return FALSE
	var/hold = limb_gun_hold(G, !!(l_hand && r_hand))
	if (hold != "sling" && !limb_hold("aim", G, 18))
		return FALSE
	return limb_act("[hold] shot", l_hand == G)

/// Shows a gun being worked: "bolt", "pump", "cock", "magazine", "round" or "look". Returns TRUE when it plays.
/mob/living/human/proc/limb_work_gun(how, obj/item/weapon/gun/G)
	if (l_hand != G && r_hand != G)
		return FALSE
	// Loading ends with the action being worked; the hand on its way to the belt is not called back for it.
	if (how == "cock" && dance_rig && dance_rig.acting)
		return FALSE
	return limb_act(how, l_hand == G)

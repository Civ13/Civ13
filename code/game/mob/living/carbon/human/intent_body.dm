// What intent does with your body (Val, 2026-12-26): help is polite, harm is
// aggressive, disarm gets you loose and grab reinforces.
//   - Walking into someone: help passes (living.dm swaps), harm shoulders them
//     aside, disarm slips past them, grab holds your own ground.
//   - Resisting a grab: harm hits back, disarm twists free, grab grabs back.
//   - A weapon in your hand: help never strikes a person, grab holds on to it,
//     disarm goes for a takedown: their weapon hand first, then their legs.
// Strength and dexterity still decide each contest; intent only shifts it.
// Everything here runs on bumps, clicks and Resist; nothing ticks.

#define HOLD_GROUND_STAMINA 3		// paid at most once a second while pushed
#define HOLD_GROUND_SPRINT_SHARE 0.5	// a sprinter's knockdown chance against held ground
#define SHOULDER_STAGGER_CHANCE 25	// between equals
#define SHOULDER_THROUGH_CHANCE 40	// against someone holding their ground
#define SHOULDER_STAMINA 5
#define SHOULDER_COOLDOWN 20
#define SLIP_PAST_CHANCE 60
#define SLIP_PAST_HELD_CHANCE 30	// against someone holding their ground
#define SLIP_PAST_STAMINA 5
#define SLIP_PAST_COOLDOWN 15
#define SLIP_PAST_TIME 15			// ds to get by once there is a gap
#define GRAB_BACK_CHANCE 50
#define STRIKE_LOOSEN_CHANCE 35
#define TAKEDOWN_DISARM_CHANCE 35	// a blow to the arm or hand that holds something
#define TAKEDOWN_TRIP_CHANCE 30		// a blow to a leg or foot
#define FIRM_HOLD_SHARE 0.6			// chance left to knock an item from a firm hand

/mob/living/human
	var/tmp/next_hold_ground = 0
	var/tmp/next_body_bump = 0
	var/tmp/slip_past_ref = null	// "\ref" text of who is being slipped past
	var/tmp/slip_past_until = 0

// ---- walking into someone --------------------------------------------------

/// Whether this person is set to hold their ground: standing, free and on grab intent, with breath left for it.
/mob/living/human/proc/holding_ground()
	return a_intent == I_GRAB && !stat && canmove && !lying && !prone && !buckled && !pulledby && !restrained() && stats["stamina"][1] >= HOLD_GROUND_STAMINA

/// Called when pusher walks into this mob. Returns TRUE when it does not budge.
/mob/living/proc/hold_ground_against(mob/living/pusher)
	return FALSE

/mob/living/human/hold_ground_against(mob/living/pusher)
	if (!holding_ground() || pusher.mob_size > mob_size)
		return FALSE
	if (world.time >= next_hold_ground)
		next_hold_ground = world.time + 10
		stats["stamina"][1] = max(0, stats["stamina"][1] - HOLD_GROUND_STAMINA)
		visible_message(SPAN_WARNING("[src] stands firm against [pusher]."), SPAN_NOTICE("You stand firm against [pusher]."))
	return TRUE

/// The share of a sprinter's chance to knock this person down: less while they hold their ground.
/mob/living/human/proc/sprint_knockdown_share()
	return holding_ground() ? HOLD_GROUND_SPRINT_SHARE : 1

/// What walking into tmob does by this mob's intent, before the ordinary push. Returns TRUE when there is nothing left to push.
/mob/living/proc/intent_bump(mob/living/tmob)
	return tmob.hold_ground_against(src)

/mob/living/human/intent_bump(mob/living/tmob)
	if (!ishuman(tmob) || riding || lying || prone)
		return ..()
	if (a_intent == I_DISARM)
		slip_past(tmob)
		return TRUE
	if (a_intent == I_HARM)
		return !shoulder_aside(tmob)
	return ..()

/// Shoulders target out of the way on harm intent. Returns FALSE when they hold their ground.
/mob/living/human/proc/shoulder_aside(mob/living/human/target)
	var/held = target.holding_ground()
	if (pacifist || world.time < next_body_bump || stats["stamina"][1] < SHOULDER_STAMINA)
		return !held || !target.hold_ground_against(src)
	next_body_bump = world.time + SHOULDER_COOLDOWN
	stats["stamina"][1] = max(0, stats["stamina"][1] - SHOULDER_STAMINA)
	var/ratio = physical_contest_ratio(src, target, 2, 1)
	if (held && !prob(physical_contest_chance(SHOULDER_THROUGH_CHANCE, ratio)))
		target.hold_ground_against(src)
		return FALSE
	playsound(get_turf(target), "swing_hit", 30, TRUE)
	if (prob(physical_contest_chance(SHOULDER_STAGGER_CHANCE, ratio)))
		target.stop_sprint()
		target.stats["stamina"][1] = max(0, target.stats["stamina"][1] - SHOULDER_STAMINA)
		target.setClickCooldown(10)
		visible_message(SPAN_WARNING("[src] shoulders [target] aside and leaves them staggering!"), SPAN_WARNING("You shoulder [target] aside and leave them staggering!"))
	else
		visible_message(SPAN_WARNING("[src] shoulders [target] aside."), SPAN_WARNING("You shoulder [target] aside."))
	log_attack("[key_name(src)] shouldered [key_name(target)] aside.")
	return TRUE

/// Tries to find a gap past target on disarm intent. Nobody is pushed. Returns TRUE when there is one.
/mob/living/human/proc/slip_past(mob/living/human/target)
	if (world.time < next_body_bump)
		return FALSE
	next_body_bump = world.time + SLIP_PAST_COOLDOWN
	if (stats["stamina"][1] < SLIP_PAST_STAMINA)
		to_chat(src, SPAN_WARNING("You need to catch your breath!"))
		return FALSE
	stats["stamina"][1] = max(0, stats["stamina"][1] - SLIP_PAST_STAMINA)
	var/base = target.holding_ground() ? SLIP_PAST_HELD_CHANCE : SLIP_PAST_CHANCE
	if (!prob(physical_contest_chance(base, physical_contest_ratio(src, target, 0, 1))))
		visible_message(SPAN_NOTICE("[target] blocks [src]'s way."), SPAN_WARNING("[target] blocks your way."))
		return FALSE
	slip_past_ref = "\ref[target]"
	slip_past_until = world.time + SLIP_PAST_TIME
	visible_message(SPAN_NOTICE("[src] slips past [target]."), SPAN_NOTICE("You slip past [target]."))
	return TRUE

/// Whether this person is getting past other right now. It lasts until they are clear of each other, so nobody ends up stuck.
/mob/living/human/proc/slipping_past(mob/living/other)
	if (!slip_past_ref || slip_past_ref != "\ref[other]")
		return FALSE
	if (world.time < slip_past_until)
		return TRUE
	if (z == other.z && abs((x - other.x) * 32 + step_x - other.step_x) < 32 && abs((y - other.y) * 32 + step_y - other.step_y) < 32)
		return TRUE
	slip_past_ref = null
	return FALSE

// ---- resisting a grab ------------------------------------------------------

/// How this mob's intent scales its odds of breaking a hold with Resist.
/mob/living/proc/resist_intent_share()
	switch (a_intent)
		if (I_DISARM)
			return 1.5
		if (I_HARM)
			return 0.75
	return 1

/// Takes hold of whoever holds this mob with grab, on grab intent. Returns TRUE when that was this attempt at resisting.
/mob/living/proc/resist_grab_back(obj/item/weapon/grab/grab)
	return FALSE

/mob/living/human/resist_grab_back(obj/item/weapon/grab/grab)
	var/mob/living/human/holder = grab.assailant
	if (a_intent != I_GRAB || grab.hand_partner || !istype(holder) || lying || weakened || restrained() || get_active_hand())
		return FALSE
	for (var/obj/item/weapon/grab/mine in holder.grabbed_by)
		if (mine.assailant == src)
			return FALSE // already held: this attempt is to get loose
	if (!prob(physical_contest_chance(GRAB_BACK_CHANCE, physical_contest_ratio(src, holder, 0.6, 0.4) * martial_grapple_edge(src, holder))))
		visible_message(SPAN_WARNING("[src] reaches for [holder] but can't get hold of them."), SPAN_WARNING("You reach for [holder] but can't get hold of them."))
		return TRUE
	var/obj/item/weapon/grab/mine = new /obj/item/weapon/grab(src, holder)
	if (QDELETED(mine))
		return TRUE
	put_in_active_hand(mine)
	mine.synch()
	mine.grabbed_zone = "chest"
	holder.LAssailant = src
	limb_hold("grip")
	playsound(loc, 'sound/weapons/thudswoosh.ogg', 50, TRUE, -1)
	visible_message(SPAN_WARNING("[src] grabs [holder] back!"), SPAN_WARNING("You grab [holder] back!"))
	return TRUE

/// Strikes whoever holds this mob with grab when a try at breaking free on harm intent fails. It can loosen the hold a step.
/mob/living/proc/resist_strike(obj/item/weapon/grab/grab)
	return

/mob/living/human/resist_strike(obj/item/weapon/grab/grab)
	var/mob/living/human/holder = grab.assailant
	if (a_intent != I_HARM || !istype(holder) || pacifist || restrained() || outbreak_truce(src, holder))
		return
	do_attack_animation(holder)
	playsound(loc, "swing_hit", 40, TRUE)
	holder.apply_damage(rand(1, 4), BRUTE, "chest", holder.run_armor_check("chest", "melee"))
	holder.LAssailant = src
	log_attack("[key_name(src)] struck [key_name(holder)] while being held.")
	if (prob(physical_contest_chance(STRIKE_LOOSEN_CHANCE, physical_contest_ratio(src, holder, 0.7, 0.3))) && grab.loosen_hold())
		visible_message(SPAN_DANGER("[src] strikes [holder] and loosens their hold!"), SPAN_DANGER("You strike [holder] and loosen their hold!"))
	else
		visible_message(SPAN_DANGER("[src] strikes [holder], who hangs on!"), SPAN_DANGER("You strike [holder], who hangs on!"))

/// Slackens the grab one step: neck to firm, firm to loose. Returns FALSE when there is no step to give.
/obj/item/weapon/grab/proc/loosen_hold()
	switch (state)
		if (GRAB_NECK)
			state = GRAB_AGGRESSIVE
			icon_state = "grabbed1"
			hud.icon_state = "reinforce1"
		if (GRAB_AGGRESSIVE)
			state = GRAB_PASSIVE
			icon_state = "grabbed"
			hud.icon_state = "reinforce"
			force_down = FALSE
		else
			return FALSE
	hud.name = "reinforce grab"
	last_action = world.time
	adjust_position()
	return TRUE

// ---- a weapon in the hand --------------------------------------------------

/// Whether this mob, on help intent, holds back I rather than strike target, another person. Tells them when it does.
/mob/living/proc/holds_back_weapon(mob/living/target, obj/item/I)
	if (a_intent != I_HELP || target == src || !ishuman(src) || !ishuman(target))
		return FALSE
	to_chat(src, SPAN_NOTICE("You hold back \the [I]. Use harm intent to strike [target]."))
	return TRUE

/// Turns an aim at the head or body into a limb on disarm intent: the arm or hand that holds a weapon, else a leg that still carries them. An aim at a limb stands.
/mob/proc/takedown_zone(mob/living/human/target, aimed)
	if (a_intent != I_DISARM || target == src || !istype(target))
		return aimed
	if (aimed != "random" && !combat_zone_is_high(aimed) && aimed != "chest" && aimed != "groin")
		return aimed
	var/list/zones = list()
	var/weapon_hand = combat_weapon_hand(target)
	if (weapon_hand)
		zones += weapon_hand
		zones += combat_hand_arm(weapon_hand)
	else
		zones += list("l_leg", "r_leg")
		for (var/zone in zones.Copy())
			var/obj/item/organ/external/leg = target.get_organ(zone)
			if (zones.len > 1 && (!leg || leg.is_stump() || leg.dislocated > 0 || (leg.status & ORGAN_BROKEN)))
				zones -= zone
	for (var/zone in zones.Copy())
		var/obj/item/organ/external/part = target.get_organ(zone)
		if (!part || part.is_stump())
			zones -= zone
	return zones.len ? pick(zones) : aimed

/// A disarm intent blow with I landed on this person's hit_zone: an arm may lose what it holds, a leg may be taken out from under them.
/mob/living/human/proc/takedown_hit(mob/living/user, obj/item/I, hit_zone, blocked)
	if (blocked >= 2)
		return
	if (hit_zone == "l_arm" || hit_zone == "r_arm" || hit_zone == "l_hand" || hit_zone == "r_hand")
		var/obj/item/held = (hit_zone == "l_arm" || hit_zone == "l_hand") ? l_hand : r_hand
		if (!held || !held.can_be_knocked_from_hand(src) || !prob(physical_contest_chance(TAKEDOWN_DISARM_CHANCE, physical_contest_ratio(user, src, 0.3, 0.7)) * firm_hold_share()))
			return
		if (held.grip_tightened)
			held.set_grip(src, FALSE, silent = TRUE)
			visible_message(SPAN_WARNING("[user] breaks [src]'s grip on \the [held]!"), SPAN_DANGER("[user] breaks your grip on \the [held]!"))
			return
		visible_message(SPAN_DANGER("[user] knocks \the [held] from [src]'s hand!"), SPAN_DANGER("[user] knocks \the [held] from your hand!"))
		held.knocked_from_hand(src)
		return
	if (hit_zone == "l_leg" || hit_zone == "r_leg" || hit_zone == "l_foot" || hit_zone == "r_foot")
		if (lying || buckled || !prob(physical_contest_chance(TAKEDOWN_TRIP_CHANCE, physical_contest_ratio(user, src, 0.6, 0.4))))
			return
		visible_message(SPAN_DANGER("[user] takes [src]'s legs out from under them!"), SPAN_DANGER("[user] takes your legs out from under you!"))
		Weaken(3)

/// The share of the usual chance to knock an item from this person's hand: less on grab intent.
/mob/living/human/proc/firm_hold_share()
	return (a_intent == I_GRAB && !stat) ? FIRM_HOLD_SHARE : 1

#undef HOLD_GROUND_STAMINA
#undef HOLD_GROUND_SPRINT_SHARE
#undef SHOULDER_STAGGER_CHANCE
#undef SHOULDER_THROUGH_CHANCE
#undef SHOULDER_STAMINA
#undef SHOULDER_COOLDOWN
#undef SLIP_PAST_CHANCE
#undef SLIP_PAST_HELD_CHANCE
#undef SLIP_PAST_STAMINA
#undef SLIP_PAST_COOLDOWN
#undef SLIP_PAST_TIME
#undef GRAB_BACK_CHANCE
#undef STRIKE_LOOSEN_CHANCE
#undef TAKEDOWN_DISARM_CHANCE
#undef TAKEDOWN_TRIP_CHANCE
#undef FIRM_HOLD_SHARE

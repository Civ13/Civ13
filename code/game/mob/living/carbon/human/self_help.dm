// Self-help when hurt: pushing yourself back up after a knockdown and pressing
// a free hand on your own bleeding wound. These deadlines are transient and
// never save data.
/mob/living/human
	var/tmp/next_get_up = 0			// world.time of the next allowed get-up attempt
	var/tmp/getting_up = FALSE		// a get-up attempt is running
	var/tmp/next_get_up_hint = 0	// world.time the knockdown hint may show again
	// The limb each of your own hands is holding shut; one bleed per hand.
	var/tmp/obj/item/organ/external/self_pressure_l = null
	var/tmp/obj/item/organ/external/self_pressure_r = null
	// The broken limb each of your own hands is holding still, like a splint.
	var/tmp/obj/item/organ/external/self_brace_l = null
	var/tmp/obj/item/organ/external/self_brace_r = null

/mob/living/human/persistence_runtime_var(key)
	if (key == "next_get_up" || key == "getting_up" || key == "next_get_up_hint" || key == "self_pressure_l" || key == "self_pressure_r" || key == "self_brace_l" || key == "self_brace_r")
		return TRUE
	return ..()

#define GET_UP_COOLDOWN (15 SECONDS)
#define GET_UP_STAMINA 15
#define GET_UP_MAX_SHOCK 80

// Why this person can't push themselves up right now, or null when they can.
// ignore_cooldown is used while an attempt is already under way.
/// Returns text explaining why this mob cannot get up now, or null if they can.
/mob/living/human/proc/get_up_blocker(ignore_cooldown = FALSE, ignore_stamina = FALSE)
	if (stat)
		return "You can't get up while you're out cold."
	if (!weakened)
		return "You aren't knocked down."
	if (paralysis || stunned || sleeping || (status_flags & FAKEDEATH))
		return "You're too dazed to get up."
	if (buckled)
		return "You can't get up while you're strapped down."
	for (var/obj/item/weapon/grab/G in grabbed_by)
		if (G.force_down)
			return "[G.assailant] is pinning you to the ground!"
	if (!get_up_has_limb(list("l_arm", "r_arm")))
		return "You have no arm to push yourself up with."
	if (!get_up_has_limb(list("l_leg", "r_leg")))
		return "You can't get your legs under you."
	if (shock_stage >= GET_UP_MAX_SHOCK)
		return "The pain is too much to get up."
	if (!ignore_stamina && !can_exert("Footwork", GET_UP_STAMINA) && !(stamina_weight("Footwork") == "Push" && can_exert(null, GET_UP_STAMINA)))
		return "You're too exhausted to get up."
	if (!ignore_cooldown && (getting_up || world.time < next_get_up))
		return "You need to catch your breath before trying again."
	return null

/// Returns TRUE when any limb in limbs is present and usable.
/mob/living/human/proc/get_up_has_limb(list/limbs)
	for (var/limb in limbs)
		var/obj/item/organ/external/E = organs_by_name[limb]
		if (E && E.is_usable() && !(E.status & ORGAN_DESTROYED))
			return TRUE
	return FALSE

// Longer knockdowns take longer to shake off, but it is always quicker than
// waiting it out: about 0.6 s per remaining knockdown tick, 2 to 8 seconds.
/// Returns the time in ticks this mob takes to get up, longer when handcuffed or weak.
/mob/living/human/proc/get_up_delay()
	var/delay = Clamp(weakened * 6, 20, 80)
	if (handcuffed)
		delay *= 2
	return max(20, round(delay / max(0.5, getStatCoeff("strength"))))

/mob/living/human/resist_knockdown()
	if (resist_fire_roll())
		return TRUE
	return try_get_up()

// Resist while knocked down: a short, interruptible push back to your feet.
/// Starts getting up from being knocked down. Returns FALSE and warns the mob if something stops them.
/mob/living/human/proc/try_get_up()
	var/blocker = get_up_blocker()
	if (blocker)
		to_chat(src, SPAN_WARNING(blocker))
		return FALSE
	var/effort = exert_stamina("Footwork", GET_UP_STAMINA)
	if (!effort && stamina_weight("Footwork") == "Push")
		effort = exert_stamina(null, GET_UP_STAMINA)
	if (!effort)
		return FALSE
	getting_up = TRUE
	next_get_up = world.time + (effort > 1 ? 10 SECONDS : GET_UP_COOLDOWN)
	var/delay = get_up_delay() / effort
	visible_message(SPAN_NOTICE("[src] tries to push [gender == FEMALE ? "herself" : gender == MALE ? "himself" : "themselves"] back up."), \
					SPAN_NOTICE("You try to push yourself back up."))
	var/start = world.time
	var/start_weakened = weakened
	var/start_hurt = getBruteLoss() + getBurnLoss()
	var/datum/progressbar/bar = client ? new(src, delay, src) : null
	. = TRUE
	while (world.time < start + delay)
		sleep(1)
		if (QDELETED(src))
			return FALSE
		if (bar)
			bar.update(world.time - start)
		if (!weakened)
			break // it wore off on its own
		if (weakened > start_weakened || getBruteLoss() + getBurnLoss() > start_hurt + 5 || get_up_blocker(TRUE, TRUE))
			. = FALSE
			break
	if (bar)
		qdel(bar)
	getting_up = FALSE
	if (!.)
		to_chat(src, SPAN_WARNING("You collapse back down."))
		return FALSE
	finish_get_up()
	return TRUE

/// Finishes getting up: clears knockdown and resting and shows the messages.
/mob/living/human/proc/finish_get_up()
	SetWeakened(0)
	resting = 0
	update_canmove()
	update_icons()
	visible_message(SPAN_NOTICE("[src] gets back up."), SPAN_NOTICE("You get back on your feet."))

// Shown once every few minutes when a knockdown starts.
/// Occasionally hints how to get up sooner after a knockdown, if was_weakened is false and the knockdown is long.
/mob/living/human/proc/get_up_hint(was_weakened)
	if (was_weakened || weakened < 3 || stat || !client || world.time < next_get_up_hint)
		return
	next_get_up_hint = world.time + 5 MINUTES
	to_chat(src, SPAN_NOTICE("You've been knocked down. Click yourself on help intent, or use Resist, to push yourself back up sooner."))

#undef GET_UP_COOLDOWN
#undef GET_UP_STAMINA
#undef GET_UP_MAX_SHOCK

// The limbs a free hand can reach to press on. A hand can't press on its own
// arm, so the other hand has to cover those.
/// Returns the limbs that cannot be pressed on while pressing_hand is in use.
/mob/living/human/proc/self_pressure_blocked_limbs(pressing_hand)
	if (pressing_hand == "l_hand")
		return list("l_hand", "l_arm")
	return list("r_hand", "r_arm")

// Choose where to press: the aimed limb when it bleeds, otherwise the worst
// bleeding limb the free hand can reach. Returns the zone or null.
/// Returns the zone to press on: the aimed target_zone if it bleeds, otherwise the worst bleeding limb.
/mob/living/human/proc/self_pressure_zone(target_zone, pressing_hand)
	var/list/blocked = self_pressure_blocked_limbs(pressing_hand)
	var/obj/item/organ/external/aimed = get_organ(target_zone)
	if (aimed && (aimed.status & ORGAN_BLEEDING) && !(aimed.limb_name in blocked))
		if (!aimed.applied_pressure || self_pressure_hand_limb(pressing_hand) == aimed)
			return aimed.limb_name
	var/best_zone = null
	var/best_damage = -1
	for (var/obj/item/organ/external/E in organs)
		if (!(E.status & ORGAN_BLEEDING) || (E.limb_name in blocked) || E.applied_pressure)
			continue
		var/bleed = E.brute_dam + ((E.status & ORGAN_ARTERY_CUT) ? 100 : 0)
		if (bleed > best_damage)
			best_damage = bleed
			best_zone = E.limb_name
	return best_zone

// Grab intent on yourself. Aimed at the groin while it isn't bleeding and you
// are about to wet or soil yourself, you hold it in (shit_piss.dm); otherwise a
// free hand presses on a wound or holds a broken bone.
/// Handles a self grab on target_zone, holding it in or pressing on a wound. Returns TRUE when it did something.
/mob/living/human/proc/self_grab(target_zone)
	if (target_zone == "groin" && (holding_it_in || excrement_urgent()))
		var/obj/item/organ/external/groin = get_organ("groin")
		if (holding_it_in || !groin || !(groin.status & ORGAN_BLEEDING))
			return try_hold_it_in()
	return try_self_pressure(target_zone)

// Grab intent on yourself with an empty hand: press on a bleeding wound.
/// Tries to press a free hand on a bleeding wound at target_zone. Returns TRUE when pressure was applied.
/mob/living/human/proc/try_self_pressure(target_zone)
	if (stat || paralysis)
		return FALSE
	var/pressing_hand = hand ? "l_hand" : "r_hand"
	if (!self_hand_free(pressing_hand))
		to_chat(src, SPAN_WARNING("You need a free, working hand to press on a wound."))
		return FALSE
	// Aimed at a broken bone that isn't bleeding: hold it still instead.
	var/obj/item/organ/external/aimed_bone = get_organ(target_zone)
	if (aimed_bone && !(aimed_bone.status & ORGAN_BLEEDING) && self_brace_reachable(aimed_bone, pressing_hand, TRUE))
		return self_brace(aimed_bone, pressing_hand)
	// Each hand holds one bleed: pressing elsewhere moves this hand there.
	var/obj/item/organ/external/held = self_pressure_hand_limb(pressing_hand)
	var/zone = self_pressure_zone(target_zone, pressing_hand)
	if (zone && held && held.limb_name == zone)
		to_chat(src, SPAN_NOTICE("You're already holding your [held.name] with this hand."))
		return FALSE
	if (zone && held)
		release_self_pressure(pressing_hand)
	if (zone)
		release_self_brace(pressing_hand, TRUE)
	if (!zone)
		var/obj/item/organ/external/bone = self_brace_target(target_zone, pressing_hand)
		if (bone)
			return self_brace(bone, pressing_hand)
		var/obj/item/organ/external/aimed = get_organ(target_zone)
		var/bleeding = FALSE
		for (var/obj/item/organ/external/E in organs)
			if (E.status & ORGAN_BLEEDING)
				bleeding = TRUE
				break
		if (!bleeding && self_brace_hand_limb(pressing_hand))
			to_chat(src, SPAN_NOTICE("You're already holding your [self_brace_hand_limb(pressing_hand).name] still with this hand."))
		else if (!bleeding)
			to_chat(src, SPAN_NOTICE("You aren't bleeding anywhere and have no loose broken bone to hold."))
		else if (aimed && aimed.applied_pressure && (aimed.status & ORGAN_BLEEDING))
			to_chat(src, SPAN_WARNING("[ismob(aimed.applied_pressure) ? "Someone" : "\A [aimed.applied_pressure]"] is already pressing on your [aimed.name]."))
		else
			to_chat(src, SPAN_WARNING("You can't reach that wound with this hand. Try your other hand."))
		return FALSE
	return apply_pressure(src, zone)

/// Returns the limb that pressing_hand is pressing on, or null.
/mob/living/human/proc/self_pressure_hand_limb(pressing_hand)
	var/obj/item/organ/external/E = pressing_hand == "l_hand" ? self_pressure_l : self_pressure_r
	if (E && (E.owner != src || E.applied_pressure != src))
		E = null
	return E

/// Records the limb E that pressing_hand is pressing on.
/mob/living/human/proc/set_self_pressure_hand(pressing_hand, obj/item/organ/external/E)
	if (pressing_hand == "l_hand")
		self_pressure_l = E
	else
		self_pressure_r = E

/// Lets go of the wound pressed by pressing_hand and tells the mob.
/mob/living/human/proc/release_self_pressure(pressing_hand)
	var/obj/item/organ/external/E = self_pressure_hand_limb(pressing_hand)
	set_self_pressure_hand(pressing_hand, null)
	if (E)
		E.applied_pressure = null
		to_chat(src, SPAN_NOTICE("You let go of your [E.name]."))

// TRUE while the user still has a free hand on the wound: their own empty hand
// for themselves, or a grab on the patient for someone else.
/// Returns TRUE while user can keep pressing on organ with pressing_hand.
/mob/living/human/proc/still_pressing(mob/living/user, pressing_hand, obj/item/organ/external/organ)
	if (QDELETED(user) || user.stat || user.paralysis)
		return FALSE
	if (user == src)
		if (organ && (pressing_hand == "l_hand" ? self_pressure_l : self_pressure_r) != organ)
			return FALSE
		var/obj/item/organ/external/hand_organ = organs_by_name[pressing_hand]
		if (!hand_organ || !hand_organ.is_usable())
			return FALSE
		return !(pressing_hand == "l_hand" ? l_hand : r_hand)
	if (!user.Adjacent(src))
		return FALSE
	for (var/obj/item/weapon/grab/G in list(user.l_hand, user.r_hand))
		if (G.affecting == src)
			return TRUE
	return FALSE

// TRUE while this hand is empty, working and its owner is awake enough to use it.
/// Returns TRUE when which_hand is empty and its hand limb works.
/mob/living/human/proc/self_hand_free(which_hand)
	if (stat || paralysis)
		return FALSE
	var/obj/item/organ/external/hand_organ = organs_by_name[which_hand]
	if (!hand_organ || !hand_organ.is_usable())
		return FALSE
	return !(which_hand == "l_hand" ? l_hand : r_hand)

// Holding a broken bone still with a free hand: a temporary splint. It lasts
// while the hand stays empty and the bone is still broken and unsplinted.
/// Returns TRUE when this hand can brace the unsplinted fracture. include_current also accepts this hand's existing brace.
/mob/living/human/proc/self_brace_reachable(obj/item/organ/external/E, which_hand, include_current = FALSE)
	if (!E || E.owner != src || !(E.status & ORGAN_BROKEN) || (E.status & ORGAN_SPLINTED))
		return FALSE
	if (E.limb_name in self_pressure_blocked_limbs(which_hand))
		return FALSE
	return !E.hand_braced() || (include_current && self_brace_hand_limb(which_hand) == E)

// The aimed broken limb, otherwise the worst loose break this hand can reach.
/// Returns the limb to brace with which_hand, preferring the one aimed at in target_zone.
/mob/living/human/proc/self_brace_target(target_zone, which_hand)
	var/obj/item/organ/external/aimed = get_organ(target_zone)
	if (self_brace_reachable(aimed, which_hand))
		return aimed
	var/obj/item/organ/external/best = null
	for (var/obj/item/organ/external/E in organs)
		if (!self_brace_reachable(E, which_hand))
			continue
		// Breaks over organs (ribs, skull, pelvis) are the ones that hurt to move.
		var/over_organs = LAZYLEN(E.internal_organs) > 0
		var/best_over_organs = best && LAZYLEN(best.internal_organs) > 0
		if (!best || (over_organs && !best_over_organs) || (over_organs == best_over_organs && E.brute_dam > best.brute_dam))
			best = E
	return best

/// Returns the limb that which_hand is bracing, or null.
/mob/living/human/proc/self_brace_hand_limb(which_hand)
	var/obj/item/organ/external/E = which_hand == "l_hand" ? self_brace_l : self_brace_r
	if (E && E.owner != src)
		E = null
	return E

/// Returns TRUE while which_hand holds a wound shut or a broken bone still, so that nobody puts a thing into it unasked.
/mob/living/human/proc/hand_holds_injury(which_hand)
	return !!(self_pressure_hand_limb(which_hand) || self_brace_hand_limb(which_hand))

/// Records the limb E that which_hand is bracing.
/mob/living/human/proc/set_self_brace_hand(which_hand, obj/item/organ/external/E)
	if (which_hand == "l_hand")
		self_brace_l = E
	else
		self_brace_r = E

/// Starts holding limb E still with which_hand. Returns TRUE when it began.
/mob/living/human/proc/self_brace(obj/item/organ/external/E, which_hand)
	if (self_brace_hand_limb(which_hand) == E)
		to_chat(src, SPAN_NOTICE("You're already holding your [E.name] still with this hand."))
		return FALSE
	release_self_pressure(which_hand)
	release_self_brace(which_hand, TRUE)
	set_self_brace_hand(which_hand, E)
	visible_message(SPAN_NOTICE("[src] holds [gender == FEMALE ? "her" : gender == MALE ? "his" : "their"] broken [E.name] still."), \
					SPAN_NOTICE("You hold your broken [E.name] still with your free hand. Keep that hand empty while you move."))
	addtimer(CALLBACK(src, PROC_REF(check_self_brace), which_hand, E), 10)
	return TRUE

/// Lets go of the limb braced by which_hand, telling the mob unless quiet.
/mob/living/human/proc/release_self_brace(which_hand, quiet = FALSE)
	var/obj/item/organ/external/E = self_brace_hand_limb(which_hand)
	set_self_brace_hand(which_hand, null)
	if (E && !quiet)
		to_chat(src, SPAN_NOTICE("You let go of your [E.name]."))

// Ends the hold once the hand fills, the bone is splinted or mended, or the
// holder passes out.
/// Checks that bracing E with which_hand is still possible and lets go if it is not.
/mob/living/human/proc/check_self_brace(which_hand, obj/item/organ/external/E)
	if (QDELETED(src) || self_brace_hand_limb(which_hand) != E)
		return
	if (!(E.status & ORGAN_BROKEN) || (E.status & ORGAN_SPLINTED))
		set_self_brace_hand(which_hand, null)
		return
	if (!self_hand_free(which_hand))
		release_self_brace(which_hand)
		return
	addtimer(CALLBACK(src, PROC_REF(check_self_brace), which_hand, E), 10)

// ============================================================
// An avatar's touch (playable gods expansion, step 4). Hidden mechanic: keep it
// out of changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// What a god can do only while it walks in a body (divine_avatar.dm):
// - Heal by touch: stops one person's bleeding and eases their pain. The wounds
//   still have to heal. Anyone may be healed, follower or not.
// - Bless by touch: the lowest favour, at "touch_bless_mult" of its price.
// - Its domain acts cost "avatar_act_mult" of their price (divine_act_cost).
// Both touches share "touch_daily", are paid from the reserve and written to
// the divine log. Kill switch: "avatar_touch" (config/god_balance.json).
//
// An avatar takes no part in the votes and factions of mortals: it belongs to
// no faction or house (faction_barred, faction_membership.dm), so it holds no
// rank, office, seat or jury place, and it can't vote.
// ============================================================

// The avatar god is awake in now, or null.
/proc/divine_avatar_acting(god)
	var/mob/living/human/V = divine_avatars ? divine_avatar_of(god) : null
	return V && V.stat == CONSCIOUS ? V : null

// Price multiplier for a domain act (divine_act_cost, divine_domains.dm).
/proc/divine_avatar_act_m(god)
	return god_feature_enabled("avatar_touch") && divine_avatar_acting(god) ? god_balance_num("avatar_act_mult", 0.5) : 1

// TRUE, with a word to the player, when M is an avatar and so has no vote.
/proc/divine_avatar_voteless(mob/M)
	var/mob/living/human/H = M
	if (!istype(H) || !H.divine_avatar_god)
		return FALSE
	to_chat(H, SPAN_WARNING("Your avatar has no vote among mortals."))
	return TRUE

/mob/living/human/proc/divine_touch_verbs()
	verbs += list(/mob/living/human/proc/divine_touch_heal, /mob/living/human/proc/divine_touch_bless)

// What a touch costs now. kind: "heal" or "bless".
/proc/divine_touch_cost(god, kind)
	if (kind == "heal")
		return max(0, round(magic_era_cost(god_balance_num("touch_heal_cost", 30)) * divine_ethos_mult(god, 1)))
	return round(divine_favour_cost(god, 1, 1) * god_balance_num("touch_bless_mult", 0.5))

// Why this avatar can't touch H so, or null. player_ckey plays the god.
/mob/living/human/proc/divine_touch_refusal(mob/living/human/H, kind, player_ckey)
	var/god = divine_avatar_god
	if (!god)
		return "you are no avatar"
	if (!magic_access_applies())
		return "this works only on persistent worlds"
	if (!god_feature_enabled("avatar_touch"))
		return "an avatar's touch is switched off in config/god_balance.json"
	if (!pantheon_god_awake(god))
		return "your god is [pantheon_status(god)]"
	if (stat != CONSCIOUS || restrained())
		return "your avatar can't move its hands"
	if (H == src)
		return "it must be someone else"
	if (!istype(H) || QDELETED(H) || H.stat == DEAD)
		return "they are not alive"
	if (!within_reach(src, H))
		return "they are out of reach"
	var/why = kind == "bless" ? divine_favour_refusal(god, H, 1, player_ckey) : divine_person_refusal(H, player_ckey)
	if (why)
		return why
	if (kind == "heal" && !H.divine_bleeding() && !H.shock_stage && !H.getHalLoss())
		return "they are neither bleeding nor in pain"
	if (pantheon_daily_count(god, "touch") >= god_balance_num("touch_daily", 10))
		return "you have touched [god_balance_num("touch_daily", 10)] people today already"
	if (divine_reserve_of(god) < divine_touch_cost(god, kind))
		return "your reserve holds less than [divine_touch_cost(god, kind)]"
	return null

// Heals or blesses H by touch. TRUE when done.
/mob/living/human/proc/divine_touch(mob/living/human/H, kind, player_ckey)
	if (divine_touch_refusal(H, kind, player_ckey))
		return FALSE
	var/god = divine_avatar_god
	var/cap = god_balance_num("touch_daily", 10)
	if (kind == "bless")
		if (!divine_favour_lay(god, H, 1, 1, player_ckey, god_balance_num("touch_bless_mult", 0.5)))
			return FALSE
		pantheon_daily_use(god, "touch", cap)
	else
		if (!pantheon_daily_use(god, "touch", cap) || !divine_reserve_spend(god, divine_touch_cost(god, kind), player_ckey, "healed by touch", H.real_name))
			return FALSE
		H.divine_close_wounds() // divine_domains.dm
		to_chat(H, SPAN_NOTICE("Warmth runs through your wounds. The bleeding stops and the pain grows distant."))
	visible_message(SPAN_NOTICE("<b>[src]</b> lays a hand on [H]."))
	log_game("Avatar touch: [key_name(src)] as [god] [kind == "bless" ? "blessed" : "healed"] [key_name(H)].")
	return TRUE

/mob/living/human/proc/divine_touch_work(mob/living/human/H, kind)
	if (usr != src || !client)
		return
	var/why = divine_touch_refusal(H, kind, ckey)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
	else if (divine_touch(H, kind, ckey))
		to_chat(src, SPAN_NOTICE("Your reserve now holds [round(divine_reserve_of(divine_avatar_god))]."))
	else
		to_chat(src, SPAN_WARNING("Nothing happened. Your reserve or today's touches may have run out."))

/mob/living/human/proc/divine_touch_heal(mob/living/human/H in oview(1))
	set category = "Divine"
	set name = "Heal by touch"
	set desc = "Stop someone's bleeding and ease their pain. The wounds still have to heal."
	divine_touch_work(H, "heal")

/mob/living/human/proc/divine_touch_bless(mob/living/human/H in oview(1))
	set category = "Divine"
	set name = "Bless by touch"
	set desc = "Give someone beside you your favour, for less than it costs from afar."
	divine_touch_work(H, "bless")

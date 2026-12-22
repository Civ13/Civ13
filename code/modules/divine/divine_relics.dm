// ============================================================
// Relics (playable gods expansion, step 5). Hidden mechanic: keep it out of
// changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// A god makes one real object, in a follower's hand, holy and gives it a name.
// - Whoever carries it, if they follow that god or no god at all, is in better
//   spirits and learns a little faster (divine_relic_bearing).
// - It is an ordinary object otherwise: it can be dropped, sold and stolen, and
//   travels between lands whole (region_travel_gear.dm).
// - The god's shared pantheon record keeps who has held it, by name and never by
//   account, and which god the present holder follows. The god is told when it
//   changes hands, and those who follow the god can read its history on it.
// - In a holy war, each relic of the enemy held by a side's followers when the
//   war ends counts as "relic_war_sites" sites taken (divine_war_sites).
//
// At most "relics_max" for a god, one a day, "relic_cost" each, in the divine
// log. A god can let a lost relic go: the object becomes ordinary the next time
// someone handles it. Kill switch: "relics" (config/god_balance.json).
// Persistent worlds only.
// ============================================================

#define RELIC_HOLDERS_KEPT 12
#define RELIC_NOTE_WAIT 30          // deciseconds in one pair of hands before it is written down
#define RELIC_LEARNING_M 1.05
#define RELIC_MOOD 2

var/global/list/divine_relics_here = null // the relics in this world, null until the first

/obj/item
	var/relic_id = null      // saved: set while this is a god's relic
	var/relic_god = null     // saved: that god (divine_book_key form)

// ---- The record ----------------------------------------------------------------------

/proc/divine_relics_clean(list/relics)
	if (!islist(relics))
		return null
	. = list()
	for (var/list/R in relics)
		if (!istext(R["id"]) || !istext(R["name"]) || length(.) >= 10)
			continue
		var/list/clean = list("id" = R["id"], "name" = copytext(R["name"], 1, 41))
		for (var/field in list("was", "holder_god"))
			if (istext(R[field]))
				clean[field] = copytext(R[field], 1, 81)
		if (isnum(R["at"]))
			clean["at"] = R["at"]
		var/list/holders = list()
		if (islist(R["holders"]))
			for (var/list/who in R["holders"])
				if (istext(who["name"]) && isnum(who["at"]))
					holders += list(list("name" = copytext(who["name"], 1, 81), "at" = who["at"]))
		if (holders.len > RELIC_HOLDERS_KEPT)
			holders.Cut(1, holders.len - RELIC_HOLDERS_KEPT + 1)
		clean["holders"] = holders
		. += list(clean)
	var/list/L = .
	return L.len ? L : null

/proc/divine_relics_of(god)
	var/list/row = pantheon_god(god, FALSE)
	return (row ? divine_relics_clean(row["relics"]) : null) || list()

/proc/divine_relic_row(god, id)
	for (var/list/R in divine_relics_of(god))
		if (R["id"] == id)
			return R
	return null

// The name of the last person known to hold it, or null.
/proc/divine_relic_holder(list/R)
	var/list/holders = R["holders"]
	if (!length(holders))
		return null
	var/list/last = holders[holders.len]
	return last["name"]

// "Held by A, then B, then C.", oldest first.
/proc/divine_relic_history(list/R)
	var/list/names = list()
	for (var/list/who in R["holders"])
		names += who["name"]
	return names.len ? "Held by [jointext(names, ", then ")]." : "No one has held it yet."

// How many relics of foe the followers of god hold now.
/proc/divine_relics_taken(god, foe)
	. = 0
	if (!god_feature_enabled("relics"))
		return
	god = divine_book_key(god)
	for (var/list/R in divine_relics_of(foe))
		if (R["holder_god"] == god)
			.++

// What one side of holy war W has taken: sites, and the enemy's relics it holds.
/proc/divine_war_sites(list/W, side)
	. = W["taken_[side]"]
	for (var/god in divine_war_gods(W, side)) // divine_holy_war.dm: allies too
		for (var/foe in divine_war_gods(W, side == "a" ? "b" : "a"))
			. += divine_relics_taken(god, foe) * god_balance_num("relic_war_sites", 1)

// ---- Making one ----------------------------------------------------------------------------

/proc/divine_relic_cost()
	return max(0, round(magic_era_cost(god_balance_num("relic_cost", 200))))

// Why god can make no relic now, or null.
/proc/divine_relic_refusal(god)
	if (!magic_access_applies())
		return "relics are made only on persistent worlds"
	if (!god_feature_enabled("relics"))
		return "relics are switched off in config/god_balance.json"
	if (!pantheon_god_awake(god))
		return "your god is [pantheon_status(god)]"
	if (length(divine_relics_of(god)) >= god_balance_num("relics_max", 3))
		return "you have [god_balance_num("relics_max", 3)] relics already"
	if (pantheon_daily_count(god, "relic") >= god_balance_num("relic_daily", 1))
		return "you have made a relic today already"
	if (divine_reserve_of(god) < divine_relic_cost())
		return "your reserve holds less than [divine_relic_cost()]"
	return null

// Why I can't become a relic, or null. It must be one lasting thing.
/proc/divine_relic_item_refusal(obj/item/I)
	if (!istype(I) || QDELETED(I))
		return "they hold nothing"
	if (I.relic_id)
		return "that is a relic already"
	if (I.magic_repo_id || I.arcane_enchant)
		return "that already holds another power"
	if (I.nodrop || I.abstract || !region_travel_generic_type_ok(I.type))
		return "that is no object of its own"
	if (istype(I, /obj/item/stack) || istype(I, /obj/item/weapon/storage) || istype(I, /obj/item/weapon/reagent_containers) || istype(I, /obj/item/ammo_casing) || istype(I, /obj/item/ammo_magazine) || I.is_abandonment_waste() || I.reagents)
		return "a relic must be one lasting object, not a pile, a container or something to use up"
	return null

// H holds I. player_ckey plays the god.
/proc/divine_relic_make_refusal(god, mob/living/human/H, obj/item/I, player_ckey)
	var/why = divine_relic_refusal(god) || divine_person_refusal(H, player_ckey) // divine_favour.dm
	if (why)
		return why
	if (H.stat == DEAD || !H.divine_follows(god)) // divine_domains.dm
		return "they do not follow you"
	if (I && I != H.l_hand && I != H.r_hand)
		return "they no longer hold it"
	return divine_relic_item_refusal(I)

/proc/divine_relic_make(god, mob/living/human/H, obj/item/I, name, actor)
	god = divine_book_key(god)
	name = divine_clean_name(name, 40)
	if (!name || divine_relic_make_refusal(god, H, I, actor))
		return FALSE
	if (!pantheon_daily_use(god, "relic", god_balance_num("relic_daily", 1)) || !divine_reserve_spend(god, divine_relic_cost(), actor, "made a relic", name))
		return FALSE
	var/list/R = list("id" = "[rand(100000, 999999)]-[rand(1000, 9999)]", "name" = name, "was" = I.name, "at" = world.realtime, "holder_god" = god,
		"holders" = list(list("name" = H.real_name, "at" = world.realtime)))
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	var/list/relics = divine_relics_clean(row["relics"]) || list()
	relics += list(R)
	row["relics"] = relics
	pantheon_save()
	log_game("Relic: [actor] as [god] made [I] ([I.type]), held by [key_name(H)], the relic \"[name]\".")
	I.relic_id = R["id"]
	I.relic_god = god
	I.name = name
	I.divine_relic_loaded()
	H.visible_message(SPAN_NOTICE("\The [R["was"]] in [H]'s hand shines for a moment."))
	to_chat(H, SPAN_NOTICE("<i>What you hold is holy to [divine_label_for(god)] now. It is called [name].</i>"))
	return TRUE

// The god lets it go. The object becomes ordinary at once if it is here.
/proc/divine_relic_release(god, id, actor)
	god = divine_book_key(god)
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	if (!islist(row))
		return FALSE
	var/list/kept = list()
	var/name = null
	for (var/list/R in divine_relics_clean(row["relics"]))
		if (R["id"] == id)
			name = R["name"]
		else
			kept += list(R)
	if (!name)
		return FALSE
	if (kept.len)
		row["relics"] = kept
	else
		row -= "relics"
	pantheon_save()
	divine_log_add(god, actor, "let a relic go", name, 0, null)
	for (var/obj/item/I in (islist(divine_relics_here) ? divine_relics_here.Copy() : list()))
		if (I.relic_id == id)
			I.divine_relic_end()
	return TRUE

// ---- The object --------------------------------------------------------------------------------

// After a load, an arrival or its making (abandoned_items.dm, region_travel_generic.dm).
/obj/item/proc/divine_relic_loaded()
	if (relic_id)
		LAZYINITLIST(divine_relics_here)
		divine_relics_here |= src

/obj/item/proc/divine_relic_end()
	relic_id = null
	relic_god = null
	divine_relic_forget()

// Also from Destroy (items.dm).
/obj/item/proc/divine_relic_forget()
	if (divine_relics_here)
		divine_relics_here -= src
		UNSETEMPTY(divine_relics_here)

// Who carries it, in hand, worn or in a bag, or null.
/obj/item/proc/divine_relic_carrier()
	var/atom/place = loc
	for (var/depth in 1 to 8)
		if (!place || isturf(place))
			return null
		if (ishuman(place))
			return place
		place = place.loc
	return null

// Taken in hand or put on (equipped, items.dm): written down once it has stayed
// a few seconds, so passing it around costs nothing.
/obj/item/proc/divine_relic_handled()
	divine_relic_loaded()
	addtimer(CALLBACK(src, TYPE_PROC_REF(/obj/item, divine_relic_note)), RELIC_NOTE_WAIT, TIMER_UNIQUE | TIMER_OVERRIDE)

// Writes down who carries it now. TRUE when that changed.
/obj/item/proc/divine_relic_note()
	if (!relic_id || !magic_access_applies())
		return FALSE
	var/list/R = divine_relic_row(relic_god, relic_id)
	if (!R)
		divine_relic_end()
		return FALSE
	var/mob/living/human/H = divine_relic_carrier()
	if (!H || H.divine_avatar_god)
		return FALSE
	var/side = H.divine_side()
	var/before = divine_relic_holder(R)
	if (before == H.real_name && R["holder_god"] == side)
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][relic_god]
	var/list/relics = divine_relics_clean(row["relics"]) || list()
	for (var/list/kept in relics)
		if (kept["id"] != relic_id)
			continue
		kept["holder_god"] = side
		if (before != H.real_name)
			var/list/holders = kept["holders"]
			holders += list(list("name" = H.real_name, "at" = world.realtime))
			if (holders.len > RELIC_HOLDERS_KEPT)
				holders.Cut(1, 2)
	row["relics"] = relics
	pantheon_save()
	if (before != H.real_name)
		divine_log_add(relic_god, null, "relic changed hands", H.real_name, 0, "[R["name"]][before ? ", from [before]" : ""]")
		faith_god_tell(relic_god, "[H.real_name] now holds your relic [R["name"]].")
		if (side && side != relic_god && divine_at_war(side, relic_god)) // divine_holy_war.dm
			faith_god_tell(side, "[H.real_name] holds [R["name"]], a relic of your enemy.")
	return TRUE

// Close examine (items.dm): those who follow its god read its history, those of
// another god only sense whose it is.
/obj/item/proc/divine_relic_examine(mob/living/human/user)
	if (!istype(user) || !magic_access_applies())
		return
	var/list/R = divine_relic_row(relic_god, relic_id)
	if (!R)
		return
	if (user.divine_follows(relic_god))
		to_chat(user, SPAN_NOTICE("<i>It is a relic of [divine_label_for(relic_god)]. [divine_relic_history(R)]</i>"))
	else if (user.divine_side())
		to_chat(user, SPAN_NOTICE("<i>You sense that it is holy to [divine_label_for(relic_god)].</i>"))

// ---- The bearer ------------------------------------------------------------------------------------

// The god this character stands with: their patron, else the god of their faith.
/mob/living/human/proc/divine_side()
	var/god = divine_book_key(divine_patron)
	if (god)
		return god
	return istext(religion) && religion != "none" ? faith_god_of(religion) : null

// The relic that favours this character now, or null. Costs one check in a
// world with no relic.
/mob/living/human/proc/divine_relic_bearing()
	if (!length(divine_relics_here) || !god_feature_enabled("relics"))
		return null
	for (var/obj/item/I in divine_relics_here)
		if (I.divine_relic_carrier() != src)
			continue
		var/side = divine_side()
		if (!side || side == I.relic_god)
			return I
	return null

// divine_favour_mood and divine_favour_learning_m (divine_favour.dm).
/mob/living/human/proc/divine_relic_mood(list/parts)
	if (divine_relic_bearing())
		parts["the comfort of what you carry"] = RELIC_MOOD

/mob/living/human/proc/divine_relic_learning_m()
	return divine_relic_bearing() ? RELIC_LEARNING_M : 1

#undef RELIC_HOLDERS_KEPT
#undef RELIC_NOTE_WAIT
#undef RELIC_LEARNING_M
#undef RELIC_MOOD

// ============================================================
// Avatars (staff-played gods plan, PR 4). Hidden mechanic: keep it out of
// changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// From Divine Sight, a god standing on holy ground of one of its faiths (within
// DIVINE_AVATAR_REACH tiles of an altar or holy site of a faith it holds) can
// take up a mortal body for up to an hour: GOD_BALANCE "avatar_cost" (300)
// from the reserve, once a day, persistent worlds only. The avatar carries
// nothing, is named for the god and shines faintly. It can be hurt and slain
// like anyone. Slain, it vanishes instead of dying: the god pays the same cost
// again (as much as the reserve holds), takes no avatar for
// "avatar_slain_bar_hours" (24), and whoever struck it down carries the god's
// defiler mark for "defiler_mark_days" (14). When it ends, anything it holds
// or wears drops where it stood and the god returns to Divine Sight. Avatars
// are never saved: a save first sends every avatar home
// (practice_rooms_close_for_save, which every save runs first). An avatar
// takes no part in magic (magic_allowed), so it can't use repositories, and
// none in mortal affairs: no faction, house or vote (faction_barred,
// divine_avatar_voteless). It can bless and heal by touch, and works its
// domain acts at half cost (divine_avatar_touch.dm).
// ============================================================

#define DIVINE_AVATAR_REACH 3
#define DIVINE_AVATAR_HOUR 36000
#define DIVINE_AVATAR_DAY 864000

var/global/list/divine_avatars = null // the avatars in this world, null until the first

/obj/item
	var/tmp/avatar_bound = FALSE          // non-lootable Tier 2 avatar vestment (qdel'd on drop/end)

/mob/living/human
	var/tmp/divine_avatar_god = null      // the god this body is an avatar of
	var/tmp/divine_avatar_until = 0       // world.time it ends
	var/tmp/datum/mind/divine_avatar_mind = null // the staff ghost's mind (their own body, if any)
	var/tmp/divine_avatar_reenter = FALSE
	var/tmp/divine_avatar_ghost_name = null
	var/tmp/divine_avatar_was_admin_ghost = FALSE
	var/tmp/divine_avatar_ckey = null
	var/list/divine_marks = null          // saved: god -> realtime its defiler mark fades
	var/divine_vessel_cd_until = 0        // saved: 24h cross-god Tier 1 vessel cooldown
	var/tmp/divine_vessel_god = null      // Tier 1 Inspired/Vessel god (non-combat passive only)
	var/tmp/divine_vessel_until = 0       // world.time Tier 1 vessel ends

// ---- Holy ground --------------------------------------------------------------------

/proc/divine_holy_ground(god, turf/T)
	god = divine_book_key(god)
	if (!god || !istype(T))
		return null
	for (var/obj/structure/altar/A in range(DIVINE_AVATAR_REACH, T))
		if (istext(A.religion) && A.religion != "none" && faith_god_of(A.religion) == god)
			return A
	return null

// ---- Rules ----------------------------------------------------------------------------

/proc/divine_avatar_barred_until(god)
	var/list/row = pantheon_god(god, FALSE)
	return row && isnum(row["avatar_barred"]) ? row["avatar_barred"] : 0

/proc/divine_avatar_of(god)
	god = divine_book_key(god)
	for (var/mob/living/human/H in divine_avatars)
		if (!QDELETED(H) && H.divine_avatar_god == god)
			return H
	return null

// Why god may not take up an avatar at T now, or null when it may.
/proc/divine_avatar_refusal(god, turf/T)
	if (!magic_access_applies())
		return "avatars walk only on persistent worlds"
	if (!god_feature_enabled("avatar"))
		return "avatars are switched off in config/god_balance.json"
	if (!pantheon_god_awake(god))
		return "your god is [pantheon_status(god)]"
	if (divine_avatar_of(god))
		return "your avatar already walks"
	var/barred = divine_avatar_barred_until(god)
	if (barred > world.realtime)
		return "your last avatar was slain; [round((barred - world.realtime) / DIVINE_AVATAR_HOUR, 0.1)] h until another"
	if (pantheon_daily_count(god, "avatar") >= 1)
		return "you have walked in a body once today already"
	if (!divine_holy_ground(god, T))
		return "you must stand on holy ground of one of your faiths"
	var/cost = round(god_balance_num("avatar_cost", 300) * magic_era_cost_mult())
	if (divine_reserve_of(god) < cost)
		return "your reserve holds less than [cost]"
	if (!istype(T) || T.density)
		return "there is no room to stand here"
	return null

// Tier 1 Mortal Vessel / Inspired Champion (24h target CD across all gods, non-combat passive only).
/proc/divine_inspire_vessel(god, mob/living/human/target, duration_ds = 18000)
	god = divine_book_key(god)
	if (!god || !istype(target) || QDELETED(target) || target.stat == DEAD)
		return FALSE
	if (world.realtime < target.divine_vessel_cd_until)
		return FALSE
	var/cost = round(120 * magic_era_cost_mult())
	if (!divine_reserve_spend(god, cost, "vessel", "inspired vessel", target.real_name))
		return FALSE
	target.divine_vessel_god = god
	target.divine_vessel_until = world.time + clamp(duration_ds, 12000, 18000)
	target.divine_vessel_cd_until = world.realtime + DIVINE_AVATAR_DAY
	to_chat(target, SPAN_NOTICE("<i>A quiet certainty settles over you.</i>"))
	return TRUE

// Auto-eject Tier 1 Vessel cleanly (zero i-frames, zero heal on eject).
/mob/living/human/proc/divine_vessel_check_eject()
	if (!divine_vessel_god)
		return FALSE
	var/low_hp = maxHealth > 0 && (health <= maxHealth * 0.25)
	if (world.time >= divine_vessel_until || low_hp || stat == DEAD)
		var/god = divine_vessel_god
		divine_vessel_god = null
		divine_vessel_until = 0
		if (low_hp || stat == DEAD)
			pantheon_daily_use(god, "avatar", 1)
		to_chat(src, SPAN_NOTICE("<i>The quiet certainty fades away.</i>"))
		return TRUE
	return FALSE

// ---- Taking one up ------------------------------------------------------------------------

/mob/observer/ghost/proc/divine_take_avatar()
	set category = "Divine"
	set name = "Take an avatar"
	set desc = "Walk among the living in a mortal body for up to an hour, on holy ground of your faiths."
	if (!divine_allowed())
		return
	var/god = divine_claim_of(client)
	if (!god)
		to_chat(src, SPAN_WARNING("Speak as a god first (Divine Patron)."))
		return
	var/turf/T = get_turf(src)
	var/why = divine_avatar_refusal(god, T)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	var/cost = god_balance_num("avatar_cost", 300)
	var/hours = god_balance_num("avatar_hours", 1)
	if (player_alert(src, "Take up a body here for up to [hours] h? It costs [cost] from your reserve. If it is slain you pay [cost] again, take no avatar for [god_balance_num("avatar_slain_bar_hours", 24)] h, and its slayer carries your mark.", "Take an avatar", list("Take it up", "Cancel")) != "Take it up")
		return
	if (!divine_allowed() || divine_claim_of(client) != god || get_turf(src) != T || divine_avatar_refusal(god, T))
		return
	if (!pantheon_daily_use(god, "avatar", 1))
		return
	if (!divine_reserve_spend(god, cost, ckey, "took an avatar", "[T.x],[T.y],[T.z]"))
		return
	divine_avatar_make(god, T, src, round(hours * DIVINE_AVATAR_HOUR))

// Makes the body and moves G's player into it. Returns the avatar.
/proc/divine_avatar_make(god, turf/T, mob/observer/ghost/G, duration)
	var/list/entry = divine_identity_of(G ? G.ckey : null)
	var/label = entry ? divine_identity_label(entry) : divine_label_for(god)
	var/mob/living/human/H = new /mob/living/human(T)
	H.real_name = label
	H.name = label
	H.divine_avatar_god = divine_book_key(god)
	H.divine_avatar_until = world.time + duration
	H.faction_barred = "They will not join a faction."
	H.divine_apply_look(god) // divine_avatar_look.dm
	H.overlays += image('icons/mob/divine_presence.dmi', "radiance")
	H.verbs += /mob/living/human/proc/divine_leave_avatar
	H.divine_touch_verbs() // divine_avatar_touch.dm
	LAZYADD(divine_avatars, H)
	if (G)
		H.divine_avatar_mind = G.mind
		H.divine_avatar_reenter = G.can_reenter_corpse
		H.divine_avatar_ghost_name = G.divine_saved_name
		H.divine_avatar_was_admin_ghost = G.admin_ghosted && divine_staff_client(G.client)
		H.divine_avatar_ckey = G.ckey
		G.divine_sight_stop()
		log_admin("[key_name(G)] took up an avatar of [god] at [T.x],[T.y],[T.z].")
		H.key = G.key
	H.visible_message(SPAN_NOTICE("<b>[label]</b> steps out of a soft radiance."))
	addtimer(CALLBACK(H, TYPE_PROC_REF(/mob/living/human, divine_avatar_end), "time"), duration)
	return H

/mob/living/human/proc/divine_leave_avatar()
	set category = "Divine"
	set name = "Leave the avatar"
	set desc = "Let this body go and return to Divine Sight."
	if (!divine_avatar_god || usr != src)
		return
	divine_avatar_end("left")

// Ends the avatar: drops what it holds, returns the player to Divine Sight
// and removes the body. why: "time", "left", "slain", "save" or "staff".
/mob/living/human/proc/divine_avatar_end(why)
	if (!divine_avatar_god || QDELETED(src))
		return FALSE
	if (why == "time" && world.time < divine_avatar_until)
		return FALSE
	var/god = divine_avatar_god
	divine_avatar_god = null
	LAZYREMOVE(divine_avatars, src)
	var/turf/T = get_turf(src)
	var/list/held = get_equipped_items(TRUE)
	for (var/obj/item/I in list(l_hand, r_hand))
		held |= I
	for (var/obj/item/I in held)
		if (I && I.avatar_bound)
			qdel(I)
		else
			drop_from_inventory(I, T, TRUE)
	if (buckled)
		buckled.unbuckle_mob()
	visible_message(why == "slain" ? SPAN_WARNING("<b>[real_name]</b> breaks apart into fading light.") : SPAN_NOTICE("<b>[real_name]</b> fades into a soft radiance and is gone."))
	if (key)
		var/mob/observer/ghost/N = new /mob/observer/ghost(src)
		N.mind = divine_avatar_mind
		N.can_reenter_corpse = divine_avatar_reenter
		N.name = divine_avatar_ghost_name || N.name
		N.real_name = N.name
		N.key = key
		N.admin_ghosted = divine_avatar_was_admin_ghost && divine_staff_client(N.client)
		if (divine_avatar_mind && divine_avatar_mind.current && divine_avatar_mind.current != src)
			divine_avatar_mind.current.teleop = N
		var/list/entry = divine_identity_of(N.ckey)
		if (entry && N.client && divine_rights(N, FALSE))
			N.divine_sight_start(entry)
	else if (divine_avatar_mind && divine_avatar_ckey)
		var/client/C = directory[divine_avatar_ckey]
		if (C && isghost(C.mob) && !C.mob.mind)
			var/mob/observer/ghost/G = C.mob
			G.mind = divine_avatar_mind
			G.can_reenter_corpse = divine_avatar_reenter
			if (divine_avatar_mind.current && divine_avatar_mind.current != src)
				divine_avatar_mind.current.teleop = G
	divine_avatar_mind = null
	divine_avatar_was_admin_ghost = FALSE
	divine_avatar_ckey = null
	log_admin("The avatar of [god] ended ([why]) at [T ? "[T.x],[T.y],[T.z]" : "nowhere"].")
	qdel(src)
	return TRUE

// Logout() (covenant.dm): disconnecting while in an avatar returns the saved
// mind to a ghost before the body is removed, so reconnecting keeps it.
/mob/living/human/proc/divine_avatar_logout()
	if (divine_avatar_god && !QDELETED(src))
		divine_avatar_end("disconnect")

// death() (death.dm): an avatar never dies; it vanishes. TRUE when this was one.
/mob/living/human/proc/divine_avatar_slain()
	if (!divine_avatar_god)
		return FALSE
	var/god = divine_avatar_god
	var/mob/living/human/killer = last_harmed
	if (!istype(killer) && ishuman(lastattacker))
		killer = lastattacker
	var/cost = god_balance_num("avatar_cost", 300)
	var/paid = min(cost, round(divine_reserve_of(god)))
	if (paid > 0)
		divine_reserve_spend(god, paid, null, "lost its avatar", istype(killer) ? killer.magic_key() : null)
	divine_avatar_bar(god, world.realtime + god_balance_num("avatar_slain_bar_hours", 24) * DIVINE_AVATAR_HOUR)
	if (istype(killer) && killer != src && !killer.divine_avatar_god)
		killer.divine_mark(god, god_balance_num("defiler_mark_days", 14))
	divine_log_add(god, null, "avatar slain", istype(killer) ? killer.magic_key() : null, paid, istype(killer) ? "by [killer.real_name]" : "by no one known")
	divine_avatar_end("slain")
	return TRUE

/proc/divine_avatar_bar(god, until)
	var/key = divine_book_key(god)
	if (!key || !pantheon_god(key))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][key]
	row["avatar_barred"] = until
	pantheon_save()
	return TRUE

// Every save (practice_rooms_close_for_save, practice_rooms.dm): avatars are never saved.
/proc/divine_avatars_dismiss_for_save()
	for (var/mob/living/human/H in (islist(divine_avatars) ? divine_avatars.Copy() : list()))
		H.divine_avatar_end("save")
	return TRUE

// ---- Defiler marks (filled in further by holy wars, PR 6) ------------------------------------

/mob/living/human/proc/divine_mark(god, days)
	god = divine_book_key(god)
	if (!god || !isnum(days) || days <= 0)
		return FALSE
	if (!islist(divine_marks))
		divine_marks = list()
	divine_marks[god] = max(divine_marks[god] || 0, world.realtime + round(days * DIVINE_AVATAR_DAY))
	log_game("[key_name(src)] now carries the defiler mark of [god].")
	return TRUE

// Whether this character carries god's defiler mark now (divine_favour.dm uses it).
/mob/living/human/proc/divine_marked_by(god)
	god = divine_book_key(god)
	if (!god || !islist(divine_marks) || !isnum(divine_marks[god]))
		return FALSE
	if (divine_marks[god] <= world.realtime)
		divine_marks -= god
		if (!divine_marks.len)
			divine_marks = null
		return FALSE
	return TRUE

// Region travel (region_travel_faith.dm): a clean copy of carried marks, or null.
/proc/divine_marks_clean(list/M)
	if (!islist(M))
		return null
	. = list()
	for (var/god in M)
		if (istext(god) && length(god) && length(god) <= 64 && isnum(M[god]) && M[god] > world.realtime)
			.[god] = min(M[god], world.realtime + 60 * DIVINE_AVATAR_DAY)
	var/list/out = .
	if (!out.len || out.len > 20)
		return null

#undef DIVINE_AVATAR_REACH
#undef DIVINE_AVATAR_HOUR
#undef DIVINE_AVATAR_DAY

// Discord notices for a character's owner (Val, 2026-12-07, Discord gameplay
// plan): when something happens to a character while its player is away, the
// game tells CivilizationBot, which sends a DM only to a verified owner who
// opted in with /civ notify. The game decides what happened and to whom; the
// bot decides whether anyone wants to hear it.
//
// Kinds: died, hurt (while away), restart (the land's planned shutdown or
// restart, for owners asleep in it), order_filled (a work order the character
// posted was filled), ai_job (an inactive-slot job ended), letter (a letter
// from a fellow faction member arrived at the board, faction_letters.dm),
// plan_waiting (a plan or order on the board waits for the character's approval,
// agent_control/agent_discord_requests.dm; "plan" names it for the bot's buttons).
//
// Every notice names only the owner's own character and land. Attackers,
// positions and anything hidden are never sent. Delivery is the ordinary
// asynchronous webhook queue, so a missing or slow bot never delays the game.

#define DISCORD_NOTICE_TEXT 300
#define DISCORD_NOTICE_HURT_GAP 18000 // 30 minutes of world.time between hurt notices for one character
#define DISCORD_NOTICE_HURT_MIN 5 // smaller hits are not worth a DM

var/global/list/discord_notice_hurt_at // owner key -> world.time of the last hurt notice; LAZYINITLIST

/// The BYOND account (or "d:" Discord account) that owns owner_key, or null when it is not a player's.
/proc/discord_notice_account(owner_key)
	var/account = owner_key_account(owner_key)
	if (!istext(account) || !length(account))
		return null
	if (is_agent_account(account) || is_managed_player_account(account) || persistence_guest_account(account))
		return null
	return account

/// Queues one notice for the owner of owner_key, with any further fields in more. Returns TRUE when queued.
/proc/discord_notice(owner_key, kind, text, character = null, list/more = null)
	if (!webhook_enabled() && !region_ooc_linked())
		return FALSE
	if (!istext(kind) || !istext(text) || !length(text))
		return FALSE
	var/account = discord_notice_account(owner_key)
	if (!account)
		return FALSE
	var/list/query = list("ckey" = account, "kind" = kind, "text" = copytext(text, 1, DISCORD_NOTICE_TEXT + 1), "slot" = owner_key_slot(owner_key))
	if (istext(character) && length(character))
		query["character"] = copytext(character, 1, 81)
	for (var/field in more)
		query[field] = more[field]
	if (map)
		query["land"] = copytext(land_display_name(map), 1, 81)
	webhook_add_region(query)
	if (!webhook_enabled())
		return region_staff_relay_notice(query)
	try
		webhook_send("player_notice", query)
	catch
		return FALSE
	return TRUE

/// A character's owner is away: nobody is playing the body right now.
/mob/living/human/proc/discord_notice_away()
	return !client && istext(persistence_owner_ckey) && length(persistence_owner_ckey)

/// Hook (death.dm): a character died while its player was away.
/proc/discord_notice_death(mob/living/human/H)
	if (!istype(H) || !H.discord_notice_away())
		return
	discord_notice(H.persistence_owner_ckey, "died", "[H.real_name] died while you were away.", H.real_name)

/// Hook (human_damage.dm apply_damage): a character was hurt while its player was away.
/// One notice per character per half hour, for real hits only.
/proc/discord_notice_hurt(mob/living/human/H, damage, damagetype)
	if (!istype(H) || damage < DISCORD_NOTICE_HURT_MIN || damagetype == HALLOSS || H.stat == DEAD || !H.discord_notice_away())
		return
	LAZYINITLIST(discord_notice_hurt_at)
	var/owner = H.persistence_owner_ckey
	var/last = discord_notice_hurt_at[owner]
	if (isnum(last) && world.time >= last && world.time - last < DISCORD_NOTICE_HURT_GAP)
		return
	discord_notice_hurt_at[owner] = world.time
	discord_notice(owner, "hurt", "[H.real_name] was hurt while you were away.", H.real_name)

/// Hook (shutdown_notice.dm): a planned shutdown or restart, for owners asleep in this land.
/proc/discord_notice_planned_shutdown(kind, seconds)
	if ((!webhook_enabled() && !region_ooc_linked()) || !isnum(seconds) || seconds < 60)
		return
	var/what = host_countdown().noun(kind)
	var/list/told = list()
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat == DEAD || !H.discord_notice_away() || told[H.persistence_owner_ckey])
			continue
		told[H.persistence_owner_ckey] = TRUE
		discord_notice(H.persistence_owner_ckey, "restart", "The land where [H.real_name] sleeps has a planned [what] in [host_countdown().time_text(seconds)]. [H.real_name] is saved with the land.", H.real_name)

/// Hook (faction_work_orders.dm): the last unit of a work order was delivered.
/proc/discord_notice_order_filled(obj/item/faction_work_order/O, faction)
	if (!O || !istext(O.poster_owner))
		return
	var/what = O.stockpile_name ? "goods for the [O.stockpile_name] stockpile" : (faction_work_commodities()[O.commodity] || "goods")
	discord_notice(O.poster_owner, "order_filled", "Work order #[O.order_id] ([what]) on [faction || "your faction"]'s board was filled.", O.poster_name)

/// Hook (inactive_slot_jobs.dm finish_job): an AI job for an inactive character ended.
/// The owner reclaiming control is not news to them, and the test job is never announced.
/proc/discord_notice_ai_job(datum/agent_character/inactive_slot/J, new_status, reason)
	if (!J || new_status == "cancelled" || J.action == "gather_flint")
		return
	var/mob/living/human/H = J.body
	var/name = istype(H) ? H.real_name : "Your character"
	var/how = new_status == "completed" ? "finished" : "stopped"
	var/why = istext(reason) && length(reason) ? " [reason]" : ""
	discord_notice(J.owner, "ai_job", "[name]'s AI job [how].[why]", istype(H) ? H.real_name : null)

#undef DISCORD_NOTICE_TEXT
#undef DISCORD_NOTICE_HURT_GAP
#undef DISCORD_NOTICE_HURT_MIN

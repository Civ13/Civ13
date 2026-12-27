// Offering of the self (docs/ritual-offering-plan.md, PR 1: the rite core).
// The rite is public religion. What a god gains from it is hidden and lives in
// code/modules/divine/ (later PRs).
// ------------------------------------------------------------
// A character who has lived long enough may give up everything they know at
// an altar of their own faith. Clergy of that faith on another account lead
// the rite from the altar's menu ("Lead an offering"); the offerer confirms,
// kneels through a vigil beside the altar, confirms again and dies of the
// rite. Nothing they knew survives: no death legacy, no revival (only staff
// can revive). The body can still be buried. Each offering is written to the
// shared player records (kind "offering"), so every region knows the
// account's offerings; Offering rank reads them (PR 2).
//
// Numbers and the kill switch live in config/offering_balance.json. The rite
// ships switched off and is switched on once Offering rank exists.
// ============================================================

#define OFFERING_DAY 864000 // deciseconds of world.realtime in a day

/mob/living/human
	var/offered_to_god = FALSE        // saved: died of the rite; revival refused (death_burial.dm)
	var/list/offering_memorial = null // saved on the body: name, faith, faction, at, account hash
	var/offering_seen_at = 0          // saved: world.realtime this character was first seen alive
	var/offering_played = 0           // saved: seconds this character has been played
	var/tmp/offering_last_tick = 0
	var/tmp/offering_last_damage = 0
	var/tmp/offering_hurt_at = 0      // world.time of the last damage taken
	var/tmp/offering_busy = FALSE
	var/inheritors_insight_until = 0  // saved: world.realtime the heir's blessing ends; travels in the faith block
	var/tmp/offering_rank_cached = null // the account's Offering rank, read from the shared records
	var/tmp/offering_rank_read_at = 0

var/global/list/offering_balance_cache = null // config/offering_balance.json
var/global/offering_switch = null            // staff kill switch: null follows the config, FALSE stops it

/proc/offering_balance(key)
	if (!islist(offering_balance_cache))
		offering_balance_cache = list()
		if (fexists("config/offering_balance.json"))
			try
				var/list/L = json_decode(file2text("config/offering_balance.json"))
				if (islist(L))
					offering_balance_cache = L
			catch(var/exception/e)
				log_debug("offering_balance.json ignored: [e]")
	return offering_balance_cache[key]

/proc/offering_balance_num(key, fallback)
	var/v = offering_balance(key)
	return isnum(v) ? v : fallback

/proc/offering_enabled()
	if (offering_switch == FALSE)
		return FALSE
	if (offering_balance("enabled") != TRUE)
		return FALSE
	return map && map.persistence && death_legacy_enabled()

// Called each life tick from burial_faction_tick() (death_burial.dm): the
// character's age and play time, and when it was last hurt. Players only.
/mob/living/human/proc/offering_tick()
	if (!client || stat == DEAD)
		return
	if (!offering_seen_at)
		offering_seen_at = world.realtime
	var/now = world.time
	if (offering_last_tick && now > offering_last_tick && now - offering_last_tick < 600)
		offering_played += round((now - offering_last_tick) / 10)
	offering_last_tick = now
	var/damage = getBruteLoss() + getBurnLoss()
	if (damage > offering_last_damage + 0.5)
		offering_hurt_at = now
	offering_last_damage = damage

// What the character holds: research subjects and total scholarship.
/mob/living/human/proc/offering_knowledge()
	var/subjects = islist(known_recipe_nodes) ? known_recipe_nodes.len : 0
	var/total = 0
	if (islist(scholarship))
		for (var/discipline in scholarship)
			if (isnum(scholarship[discipline]))
				total += scholarship[discipline]
	return list(subjects, round(total, 0.1))

// The account's offerings in the shared player records, newest first.
/proc/offering_records(ckey)
	. = list()
	ckey = ckey(ckey)
	if (!length(ckey))
		return
	for (var/list/record in shared_records.records_for(ckey))
		if (record["kind"] == "offering" && !record["revoked"])
			. += list(record)

// Seconds since the account's last offering, or null when it never offered.
/proc/offering_since_last(ckey)
	var/latest = null
	for (var/list/record in offering_records(ckey))
		var/list/body = record["body"]
		if (islist(body) && isnum(body["at"]) && (isnull(latest) || body["at"] > latest))
			latest = body["at"]
	return isnull(latest) ? null : (world.realtime - latest) / 10

// ---- Offering rank (PR 2) ----------------------------------------------------------
// Each offering an account made raises its rank by one, up to max_rank. Every
// later character of the account learns a little faster: scholarship, skill
// gains, studying chapters and researching. No knowledge comes back.

/proc/offering_rank_of(ckey)
	return min(offering_balance_num("max_rank", 5), length(offering_records(ckey)))

// Read from disk at most every few minutes, never on every gain.
/mob/living/human/proc/offering_rank()
	if (!ckey)
		return 0
	if (isnull(offering_rank_cached) || world.time - offering_rank_read_at > 3000)
		offering_rank_cached = offering_rank_of(ckey)
		offering_rank_read_at = world.time
	return offering_rank_cached

// The learning multiplier (playstyle_traits.dm, scholarship.dm, scholar_tools.dm).
// study: scholarship and reading, where an heir's blessing also counts.
/mob/living/human/proc/offering_learning_m(study = FALSE)
	if (!map || !map.persistence)
		return 1
	var/rank = offering_rank()
	. = rank > 0 ? 1 + rank * offering_balance_num("rank_bonus", 0.04) : 1
	if (study && inheritors_insight_until > world.realtime)
		. *= offering_balance_num("heir_mult", 1.5)

// ---- The heir (PR 4) ---------------------------------------------------------------
// During the vigil the offerer may name a living member of the same faith who
// is present. The heir gets Inheritor's insight: 7 days of x1.5 scholarship
// gains and reading. No knowledge passes. An account is named heir at most once
// per 14 days.

/proc/offering_heir_since(ckey)
	var/latest = null
	for (var/list/record in shared_records.records_for(ckey))
		if (record["kind"] != "offering_heir" || record["revoked"])
			continue
		var/list/body = record["body"]
		if (islist(body) && isnum(body["at"]) && (isnull(latest) || body["at"] > latest))
			latest = body["at"]
	return isnull(latest) ? null : (world.realtime - latest) / 10

// Why M can't be named heir of H, or null.
/mob/living/human/proc/offering_heir_refusal(mob/living/human/M)
	if (!istype(M) || M == src || QDELETED(M) || M.stat == DEAD || M.religion != religion || !M.client || !M.ckey)
		return "the heir must be a living member of the faith, here"
	if (!verified_discord_id(M.ckey))
		return "the heir's account must be verified on Discord"
	if (client && owner_key_account(client.owner_key()) == owner_key_account(M.client.owner_key()))
		return "the heir must be another account"
	if (client && ((client.computer_id && client.computer_id == M.client.computer_id) || (client.address && client.address == M.client.address)))
		return "the heir shares a computer or address"
	if (shared_records.playtime_hours(M.ckey) < offering_balance_num("heir_hours", 5))
		return "the heir has not played long enough"
	var/since = offering_heir_since(M.ckey)
	if (!isnull(since) && since < offering_balance_num("heir_cooldown_days", 14) * 86400)
		return "that account was named heir too recently"
	return null

// Asked of the offerer before the vigil. Returns the heir, or null.
/mob/living/human/proc/offering_pick_heir(obj/structure/altar/A)
	var/list/choices = list()
	for (var/mob/living/human/M in range(7, A))
		if (!offering_heir_refusal(M))
			choices[M.real_name] = M
	if (!choices.len)
		return null
	var/list/options = list("No heir") + sortList(choices)
	var/picked = player_input(src, "Name an heir? They study faster for [offering_balance_num("heir_days", 7)] days. Nothing you know passes to them.", "Offering of the self", "No heir", "anything", options, TRUE)
	return choices[picked]

// At the rite's end. TRUE when the blessing was given.
/proc/offering_bless_heir(mob/living/human/H, mob/living/human/heir)
	if (!istype(heir) || H.offering_heir_refusal(heir))
		return FALSE
	if (!shared_records.add(heir.ckey, "offering_heir", list("at" = world.realtime, "land" = accolade_land_here(), "faith" = H.religion)))
		return FALSE
	heir.inheritors_insight_until = world.realtime + offering_balance_num("heir_days", 7) * OFFERING_DAY
	to_chat(heir, "<span class='notice'><b>[H.real_name] names you their heir.</b> For [offering_balance_num("heir_days", 7)] days you study and gain scholarship faster.</span>")
	log_game("Offering: [key_name(H)] named [key_name(heir)] heir.")
	return TRUE

// Why this character can't offer themselves now, or null.
/mob/living/human/proc/offering_refusal()
	if (!offering_enabled())
		return "the offering of the self is not held in this land"
	if (stat != CONSCIOUS || lying || restrained() || buckled || length(grabbed_by))
		return "they must kneel freely, awake and unbound"
	if (!client || !ckey || !verified_discord_id(ckey))
		return "their account must be verified on Discord"
	if (divine_is_own_god()) // divine_permissions.dm
		return "a god's own character can't be offered"
	if (justice_custody_court || justice_death_court || justice_brand)
		return "someone held, sentenced or branded by a court can't be offered"
	if (offering_hurt_at && world.time - offering_hurt_at < offering_balance_num("hurt_minutes", 5) * 600)
		return "they were hurt too recently"
	if (!istext(religion) || religion == "none")
		return "they must belong to a faith"
	if (!offering_seen_at || world.realtime - offering_seen_at < offering_balance_num("min_days", 7) * OFFERING_DAY)
		return "this character has not lived long enough ([offering_balance_num("min_days", 7)] days)"
	if (offering_played < offering_balance_num("min_hours", 10) * 3600)
		return "this character has not been played long enough ([offering_balance_num("min_hours", 10)] hours)"
	var/list/K = offering_knowledge()
	if (K[1] < offering_balance_num("min_subjects", 15) && K[2] < offering_balance_num("min_scholarship", 50))
		return "they know too little to give ([offering_balance_num("min_subjects", 15)] subjects or [offering_balance_num("min_scholarship", 50)] scholarship)"
	var/since = offering_since_last(ckey)
	if (!isnull(since) && since < offering_balance_num("cooldown_days", 14) * 86400)
		return "this account made an offering less than [offering_balance_num("cooldown_days", 14)] days ago"
	return null

// Why this leader can't lead an offering of H, or null.
/mob/living/human/proc/offering_leader_refusal(mob/living/human/H)
	if (!(faith_rank_now() in list("clergy", "head")) || !faith_may_worship())
		return "only clergy of the faith lead an offering"
	if (faith_sanct_blocks(TRUE)) // faith_sanctity.dm: clergy of a faith with a god must be sanctified
		return "you are not sanctified"
	if (!istype(H) || H == src || H.religion != religion)
		return "the offerer must be another member of your faith"
	if (!client || !H.client || owner_key_account(client.owner_key()) == owner_key_account(H.client.owner_key()))
		return "you can't lead your own account's offering"
	if ((client.computer_id && client.computer_id == H.client.computer_id) || (client.address && client.address == H.client.address))
		return "you share a computer or address with them"
	return null

// Both still at the altar, awake and unhurt.
/proc/offering_vigil_holds(mob/living/human/leader, mob/living/human/H, obj/structure/altar/A, turf/leader_at, turf/offerer_at, hurt_at)
	if (QDELETED(leader) || QDELETED(H) || QDELETED(A) || !leader.client || !H.client)
		return FALSE
	if (leader.stat != CONSCIOUS || H.stat != CONSCIOUS || H.restrained() || length(H.grabbed_by))
		return FALSE
	if (get_turf(leader) != leader_at || get_turf(H) != offerer_at || !within_reach(H, A))
		return FALSE
	return H.offering_hurt_at == hurt_at

// From the altar's menu (religions.dm).
/mob/living/human/proc/offering_lead(obj/structure/altar/A)
	if (!istype(A) || QDELETED(A) || A.religion != religion || offering_busy)
		return FALSE
	if (!offering_enabled())
		to_chat(src, SPAN_WARNING("The offering of the self is not held in this land."))
		return FALSE
	var/list/choices = list()
	for (var/mob/living/human/M in range(1, A))
		if (storey_out_of_reach(A, M))
			continue
		if (M == src || !M.ckey || M.stat == DEAD)
			continue
		if (offering_helpless(M)) // offering_unwilling.dm
			choices["[M.real_name] (helpless)"] = M
		else if (M.religion == religion && M.client)
			choices[M.real_name] = M
	if (!choices.len)
		to_chat(src, SPAN_WARNING("No member of your faith kneels beside the altar."))
		return FALSE
	var/picked = player_input(src, "Who offers themselves? They must stand beside the altar.", "Lead an offering", null, "anything", sortList(choices), TRUE)
	var/mob/living/human/H = choices[picked]
	if (!H)
		return FALSE
	if (offering_helpless(H))
		if (H.offering_busy)
			return FALSE
		offering_busy = TRUE
		H.offering_busy = TRUE
		. = offering_unwilling_rite(H, A)
		offering_busy = FALSE
		if (!QDELETED(H))
			H.offering_busy = FALSE
		return
	var/why = offering_leader_refusal(H) || H.offering_refusal()
	if (why)
		to_chat(src, SPAN_WARNING("[H.real_name] can't be offered: [why]."))
		return FALSE
	if (H.offering_busy)
		return FALSE
	offering_busy = TRUE
	H.offering_busy = TRUE
	. = offering_rite(H, A)
	offering_busy = FALSE
	if (!QDELETED(H))
		H.offering_busy = FALSE

/mob/living/human/proc/offering_rite(mob/living/human/H, obj/structure/altar/A)
	var/vigil = max(10, offering_balance_num("vigil_seconds", 60))
	var/list/K = H.offering_knowledge()
	var/warning = "[real_name] asks whether you will offer yourself to [religion].\n\nYou lose EVERYTHING this character knows: all [K[1]] research subjects, all scholarship, every skill gain and mastery. Nothing comes back: not through a new character, a burial or a revival. This character dies at the end of the rite.\n\nYour account gains Offering rank, which helps every later character learn faster.\n\nKneel beside the altar for [vigil] seconds, then confirm once more."
	if (player_alert(H, warning, "Offering of the self", list("Refuse", "Offer")) != "Offer")
		to_chat(src, SPAN_NOTICE("[H.real_name] refuses the offering."))
		return FALSE
	if (offering_leader_refusal(H) || H.offering_refusal() || !within_reach(H, A))
		to_chat(src, SPAN_WARNING("The offering can't begin."))
		return FALSE
	var/mob/living/human/heir = H.offering_pick_heir(A)
	var/turf/leader_at = get_turf(src)
	var/turf/offerer_at = get_turf(H)
	var/hurt_at = H.offering_hurt_at
	A.visible_message("<span class='notice'><b>[H.real_name]</b> kneels at the altar of [religion] as [real_name] begins the offering of the self.</span>")
	log_game("[key_name(src)] began leading the offering of [key_name(H)] at [A.x],[A.y],[A.z] ([religion]).")
	for (var/i in 1 to vigil)
		sleep(10)
		if (!offering_vigil_holds(src, H, A, leader_at, offerer_at, hurt_at))
			if (!QDELETED(A))
				A.visible_message("<span class='notice'>The offering is broken off.</span>")
			return FALSE
	if (player_alert(H, "The vigil is kept. Offer yourself now? This can't be undone.", "Offering of the self", list("Refuse", "Offer")) != "Offer")
		A.visible_message("<span class='notice'>[H.real_name] rises from the altar. The offering is not made.</span>")
		return FALSE
	if (!offering_vigil_holds(src, H, A, leader_at, offerer_at, hurt_at) || offering_leader_refusal(H) || H.offering_refusal())
		A.visible_message("<span class='notice'>The offering is broken off.</span>")
		return FALSE
	return offering_complete(H, A, src, heir)

// The rite's end: record the offering, then the character dies of it.
/proc/offering_complete(mob/living/human/H, obj/structure/altar/A, mob/living/human/leader, mob/living/human/heir = null)
	var/list/K = H.offering_knowledge()
	var/account = H.client ? H.client.owner_key() : H.ckey
	var/list/body = list("at" = world.realtime, "land" = accolade_land_here(), "faith" = H.religion, "subjects" = K[1], "scholarship" = K[2], "character" = "[H.real_name]")
	if (!shared_records.add(H.ckey, "offering", body))
		to_chat(leader, SPAN_WARNING("The offering could not be recorded. Try again in a minute."))
		return FALSE
	accolade_meet(H.ckey, "devoted") // accolades.dm
	offering_god_favour(H, H.religion, K, account) // hidden: what a god gains
	if (heir)
		offering_bless_heir(H, heir)
	H.offered_to_god = TRUE
	H.offering_memorial = list("name" = "[H.real_name]", "faith" = H.religion, "faction" = H.civilization || "none", "at" = world.realtime, "account" = burial_hash(account)) // burial_hash: death_burial.dm
	A.visible_message("<span class='notice'><b>[H.real_name]</b> gives themselves to [H.religion]. Their breath leaves them at the altar.</span>")
	to_chat(H, "<span class='notice'><b>You give everything you were to [H.religion].</b></span>")
	log_game("Offering: [key_name(H)] offered themselves to [H.religion] at [A.x],[A.y],[A.z], led by [key_name(leader)] ([K[1]] subjects, [K[2]] scholarship).")
	message_admins("[key_name_admin(H)] offered themselves to [H.religion], led by [key_name_admin(leader)].")
	H.death()
	if (H.stat != DEAD) // something kept them alive: nothing was given
		H.offered_to_god = FALSE
		H.offering_memorial = null
		return FALSE
	H.spellwork_wipe_drafts() // spellwork_engine.dm
	SEND_SIGNAL(divine_signal_bus_get(), COMSIG_OFFERING_OF_SELF, H, faith_god_of(H.religion))
	return TRUE

#undef OFFERING_DAY

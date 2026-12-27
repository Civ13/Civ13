// Phase 2 lively persistence NPC society: era-organic physical-attractor
// caravans, anti-arbitrage / anti-heist economy, 6 archetypes (merchants,
// watchmen, laborers, pilgrims, raiders, seasonal wildlife), real-life parity
// face/writ identity, 5m cached rumor digest, and npc_society_v1 persistence.
// All global lists stay null until first use (zero eager global lists).

var/global/list/npc_society_quadrant_cd = null
var/global/list/npc_society_boycotts = null
var/global/list/npc_society_anchor_trust = null
var/global/list/npc_society_muster_posts = null
var/global/npc_society_last_caravan_at = 0
var/global/npc_society_active_caravans = 0
var/global/npc_society_pilgrims_today = 0
var/global/npc_society_pilgrims_day = -1
var/global/npc_society_last_raid_at = 0
var/global/npc_society_rumor_digest = null
var/global/npc_society_rumor_at = 0

/obj/item/var/stolen_caravan_until = 0
/mob/living/simple_animal/var/npc_is_pilgrim = FALSE

/proc/npc_society_ensure_state()
	if (!npc_society_quadrant_cd)
		npc_society_quadrant_cd = list()
	if (!npc_society_boycotts)
		npc_society_boycotts = list()
	if (!npc_society_anchor_trust)
		npc_society_anchor_trust = list()
	if (!npc_society_muster_posts)
		npc_society_muster_posts = list()

/proc/npc_society_quadrant_key(turf/T)
	if (!T)
		return null
	return "[T.z]:[round((T.x - 1) / NPC_CARAVAN_QUADRANT_SIZE)]:[round((T.y - 1) / NPC_CARAVAN_QUADRANT_SIZE)]"

/proc/npc_society_register_attractor(atom/A, kind = "waystone")
	if (!A || QDELETED(A))
		return FALSE
	return npc_spatial_index_poi(A, kind)

// --- Era 0-9 caravan caps, purses, strongboxes & scarce imports ---

/proc/npc_caravan_cap_for_era(era)
	if (era >= 6)
		return NPC_CARAVAN_CAP_E6_9
	if (era >= 3)
		return NPC_CARAVAN_CAP_E3_5
	return NPC_CARAVAN_CAP_E0_2

/proc/npc_caravan_purse_cap(era)
	switch (clamp(round(era), 0, 9))
		if (0) return 0
		if (1) return 120
		if (2) return 300
		if (3) return 500
		if (4) return 800
		if (5) return 1200
		if (6) return 1800
		if (7) return 2500
		if (8) return 3000
		if (9) return 4000
	return 0

/proc/npc_caravan_strongbox_cap(era)
	if (era <= 0)
		return 0
	if (era <= 2)
		return NPC_STRONGBOX_CAP_E1_2
	if (era <= 5)
		return NPC_STRONGBOX_CAP_E3_5
	return NPC_STRONGBOX_CAP_E6_9

/// Closed-loop anti-arbitrage invariant: caravans never pay more than 65% of sell price.
/proc/npc_caravan_buy_price(sell_price)
	if (!isnum(sell_price) || sell_price <= 0)
		return 0
	return max(0, round(sell_price * NPC_CARAVAN_MAX_BUY_RATIO))

/// Reconciled Era 0-9 scarce import table (1.5x-2.5x domestic markup, finite
/// per-visit caps, zero current-era capstones). Iridium is Era 9 contract-only.
/proc/npc_scarce_imports(era)
	var/e = clamp(round(era), 0, 9)
	switch (e)
		if (0)
			return list(
				"flint" = list("path" = /obj/item/weapon/flint, "cap" = 6, "markup" = 1.8),
				"rope" = list("path" = /obj/item/stack/material/rope, "cap" = 6, "markup" = 1.6),
				"salt" = list("path" = /obj/item/weapon/reagent_containers/food/condiment/saltpile/rock, "cap" = 4, "markup" = 1.7)
			)
		if (1)
			return list(
				"copper_ore" = list("path" = /obj/item/stack/ore/copper, "cap" = 12, "markup" = 1.7),
				"tin_ore" = list("path" = /obj/item/stack/ore/tin, "cap" = 12, "markup" = 1.8)
			)
		if (2)
			return list(
				"iron_ore" = list("path" = /obj/item/stack/ore/iron, "cap" = 12, "markup" = 1.6),
				"zinc_ore" = list("path" = /obj/item/stack/ore/zinc, "cap" = 10, "markup" = 1.7),
				"lead_ore" = list("path" = /obj/item/stack/ore/lead, "cap" = 10, "markup" = 1.8),
				"coal" = list("path" = /obj/item/stack/ore/coal, "cap" = 12, "markup" = 1.6),
				"saltpeter" = list("path" = /obj/item/stack/ore/saltpeter, "cap" = 10, "markup" = 1.9),
				"sulphur" = list("path" = /obj/item/stack/ore/sulphur, "cap" = 10, "markup" = 1.9),
				"cinnabar" = list("path" = /obj/item/stack/ore/mercury, "cap" = 6, "markup" = 2.0),
				"silk" = list("path" = /obj/item/stack/material/silk, "cap" = 6, "markup" = 2.2)
			)
		if (3)
			return list(
				"cinnabar" = list("path" = /obj/item/stack/ore/mercury, "cap" = 6, "markup" = 2.0),
				"saltpeter" = list("path" = /obj/item/stack/ore/saltpeter, "cap" = 12, "markup" = 1.8),
				"sulphur" = list("path" = /obj/item/stack/ore/sulphur, "cap" = 12, "markup" = 1.8),
				"steel" = list("path" = /obj/item/stack/material/steel, "cap" = 8, "markup" = 2.0)
			)
		if (4)
			return list(
				"rubber" = list("path" = /obj/item/stack/material/rubber, "cap" = 16, "markup" = 2.0),
				"coal" = list("path" = /obj/item/stack/ore/coal, "cap" = 20, "markup" = 1.6),
				"saltpeter" = list("path" = /obj/item/stack/ore/saltpeter, "cap" = 16, "markup" = 1.8),
				"sulphur" = list("path" = /obj/item/stack/ore/sulphur, "cap" = 16, "markup" = 1.8)
			)
		if (5)
			return list(
				"bauxite" = list("path" = /obj/item/stack/ore/bauxite, "cap" = 25, "markup" = 2.0),
				"aluminium" = list("path" = /obj/item/stack/material/aluminium, "cap" = 15, "markup" = 2.2),
				"rubber" = list("path" = /obj/item/stack/material/rubber, "cap" = 16, "markup" = 1.9),
				"nickel" = list("path" = /obj/item/stack/ore/nickel, "cap" = 12, "markup" = 2.1),
				"cobalt" = list("path" = /obj/item/stack/ore/cobalt, "cap" = 12, "markup" = 2.1),
				"chromite" = list("path" = /obj/item/stack/ore/chromite, "cap" = 12, "markup" = 2.1)
			)
		if (6)
			return list(
				"uranium" = list("path" = /obj/item/stack/ore/uranium, "cap" = 10, "markup" = 2.4),
				"borax" = list("path" = /obj/item/stack/ore/feedstock/borax, "cap" = 10, "markup" = 2.0),
				"rutile" = list("path" = /obj/item/stack/ore/feedstock/rutile, "cap" = 10, "markup" = 2.1),
				"wolframite" = list("path" = /obj/item/stack/ore/feedstock/wolframite, "cap" = 10, "markup" = 2.1),
				"spodumene" = list("path" = /obj/item/stack/ore/feedstock/spodumene, "cap" = 10, "markup" = 2.1),
				"fluorite" = list("path" = /obj/item/stack/ore/feedstock/fluorite, "cap" = 10, "markup" = 2.0),
				"bauxite" = list("path" = /obj/item/stack/ore/bauxite, "cap" = 20, "markup" = 1.9)
			)
		if (7)
			return list(
				"uranium" = list("path" = /obj/item/stack/ore/uranium, "cap" = 10, "markup" = 2.3),
				"monazite" = list("path" = /obj/item/stack/ore/feedstock/monazite, "cap" = 12, "markup" = 2.2),
				"beryl" = list("path" = /obj/item/stack/ore/feedstock/beryl, "cap" = 12, "markup" = 2.2),
				"aluminium" = list("path" = /obj/item/stack/material/aluminium, "cap" = 20, "markup" = 2.0),
				"rubber" = list("path" = /obj/item/stack/material/rubber, "cap" = 15, "markup" = 1.8)
			)
		if (8)
			return list(
				"gems" = list("path" = /obj/item/stack/ore/gem, "cap" = 8, "markup" = 2.3),
				"monazite" = list("path" = /obj/item/stack/ore/feedstock/monazite, "cap" = 10, "markup" = 2.1),
				"beryl" = list("path" = /obj/item/stack/ore/feedstock/beryl, "cap" = 10, "markup" = 2.1),
				"aluminium" = list("path" = /obj/item/stack/material/aluminium, "cap" = 25, "markup" = 1.9),
				"electronics" = list("path" = /obj/item/stack/material/electronics, "cap" = 8, "markup" = 2.2)
			)
		if (9)
			return list(
				"gems" = list("path" = /obj/item/stack/ore/gem, "cap" = 8, "markup" = 2.3),
				"iridium" = list("path" = /obj/item/stack/iridium, "cap" = 2, "markup" = 2.5, "contract_only" = TRUE),
				"monazite" = list("path" = /obj/item/stack/ore/feedstock/monazite, "cap" = 10, "markup" = 2.0),
				"beryl" = list("path" = /obj/item/stack/ore/feedstock/beryl, "cap" = 10, "markup" = 2.0),
				"aluminium" = list("path" = /obj/item/stack/material/aluminium, "cap" = 25, "markup" = 1.8)
			)
	return list()

/proc/npc_anchor_is_mature(quadrant_key)
	npc_society_ensure_state()
	var/list/info = npc_society_anchor_trust[quadrant_key]
	if (!islist(info))
		return FALSE
	var/age_ds = world.realtime - (isnum(info["founded_at"]) ? info["founded_at"] : world.realtime)
	return age_ds >= (NPC_CARAVAN_MATURE_SEC * 10) && (info["trades"] >= 1 || info["escrow"] > 0)

/proc/npc_caravan_can_visit(turf/T, era = 0, is_high_tier_broker = FALSE)
	if (!T)
		return FALSE
	npc_society_ensure_state()
	if (npc_society_active_caravans >= npc_caravan_cap_for_era(era))
		return FALSE
	if (npc_society_last_caravan_at && world.realtime - npc_society_last_caravan_at < NPC_CARAVAN_GLOBAL_SPACING)
		return FALSE
	var/qkey = npc_society_quadrant_key(T)
	if (!qkey)
		return FALSE
	var/boycott_until = npc_society_boycotts[qkey]
	if (isnum(boycott_until) && world.realtime < boycott_until)
		return FALSE
	var/qcd = npc_society_quadrant_cd[qkey]
	if (isnum(qcd) && world.realtime < qcd)
		return FALSE
	if (is_high_tier_broker && era >= 4 && !npc_anchor_is_mature(qkey))
		return FALSE
	return TRUE

/proc/npc_caravan_record_visit(turf/T, traded = FALSE)
	if (!T)
		return
	npc_society_ensure_state()
	var/qkey = npc_society_quadrant_key(T)
	npc_society_last_caravan_at = world.realtime
	npc_society_quadrant_cd[qkey] = world.realtime + NPC_CARAVAN_QUADRANT_CD
	var/list/info = npc_society_anchor_trust[qkey]
	if (!islist(info))
		info = list("founded_at" = world.realtime, "trades" = 0, "escrow" = 0)
		npc_society_anchor_trust[qkey] = info
	if (traded)
		info["trades"] = (info["trades"] || 0) + 1

/proc/npc_caravan_record_murder(turf/T, duration_ds = NPC_CARAVAN_BOYCOTT_MAX_DS)
	if (!T)
		return
	npc_society_ensure_state()
	var/qkey = npc_society_quadrant_key(T)
	npc_society_boycotts[qkey] = world.realtime + clamp(duration_ds, NPC_CARAVAN_BOYCOTT_MIN_DS, NPC_CARAVAN_BOYCOTT_MAX_DS)

/proc/npc_caravan_mark_stolen(obj/item/I)
	if (!istype(I))
		return
	I.stolen_caravan_until = world.realtime + NPC_CARAVAN_STOLEN_DS

/proc/npc_item_is_stolen(obj/item/I)
	return istype(I) && isnum(I.stolen_caravan_until) && world.realtime < I.stolen_caravan_until

/// Forced breach of a caravan strongbox breaks 50% of fragile loot and flags the rest stolen.
/proc/npc_caravan_breach_strongbox(list/items)
	var/list/survivors = list()
	if (!islist(items))
		return survivors
	for (var/obj/item/I in items)
		if (QDELETED(I))
			continue
		if (prob(50))
			qdel(I)
		else
			npc_caravan_mark_stolen(I)
			survivors += I
	return survivors

// --- Real-life parity identity, Bills of Exchange, Trade Writs & Waystone ---

/proc/npc_human_is_masked(mob/living/human/H)
	if (!istype(H))
		return FALSE
	if (H.wear_mask || (istype(H.head, /obj/item/clothing/head/helmet) && H.head.flags_inv & HIDEFACE))
		return TRUE
	return FALSE

/// Safe visible face identity: calls H.ensure_scholar_life_id() (never reads
/// raw null H.scholar_life_id) and returns "masked stranger" when concealed.
/proc/npc_visible_identity(mob/living/human/H)
	if (!istype(H))
		return "stranger"
	if (npc_human_is_masked(H))
		return "masked stranger"
	return "face:[H.ensure_scholar_life_id()]"

/obj/item/weapon/paper/carrier_bill
	name = "carrier bill of exchange"
	desc = "A caravan payout note redeemable only if the issuing caravan returns safely."
	var/issuing_caravan_id = ""
	var/face_value = 0
	var/voided = FALSE

/obj/item/weapon/paper/trade_writ
	name = "trade writ"
	desc = "A stamped merchant seal granting transferable trading standing."
	var/issuer_clan = "caravan"
	var/trust_bonus = 5

/obj/item/weapon/paper/escort_writ
	name = "escort writ"
	desc = "Authorizes up to two hired watchmen to escort a caravan for 30 minutes."
	var/expires_at = 0
	var/escort_limit = NPC_ESCORT_WRIT_CAP

/obj/structure/trade_waystone
	name = "trade waystone"
	desc = "A carved stone cairn signaling passing peddlers and caravans."
	icon = 'icons/obj/structures.dmi'
	icon_state = "rock"
	density = TRUE
	anchored = TRUE
	flammable = FALSE

/obj/structure/trade_waystone/New()
	..()
	npc_society_register_attractor(src, "waystone")

/obj/structure/trade_waystone/Destroy()
	npc_spatial_unindex_poi(src)
	return ..()

// --- Hired Watchmen Muster Posts (cluster 2/4/6, regional cap 16, >=64t spacing) ---

/proc/npc_muster_cluster_cap(era)
	if (era >= 6)
		return NPC_MUSTER_CLUSTER_E6_9
	if (era >= 3)
		return NPC_MUSTER_CLUSTER_E3_5
	return NPC_MUSTER_CLUSTER_E0_2

/proc/npc_muster_can_place(turf/T)
	if (!T)
		return FALSE
	npc_society_ensure_state()
	if (length(npc_society_muster_posts) >= NPC_MUSTER_REGIONAL_CAP)
		return FALSE
	for (var/obj/structure/muster_post/P in npc_society_muster_posts.Copy())
		if (QDELETED(P))
			npc_society_muster_posts -= P
			continue
		if (P.z == T.z && get_dist(P, T) < NPC_MUSTER_MIN_SPACING)
			return FALSE
	return TRUE

/obj/structure/muster_post
	name = "muster post"
	desc = "A guard post with a pay chest and armory locker for hired watchmen."
	icon = 'icons/obj/structures.dmi'
	icon_state = "signpost"
	density = TRUE
	anchored = TRUE
	var/pay_balance = 0
	var/unpaid_cycles = 0
	var/standard_tag = ""

/obj/structure/muster_post/New()
	..()
	npc_society_ensure_state()
	npc_society_muster_posts |= src
	npc_society_register_attractor(src, "muster_post")

/obj/structure/muster_post/Destroy()
	if (npc_society_muster_posts)
		npc_society_muster_posts -= src
	npc_spatial_unindex_poi(src)
	return ..()

/obj/structure/muster_post/proc/record_pay_cycle(daily_cost)
	if (pay_balance >= daily_cost)
		pay_balance -= daily_cost
		unpaid_cycles = 0
		return TRUE
	unpaid_cycles++
	return FALSE

/obj/structure/muster_post/proc/should_desert()
	return unpaid_cycles >= 2

/// On real-life parity worlds, watchmen recognize physical Muster Standard
/// tabards/uniforms or Escort Writs instead of OOC faction_text/original_job.
/proc/npc_watchman_recognizes_ally(mob/living/simple_animal/watchman, mob/living/human/H)
	if (!istype(H))
		return FALSE
	if (!real_life_parity_world())
		return watchman && H.faction_text == watchman.faction
	for (var/obj/item/I in list(H.w_uniform, H.wear_suit, H.l_hand, H.r_hand))
		if (istype(I, /obj/item/weapon/paper/escort_writ))
			var/obj/item/weapon/paper/escort_writ/W = I
			if (!W.expires_at || world.realtime < W.expires_at)
				return TRUE
		if (I && findtext(lowertext(I.name), "muster tabard"))
			return TRUE
	return FALSE

// --- Contract Laborers, Pilgrims, Raiders & Diurnal/Seasonal Wildlife ---

/proc/npc_labor_floor_for_era(era)
	return max(5, 5 + round(era) * 5)

/proc/npc_labor_order_allowed(pay, era)
	return isnum(pay) && pay >= npc_labor_floor_for_era(era)

/proc/npc_is_excluded_pilgrim(mob/M)
	if (!istype(M, /mob/living/simple_animal))
		return FALSE
	var/mob/living/simple_animal/A = M
	return A.npc_is_pilgrim ? TRUE : FALSE

/proc/npc_pilgrim_group_allowed(day_index)
	if (day_index != npc_society_pilgrims_day)
		npc_society_pilgrims_day = day_index
		npc_society_pilgrims_today = 0
	if (npc_society_pilgrims_today >= NPC_PILGRIM_DAILY_MAX)
		return FALSE
	npc_society_pilgrims_today++
	return TRUE

/proc/npc_raider_can_raid()
	return !npc_society_last_raid_at || (world.realtime - npc_society_last_raid_at >= NPC_RAIDER_REGIONAL_CD)

/proc/npc_raider_should_retreat(alive_count, initial_count)
	if (!isnum(initial_count) || initial_count <= 0)
		return TRUE
	return (alive_count / initial_count) <= NPC_RAIDER_RETREAT_SHARE

/// Pure schedule helper for diurnal, weather-sheltering, and winter-torpor wildlife.
/proc/npc_wildlife_schedule_phase(is_nocturnal, is_night, severe_weather, is_winter, hibernates = FALSE)
	if (severe_weather)
		return "shelter"
	if (is_winter && hibernates)
		return "torpor"
	if (is_nocturnal && !is_night)
		return "rest"
	if (!is_nocturnal && is_night)
		return "rest"
	return "active"

// --- 5-minute cached world rumor digest ---

/proc/npc_get_world_rumor_digest()
	if (npc_society_rumor_digest && world.time < npc_society_rumor_at + NPC_RUMOR_CACHE_DS)
		return npc_society_rumor_digest
	var/era = map ? map.ordinal_age : 0
	var/land_name = (map && length(map.title)) ? "[map.title]" : "the land"
	var/digest = "Trade follows the roads across [land_name]; local crafts stand at era [era]."
	npc_society_rumor_digest = digest
	npc_society_rumor_at = world.time
	return digest

// --- Rollback-safe record["npc_society_v1"] persistence ---

/proc/npc_society_capture_record()
	npc_society_ensure_state()
	return list(
		"version" = 1,
		"last_caravan_at" = num2text(npc_society_last_caravan_at, 20),
		"last_raid_at" = num2text(npc_society_last_raid_at, 20),
		"quadrant_cd" = npc_society_quadrant_cd.Copy(),
		"boycotts" = npc_society_boycotts.Copy(),
		"anchor_trust" = npc_society_anchor_trust.Copy()
	)

/proc/npc_society_restore_record(list/data)
	if (!islist(data) || data["version"] != 1)
		return FALSE
	npc_society_ensure_state()
	if (isnum(data["last_caravan_at"]))
		npc_society_last_caravan_at = data["last_caravan_at"]
	else if (istext(data["last_caravan_at"]))
		npc_society_last_caravan_at = text2num(data["last_caravan_at"]) || 0
	if (isnum(data["last_raid_at"]))
		npc_society_last_raid_at = data["last_raid_at"]
	else if (istext(data["last_raid_at"]))
		npc_society_last_raid_at = text2num(data["last_raid_at"]) || 0
	if (islist(data["quadrant_cd"]))
		npc_society_quadrant_cd = data["quadrant_cd"].Copy()
	if (islist(data["boycotts"]))
		npc_society_boycotts = data["boycotts"].Copy()
	if (islist(data["anchor_trust"]))
		npc_society_anchor_trust = data["anchor_trust"].Copy()
	return TRUE

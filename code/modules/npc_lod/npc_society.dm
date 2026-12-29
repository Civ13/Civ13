// Phase 2 lively persistence NPC society: era-organic physical-attractor
// caravans, anti-arbitrage / anti-heist economy, 6 archetypes (merchants,
// watchmen, laborers, pilgrims, raiders, seasonal wildlife), real-life parity
// face/writ identity, 5m cached rumor digest, and npc_society_v1 persistence.
// All global lists stay null until first use (zero eager global lists).

var/global/list/npc_society_quadrant_cd = null
var/global/list/npc_society_boycotts = null
var/global/list/npc_society_anchor_trust = null
var/global/list/npc_society_muster_posts = null
var/global/list/npc_society_waystones = null
var/global/list/npc_society_live_caravans = null
var/global/list/npc_society_returned_caravans = null
var/global/list/npc_society_voided_caravans = null
var/global/list/npc_society_live_pilgrims = null
var/global/list/npc_society_live_laborers = null
var/global/list/npc_society_live_raiders = null
var/global/npc_society_last_caravan_at = 0
var/global/npc_society_active_caravans = 0
var/global/npc_society_caravan_serial = 0
var/global/npc_society_pilgrims_today = 0
var/global/npc_society_pilgrims_day = -1
var/global/npc_society_last_raid_at = 0
var/global/npc_society_raider_initial = 0
var/global/npc_society_raider_retreating = FALSE
var/global/npc_society_next_tick_at = 0
var/global/npc_society_wildlife_cursor = 1
var/global/npc_society_rumor_digest = null
var/global/npc_society_rumor_at = 0

/obj/item/var/stolen_caravan_until = 0
/mob/living/simple_animal/var/npc_is_pilgrim = FALSE
/mob/living/simple_animal/var/tmp/npc_base_ai_delay = 0

/proc/npc_society_ensure_state()
	if (!npc_society_quadrant_cd)
		npc_society_quadrant_cd = list()
	if (!npc_society_boycotts)
		npc_society_boycotts = list()
	if (!npc_society_anchor_trust)
		npc_society_anchor_trust = list()
	if (!npc_society_muster_posts)
		npc_society_muster_posts = list()
	if (!npc_society_waystones)
		npc_society_waystones = list()
	if (!npc_society_live_caravans)
		npc_society_live_caravans = list()
	if (!npc_society_returned_caravans)
		npc_society_returned_caravans = list()
	if (!npc_society_voided_caravans)
		npc_society_voided_caravans = list()
	if (!npc_society_live_pilgrims)
		npc_society_live_pilgrims = list()
	if (!npc_society_live_laborers)
		npc_society_live_laborers = list()
	if (!npc_society_live_raiders)
		npc_society_live_raiders = list()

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
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y"

/obj/structure/trade_waystone/New()
	..()
	npc_society_ensure_state()
	npc_society_waystones |= src
	npc_society_register_attractor(src, "waystone")

/obj/structure/trade_waystone/after_load()
	. = ..()
	npc_society_ensure_state()
	npc_society_waystones |= src
	npc_society_register_attractor(src, "waystone")

/obj/structure/trade_waystone/Destroy()
	if (npc_society_waystones)
		npc_society_waystones -= src
	npc_spatial_unindex_poi(src)
	return ..()

/obj/structure/trade_waystone/examine(mob/user)
	. = ..()
	var/turf/T = get_turf(src)
	if (!T)
		return
	npc_society_ensure_state()
	var/qkey = npc_society_quadrant_key(T)
	var/boycott_until = npc_society_boycotts[qkey]
	if (isnum(boycott_until) && world.realtime < boycott_until)
		to_chat(user, "<span class='warning'>Caravans avoid this district after a recent killing.</span>")
	else
		var/list/info = npc_society_anchor_trust[qkey]
		var/trades = islist(info) && isnum(info["trades"]) ? info["trades"] : 0
		var/escrow = islist(info) && isnum(info["escrow"]) ? info["escrow"] : 0
		to_chat(user, "<span class='notice'>Recorded caravan trades here: [trades]. Contract escrow: [escrow]. Hand it a trade writ to build standing or coins to fund contract imports.</span>")
	to_chat(user, "<span class='notice'>[npc_get_world_rumor_digest()]</span>")

/obj/structure/trade_waystone/attackby(obj/item/W, mob/living/human/user)
	if (!istype(user) || user.stat != CONSCIOUS || user.restrained() || !within_reach(user, src))
		return ..()
	var/turf/T = get_turf(src)
	if (!T)
		return ..()
	npc_society_ensure_state()
	var/qkey = npc_society_quadrant_key(T)
	var/list/info = npc_society_anchor_trust[qkey]
	if (!islist(info))
		info = list("founded_at" = world.realtime, "trades" = 0, "escrow" = 0)
		npc_society_anchor_trust[qkey] = info
	if (istype(W, /obj/item/weapon/paper/trade_writ))
		var/obj/item/weapon/paper/trade_writ/TW = W
		info["trades"] = (info["trades"] || 0) + max(1, round(TW.trust_bonus))
		to_chat(user, "<span class='notice'>You post the trade writ on \the [src], raising local trading standing to [info["trades"]].</span>")
		qdel(TW)
		return
	if (istype(W, /obj/item/stack/money))
		var/obj/item/stack/money/M = W
		var/worth = max(1, round(M.value * M.amount))
		info["escrow"] = (info["escrow"] || 0) + worth
		to_chat(user, "<span class='notice'>You place [worth] coin value in contract escrow at \the [src].</span>")
		qdel(M)
		return
	return ..()

/// Carves a built stone cairn into a trade waystone using a chisel, hammer, flint, or knife.
/obj/structure/religious/cairn/verb/carve_trade_waystone()
	set category = "Object"
	set name = "Carve Trade Waystone"
	set src in oview(1)

	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS || H.restrained() || !within_reach(H, src))
		return
	if (!map || !map.persistence)
		to_chat(H, "<span class='warning'>Trade waystones only attract caravans on persistent worlds.</span>")
		return
	if (storey_of_own(src) != 0)
		to_chat(H, "<span class='warning'>A trade waystone must stand on open ground.</span>")
		return
	var/obj/item/tool = H.get_active_hand()
	if (!is_tool(tool, TOOL_CHISEL) && !is_tool(tool, TOOL_HAMMER) && !istype(tool, /obj/item/weapon/flint) && !is_tool(tool, TOOL_KNIFE))
		to_chat(H, "<span class='warning'>Hold a chisel, hammer, flint, or knife to carve trade marks into \the [src].</span>")
		return
	to_chat(H, "<span class='notice'>You begin carving caravan marks into \the [src]...</span>")
	if (!do_after(H, 40, src))
		return
	if (QDELETED(src) || QDELETED(H) || H.stat != CONSCIOUS || H.restrained() || !within_reach(H, src) || storey_of_own(src) != 0)
		return
	var/turf/T = get_turf(src)
	if (!T)
		return
	new /obj/structure/trade_waystone(T)
	to_chat(H, "<span class='notice'>You carve \the [src] into a trade waystone.</span>")
	qdel(src)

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
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;pay_balance;unpaid_cycles;standard_tag"
	var/pay_balance = 0
	var/unpaid_cycles = 0
	var/standard_tag = ""
	var/tmp/next_pay_at = 0
	var/tmp/list/watchmen = null

/obj/structure/muster_post/persistence_runtime_var(key)
	return key == "next_pay_at" || key == "watchmen" || ..()

/obj/structure/muster_post/New()
	..()
	npc_society_ensure_state()
	npc_society_muster_posts |= src
	npc_society_register_attractor(src, "muster_post")

/obj/structure/muster_post/after_load()
	. = ..()
	npc_society_ensure_state()
	npc_society_muster_posts |= src
	npc_society_register_attractor(src, "muster_post")

/obj/structure/muster_post/Destroy()
	if (islist(watchmen))
		for (var/mob/living/simple_animal/hostile/human/society_watchman/W in watchmen.Copy())
			if (!QDELETED(W))
				SET_WEAK_ON(W, home_post, null)
				qdel(W)
		watchmen = null
	if (npc_society_muster_posts)
		npc_society_muster_posts -= src
	npc_spatial_unindex_poi(src)
	return ..()

/obj/structure/muster_post/proc/active_watchmen_count()
	if (!islist(watchmen))
		return 0
	for (var/mob/living/simple_animal/hostile/human/society_watchman/W in watchmen.Copy())
		if (QDELETED(W) || W.stat == DEAD)
			watchmen -= W
	return length(watchmen)

/obj/structure/muster_post/examine(mob/user)
	. = ..()
	var/era = map ? map.ordinal_age : 0
	to_chat(user, "<span class='notice'>Pay chest balance: [pay_balance]. Active watchmen: [active_watchmen_count()]/[npc_muster_cluster_cap(era)]. Unpaid cycles: [unpaid_cycles].</span>")
	to_chat(user, "<span class='notice'>Add coins or metal bars to fund watchmen. Use an empty hand to draw a muster tabard, issue an escort writ, or hire a contract laborer.</span>")

/obj/structure/muster_post/attackby(obj/item/W, mob/living/human/user)
	if (!istype(user) || user.stat != CONSCIOUS || user.restrained() || !within_reach(user, src))
		return ..()
	var/deposit = 0
	if (istype(W, /obj/item/stack/money))
		var/obj/item/stack/money/M = W
		deposit = max(1, round(M.value * M.amount))
	else if (istype(W, /obj/item/stack/material/copper) || istype(W, /obj/item/stack/material/bronze) || istype(W, /obj/item/stack/material/iron) || istype(W, /obj/item/stack/material/silver) || istype(W, /obj/item/stack/material/gold))
		var/obj/item/stack/S = W
		deposit = max(1, round(max(1, S.value) * S.amount))
	if (deposit > 0)
		pay_balance += deposit
		unpaid_cycles = 0
		to_chat(user, "<span class='notice'>You add [deposit] pay to \the [src] chest (total: [pay_balance]).</span>")
		qdel(W)
		return
	return ..()

/obj/structure/muster_post/attack_hand(mob/living/human/user)
	if (!istype(user) || user.stat != CONSCIOUS || user.restrained() || !within_reach(user, src))
		return
	var/era = map ? map.ordinal_age : 0
	var/labor_cost = npc_labor_floor_for_era(era)
	var/list/options = list(
		"Draw muster tabard (2 pay)",
		"Issue escort writ (5 pay)",
		"Hire contract laborer ([labor_cost] pay)"
	)
	var/choice = player_input(user, "Choose an order at [src] (pay chest: [pay_balance]):", "Muster Post", options[1], "anything", options, TRUE)
	if (!choice || QDELETED(src) || QDELETED(user) || user.stat != CONSCIOUS || user.restrained() || !within_reach(user, src))
		return
	var/turf/drop_turf = get_turf(user) || get_turf(src)
	if (!drop_turf)
		return
	if (choice == "Draw muster tabard (2 pay)")
		if (pay_balance < 2)
			to_chat(user, "<span class='warning'>The pay chest needs at least 2 pay to issue a muster tabard.</span>")
			return
		pay_balance -= 2
		var/obj/item/clothing/accessory/custom/tabard/T = new(drop_turf)
		T.name = "muster tabard"
		T.desc = "A cloth tabard bearing the local muster standard so hired watchmen recognize allies."
		user.put_in_hands(T)
		to_chat(user, "<span class='notice'>You draw a muster tabard from \the [src].</span>")
	else if (choice == "Issue escort writ (5 pay)")
		if (pay_balance < 5)
			to_chat(user, "<span class='warning'>The pay chest needs at least 5 pay to issue an escort writ.</span>")
			return
		pay_balance -= 5
		var/obj/item/weapon/paper/escort_writ/EW = new(drop_turf)
		EW.expires_at = world.realtime + NPC_ESCORT_WRIT_DS
		user.put_in_hands(EW)
		to_chat(user, "<span class='notice'>You draw an escort writ valid for thirty minutes.</span>")
	else if (findtext(choice, "Hire contract laborer"))
		if (!map || !map.persistence)
			to_chat(user, "<span class='warning'>Contract laborers only work on persistent worlds.</span>")
			return
		if (!npc_labor_order_allowed(pay_balance, era))
			to_chat(user, "<span class='warning'>Hiring a laborer in this era requires at least [labor_cost] pay in the chest.</span>")
			return
		var/turf/spawn_turf = npc_society_open_adjacent(get_turf(src))
		if (!spawn_turf)
			to_chat(user, "<span class='warning'>Clear space beside \the [src] before hiring a laborer.</span>")
			return
		pay_balance -= labor_cost
		npc_society_spawn_laborer(src, spawn_turf)
		to_chat(user, "<span class='notice'>A contract laborer reports for work at \the [src].</span>")

/// Fortifies a wooden signpost into a muster post when spacing and regional caps allow.
/obj/structure/sign/signpost/verb/establish_muster_post()
	set category = "Object"
	set name = "Establish Muster Post"
	set src in oview(1)

	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS || H.restrained() || !within_reach(H, src))
		return
	if (!map || !map.persistence)
		to_chat(H, "<span class='warning'>Muster posts only operate on persistent worlds.</span>")
		return
	if (storey_of_own(src) != 0)
		to_chat(H, "<span class='warning'>A muster post must stand on open ground.</span>")
		return
	var/turf/T = get_turf(src)
	if (!npc_muster_can_place(T))
		to_chat(H, "<span class='warning'>Muster posts must stand at least [NPC_MUSTER_MIN_SPACING] tiles apart, with at most [NPC_MUSTER_REGIONAL_CAP] in the region.</span>")
		return
	var/obj/item/stack/material/wood/wood = H.get_active_hand()
	if (!istype(wood) || wood.amount < 10)
		to_chat(H, "<span class='warning'>Hold at least 10 wood in your active hand to build a muster post here.</span>")
		return
	to_chat(H, "<span class='notice'>You begin fitting a pay chest and weapon rack to \the [src]...</span>")
	if (!do_after(H, 50, src))
		return
	if (QDELETED(src) || QDELETED(H) || H.stat != CONSCIOUS || H.restrained() || !within_reach(H, src) || QDELETED(wood) || wood.loc != H || wood.amount < 10)
		return
	T = get_turf(src)
	if (!T || !npc_muster_can_place(T) || !wood.use(10))
		return
	new /obj/structure/muster_post(T)
	to_chat(H, "<span class='notice'>You establish a muster post.</span>")
	qdel(src)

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
	var/list/checked = list(H.w_uniform, H.wear_suit, H.l_hand, H.r_hand)
	if (istype(H.w_uniform, /obj/item/clothing))
		var/obj/item/clothing/C = H.w_uniform
		if (length(C.accessories))
			checked += C.accessories
	for (var/obj/item/I in checked)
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
	npc_society_ensure_state()
	var/era = map ? map.ordinal_age : 0
	var/land_name = (map && length(map.title)) ? "[map.title]" : "the land"
	var/waystones = length(npc_society_waystones)
	var/funded_posts = 0
	for (var/obj/structure/muster_post/P in npc_society_muster_posts.Copy())
		if (QDELETED(P))
			npc_society_muster_posts -= P
			continue
		if (P.pay_balance > 0 && !P.should_desert())
			funded_posts++
	var/active_boycotts = 0
	for (var/qkey in npc_society_boycotts.Copy())
		var/until = npc_society_boycotts[qkey]
		if (isnum(until) && world.realtime < until)
			active_boycotts++
		else
			npc_society_boycotts -= qkey
	var/list/parts = list("Trade follows the roads across [land_name] in era [era]")
	if (waystones > 0)
		parts += "[waystones] waystone[waystones == 1 ? "" : "s"] guide passing peddlers"
	if (funded_posts > 0)
		parts += "[funded_posts] muster post[funded_posts == 1 ? "" : "s"] keep hired watchmen on patrol"
	if (active_boycotts > 0)
		parts += "merchants shun [active_boycotts] troubled district[active_boycotts == 1 ? "" : "s"]"
	else if (npc_society_last_raid_at && world.realtime - npc_society_last_raid_at < NPC_RAIDER_REGIONAL_CD)
		parts += "travellers report armed raiders along the frontier"
	var/digest = "[jointext(parts, "; ")]."
	npc_society_rumor_digest = digest
	npc_society_rumor_at = world.time
	return digest

// --- Live persistent-world runtime loop & 6 society archetypes ---

/proc/npc_society_open_adjacent(turf/center)
	if (!center)
		return null
	for (var/d in cardinal)
		var/turf/T = get_step(center, d)
		if (npc_lod_turf_walkable(T))
			return T
	return null

/proc/npc_society_find_approach_turf(turf/anchor, min_dist = NPC_CARAVAN_APPROACH_MIN, max_dist = NPC_CARAVAN_APPROACH_MAX)
	if (!anchor)
		return null
	var/turf/fallback = null
	for (var/attempt = 1, attempt <= 20, attempt++)
		var/dx = rand(-max_dist, max_dist)
		var/dy = rand(-max_dist, max_dist)
		var/cheb = max(abs(dx), abs(dy))
		if (cheb < min_dist)
			if (abs(dx) >= abs(dy))
				dx = dx >= 0 ? min_dist : -min_dist
			else
				dy = dy >= 0 ? min_dist : -min_dist
		var/tx = clamp(anchor.x + dx, 2, world.maxx - 1)
		var/ty = clamp(anchor.y + dy, 2, world.maxy - 1)
		var/turf/cand = locate(tx, ty, anchor.z)
		if (!cand || !npc_lod_turf_walkable(cand))
			continue
		var/area/A = get_area(cand)
		if (!A || A.location != AREA_OUTSIDE || A.is_void_area || (locate(/obj/roof) in cand))
			continue
		if (!fallback)
			fallback = cand
		if (!ecology_visible_to_players(cand, 2))
			return cand
	return fallback

/proc/npc_society_active_player_near(turf/T, radius = 36)
	if (!T)
		return null
	for (var/client/C in clients)
		var/mob/living/human/H = C.mob
		if (!istype(H) || H.stat != CONSCIOUS || C.inactivity > 5 MINUTES)
			continue
		var/turf/HT = get_turf(H)
		if (HT && HT.z == T.z && max(abs(HT.x - T.x), abs(HT.y - T.y)) <= radius)
			return H
	return null

/obj/structure/closet/crate/caravan_strongbox
	name = "caravan strongbox"
	desc = "An iron-banded chest carrying a merchant caravan's reserve stock. Forcing it destroys each cargo item or stack half the time and marks the survivors stolen."
	icon_state = "chest"
	icon_opened = "chestopen"
	icon_closed = "chest"
	locked = TRUE
	var/tmp/mob/living/simple_animal/npc_vendor/waystone_caravan/owner_caravan = null

/obj/structure/closet/crate/caravan_strongbox/New()
	..()
	should_save = FALSE

/obj/structure/closet/crate/caravan_strongbox/persistence_runtime_var(key)
	return key == "owner_caravan" || ..()

/obj/structure/closet/crate/caravan_strongbox/open()
	if (locked)
		return FALSE
	return ..()

/obj/structure/closet/crate/caravan_strongbox/attackby(obj/item/W, mob/user)
	if (locked && isliving(user) && (W.force >= 10 || is_tool(W, TOOL_CROWBAR) || is_tool(W, TOOL_HAMMER)))
		var/mob/living/L = user
		to_chat(L, "<span class='warning'>You start forcing open \the [src]...</span>")
		if (!do_after(L, 40, src) || QDELETED(src) || !locked)
			return
		locked = FALSE
		var/list/items = list()
		for (var/obj/item/I in contents)
			items += I
		var/list/survivors = npc_caravan_breach_strongbox(items)
		for (var/obj/item/S in survivors)
			S.forceMove(get_turf(src))
		open()
		visible_message("<span class='danger'>[L] forces open \the [src], destroying part of the cargo!</span>")
		if (owner_caravan && !QDELETED(owner_caravan))
			owner_caravan.on_caravan_attacked(L)
		return
	if (locked)
		to_chat(user, "<span class='warning'>\The [src] is sealed with a heavy caravan clasp; ordinary keys will not open it.</span>")
		return
	return ..()

/mob/living/simple_animal/npc_vendor/waystone_caravan
	name = "caravan merchant"
	desc = "A travelling guild merchant visiting active trade waystones to sell scarce imports and buy local goods."
	icon_state = "pirate_friendly1"
	icon_dead = "pirate_friendly_dead"
	faction = "Caravan Guild"
	maxHealth = 140
	health = 140
	speak_chance = 0
	var/tmp/caravan_id = ""
	var/tmp/turf/waystone_turf = null
	var/tmp/turf/origin_turf = null
	var/tmp/depart_at = 0
	var/tmp/departing = FALSE
	var/tmp/purse_remaining = 0
	var/tmp/list/import_stock = null
	var/tmp/obj/structure/closet/crate/caravan_strongbox/strongbox = null
	var/tmp/mob/living/simple_animal/hostile/human/society_watchman/caravan_guard/escort_guard = null
	should_save = FALSE

/mob/living/simple_animal/npc_vendor/waystone_caravan/New()
	..()
	should_save = FALSE

/mob/living/simple_animal/npc_vendor/waystone_caravan/Destroy()
	if (npc_society_live_caravans)
		npc_society_live_caravans -= src
		npc_society_active_caravans = length(npc_society_live_caravans)
	if (strongbox && !QDELETED(strongbox))
		SET_WEAK_ON(strongbox, owner_caravan, null)
		if (departing)
			qdel(strongbox)
	if (escort_guard && !QDELETED(escort_guard))
		SET_WEAK_ON(escort_guard, guarded_merchant, null)
		if (departing)
			qdel(escort_guard)
	SET_WEAK(strongbox, null)
	SET_WEAK(escort_guard, null)
	import_stock = null
	return ..()

/mob/living/simple_animal/npc_vendor/waystone_caravan/proc/stock_for_era(era, qkey)
	npc_society_ensure_state()
	purse_remaining = npc_caravan_purse_cap(era)
	import_stock = list()
	var/list/info = qkey ? npc_society_anchor_trust[qkey] : null
	var/escrow = islist(info) && isnum(info["escrow"]) ? info["escrow"] : 0
	var/list/table = npc_scarce_imports(era)
	for (var/key in table)
		var/list/row = table[key]
		if (!islist(row))
			continue
		if (row["contract_only"] && escrow <= 0)
			continue
		var/item_path = row["path"]
		if (!ispath(item_path, /obj/item))
			continue
		var/obj/item/proto = item_path
		var/base_val = max(2, initial(proto.value))
		var/unit_price = max(2, round(base_val * (isnum(row["markup"]) ? row["markup"] : 1.8)))
		var/cap = max(1, round(isnum(row["cap"]) ? row["cap"] : 4))
		if (row["contract_only"] && islist(info))
			info["escrow"] = max(0, escrow - unit_price)
			escrow = info["escrow"]
		import_stock[key] = list(
			"name" = initial(proto.name),
			"path" = item_path,
			"left" = cap,
			"price" = unit_price
		)

/mob/living/simple_animal/npc_vendor/waystone_caravan/proc/on_caravan_attacked(mob/living/attacker)
	if (!istype(attacker))
		return
	if (escort_guard && !QDELETED(escort_guard) && escort_guard.stat == CONSCIOUS)
		SET_WEAK_ON(escort_guard, provoked_attacker, attacker)
		escort_guard.npc_set_combat_target(attacker)
		escort_guard.stance = HOSTILE_STANCE_ATTACK

/mob/living/simple_animal/npc_vendor/waystone_caravan/respond_to_attack(mob/living/user)
	..()
	on_caravan_attacked(user)

/mob/living/simple_animal/npc_vendor/waystone_caravan/death()
	var/turf/T = waystone_turf || get_turf(src)
	if (T)
		npc_caravan_record_murder(T)
	if (length(caravan_id))
		npc_society_ensure_state()
		npc_society_voided_caravans[caravan_id] = TRUE
	if (strongbox && !QDELETED(strongbox))
		for (var/obj/item/I in strongbox.contents)
			npc_caravan_mark_stolen(I)
	..()

/mob/living/simple_animal/npc_vendor/waystone_caravan/shop_refusal(mob/living/human/H)
	if (!istype(H))
		return "Come back when you are ready to trade."
	if (nomad_rep_score_for(H) <= NOMAD_REP_WANTED)
		return "Our guild does not deal with known caravan raiders."
	return null

/mob/living/simple_animal/npc_vendor/waystone_caravan/shop_greeting(mob/living/human/H)
	say(npc_get_world_rumor_digest())

/mob/living/simple_animal/npc_vendor/waystone_caravan/shop_sections(mob/living/human/H)
	var/list/rows = list(panel_row("Caravan purse", "[purse_remaining] coin capacity remaining"))
	if (islist(import_stock))
		for (var/key in import_stock)
			var/list/entry = import_stock[key]
			if (!islist(entry) || entry["left"] <= 0)
				continue
			rows += list(panel_row(
				"[entry["name"]] ([entry["left"]] left)",
				"[entry["price"]] coins",
				buttons = list(panel_button("Buy 1", "buy_import", key))
			))
	rows += list(panel_row("Sell goods or redeem bills", "Hand trade stacks or a returned carrier bill directly to the merchant."))
	return list(panel_section("Scarce Imports", rows = rows))

/mob/living/simple_animal/npc_vendor/waystone_caravan/ui_actions(ui_key)
	return list("buy_import")

/mob/living/simple_animal/npc_vendor/waystone_caravan/shop_act(mob/living/human/H, list/href_list)
	var/buy_key = href_list["buy_import"]
	if (!buy_key || !islist(import_stock) || !islist(import_stock[buy_key]))
		return
	var/list/entry = import_stock[buy_key]
	var/price = entry["price"]
	if (entry["left"] <= 0)
		to_chat(H, "<span class='warning'>That import is sold out.</span>")
		return
	var/obj/item/stack/money/held = held_money(H)
	var/avail = held ? round(held.value * held.amount) : 0
	if (!held || avail < price)
		to_chat(H, "<span class='warning'>Hold at least [price] coin value in hand to buy [entry["name"]].</span>")
		return
	var/take_coins = max(1, round(price / max(0.01, held.value)))
	if (!held.use(take_coins))
		return
	entry["left"] = max(0, entry["left"] - 1)
	var/ipath = entry["path"]
	var/turf/drop_turf = get_turf(H) || get_turf(src)
	var/obj/item/bought = ispath(ipath, /obj/item/stack) ? new ipath(drop_turf, 1) : new ipath(drop_turf)
	H.put_in_hands(bought)
	if (waystone_turf)
		npc_caravan_record_visit(waystone_turf, TRUE)
	if (price >= 20)
		var/obj/item/weapon/paper/trade_writ/TW = new(drop_turf)
		TW.issuer_clan = caravan_id
		H.put_in_hands(TW)
	to_chat(H, "<span class='notice'>You buy [bought.name] for [price] coins.</span>")
	ui_interact(H)

/mob/living/simple_animal/npc_vendor/waystone_caravan/attackby(obj/item/W, mob/living/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.a_intent == I_HARM || H.a_intent == I_DISARM || H.stat != CONSCIOUS || !within_reach(H, src))
		return ..()
	if (npc_item_is_stolen(W))
		to_chat(H, "<span class='warning'>The merchant refuses goods bearing a stolen caravan mark.</span>")
		return
	if (istype(W, /obj/item/weapon/paper/carrier_bill))
		var/obj/item/weapon/paper/carrier_bill/CB = W
		npc_society_ensure_state()
		if (CB.voided || npc_society_voided_caravans[CB.issuing_caravan_id])
			CB.voided = TRUE
			to_chat(H, "<span class='warning'>That carrier bill is void because its issuing caravan never returned.</span>")
			return
		if (!npc_society_returned_caravans[CB.issuing_caravan_id])
			to_chat(H, "<span class='warning'>That carrier bill matures once caravan [CB.issuing_caravan_id] completes its return journey.</span>")
			return
		var/payout = max(1, round(CB.face_value))
		var/turf/drop_turf = get_turf(H) || get_turf(src)
		var/obj/item/stack/money/coins = new(drop_turf)
		coins.amount = payout
		H.put_in_hands(coins)
		to_chat(H, "<span class='notice'>You redeem the carrier bill for [payout] coins.</span>")
		qdel(CB)
		return
	if (istype(W, /obj/item/stack/money))
		show_shop(H)
		return
	var/raw_worth = nomad_raid_worth(W, TRUE)
	var/offer = npc_caravan_buy_price(raw_worth)
	if (offer <= 0)
		return ..()
	var/turf/drop_turf = get_turf(H) || get_turf(src)
	var/cash_paid = min(purse_remaining, offer)
	var/bill_owed = offer - cash_paid
	if (cash_paid <= 0 && (map ? map.ordinal_age : 0) <= 0)
		to_chat(H, "<span class='warning'>Early peddlers carry no coin purse to buy bulk goods; buy their imports instead.</span>")
		return
	H.drop_from_inventory(W)
	qdel(W)
	purse_remaining = max(0, purse_remaining - cash_paid)
	if (cash_paid > 0)
		var/obj/item/stack/money/coins = new(drop_turf)
		coins.amount = cash_paid
		H.put_in_hands(coins)
	if (bill_owed > 0)
		var/obj/item/weapon/paper/carrier_bill/CB = new(drop_turf)
		CB.issuing_caravan_id = caravan_id
		CB.face_value = bill_owed
		H.put_in_hands(CB)
		to_chat(H, "<span class='notice'>The merchant pays [cash_paid] coins and issues a carrier bill for [bill_owed] coins.</span>")
	else
		to_chat(H, "<span class='notice'>The merchant buys your goods for [cash_paid] coins.</span>")
	if (waystone_turf)
		npc_caravan_record_visit(waystone_turf, TRUE)

/mob/living/simple_animal/npc_vendor/waystone_caravan/proc/tick_caravan()
	if (QDELETED(src) || stat == DEAD)
		return
	if (!departing && world.time >= depart_at)
		departing = TRUE
		say("Time to pack the mules and head back down the road.")
	var/turf/goal = departing ? origin_turf : waystone_turf
	if (goal && get_dist(src, goal) > 2)
		step_towards(src, goal)
		if (strongbox && !QDELETED(strongbox) && isturf(loc))
			var/turf/behind = npc_society_open_adjacent(get_turf(src))
			if (behind && get_dist(strongbox, src) > 2)
				strongbox.forceMove(behind)
	if (escort_guard && !QDELETED(escort_guard) && escort_guard.stat == CONSCIOUS && !escort_guard.target_mob && get_dist(escort_guard, src) > 2)
		escort_guard.do_movement(get_turf(src))
	if (departing && (!goal || get_dist(src, goal) <= 2 || world.time >= depart_at + 1800))
		if (length(caravan_id))
			npc_society_ensure_state()
			npc_society_returned_caravans[caravan_id] = TRUE
		qdel(src)

// --- Muster Post Watchmen & Caravan Escort Guards ---

/mob/living/simple_animal/hostile/human/society_watchman
	name = "hired watchman"
	desc = "A hired guard patrolling under a muster post standard; melee reaches 16 to 24 from the Iron Age, firearms from the Industrial Age, and watchmen attack raiders, predators and non-allies carrying stolen caravan cargo."
	icon_state = "guard1"
	icon_dead = "guard1_dead"
	faction = "Muster Watch"
	behaviour = "defends"
	use_generated_appearance = FALSE
	role = "guard"
	maxHealth = 120
	health = 120
	melee_damage_lower = 12
	melee_damage_upper = 20
	attacktext = "strikes"
	starves = FALSE
	speak_chance = 0
	should_save = FALSE
	var/tmp/obj/structure/muster_post/home_post = null
	var/tmp/mob/living/provoked_attacker = null

/mob/living/simple_animal/hostile/human/society_watchman/New()
	..()
	should_save = FALSE

/mob/living/simple_animal/hostile/human/society_watchman/Destroy()
	if (home_post && islist(home_post.watchmen))
		home_post.watchmen -= src
	SET_WEAK(home_post, null)
	SET_WEAK(provoked_attacker, null)
	return ..()

/mob/living/simple_animal/hostile/human/society_watchman/proc/arm_for_era(era)
	if (era >= 6)
		ranged = TRUE
		projectiletype = /obj/item/projectile/bullet/pistol/a32
		gun = new /obj/item/weapon/gun/projectile/revolver/coltpolicepositive/standardized(src)
		gun.should_save = FALSE
		attacktext = "pistol-whips"
	else if (era >= 2)
		melee_damage_lower = 16
		melee_damage_upper = 24
		attacktext = "slashes"
	else
		melee_damage_lower = 12
		melee_damage_upper = 18
		attacktext = "jabs"

/mob/living/simple_animal/hostile/human/society_watchman/FindTarget(list/precomputed_targets = null)
	if (provoked_attacker && !QDELETED(provoked_attacker) && provoked_attacker.stat == CONSCIOUS && get_dist(src, provoked_attacker) <= aggro_vision_range)
		if (!ishuman(provoked_attacker) || !npc_watchman_recognizes_ally(src, provoked_attacker))
			return provoked_attacker
	var/list/candidates = islist(precomputed_targets) ? precomputed_targets : ListTargets(aggro_vision_range)
	for (var/atom/A in candidates)
		if (!isliving(A) || A == src || !SA_attackable(A))
			continue
		var/mob/living/L = A
		if (L.stat != CONSCIOUS || storey_of(L) != storey_of(src))
			continue
		if (ishuman(L))
			var/mob/living/human/H = L
			if (npc_watchman_recognizes_ally(src, H))
				continue
			var/obj/item/active = H.get_active_hand()
			var/obj/item/inactive = H.get_inactive_hand()
			if (npc_item_is_stolen(active) || npc_item_is_stolen(inactive))
				return H
			continue
		if (istype(L, /mob/living/simple_animal/hostile/human/society_raider))
			return L
		if (istype(L, /mob/living/simple_animal/hostile/human/nomad_raider))
			var/mob/living/simple_animal/hostile/human/nomad_raider/NR = L
			if (NR.party && NR.party.hostile)
				return L
			continue
		if (istype(L, /mob/living/simple_animal/hostile) && !istype(L, /mob/living/simple_animal/hostile/human/society_watchman))
			return L
	return null

/mob/living/simple_animal/hostile/human/society_watchman/proc/tick_watchman()
	if (QDELETED(src) || stat != CONSCIOUS || target_mob)
		return
	var/mob/living/threat = FindTarget()
	if (threat)
		npc_set_combat_target(threat)
		stance = HOSTILE_STANCE_ATTACK
		return
	// Escort a nearby bearer carrying an active escort writ (up to NPC_ESCORT_WRIT_CAP watchmen).
	for (var/mob/living/human/H in range(10, src))
		if (H.stat != CONSCIOUS || !npc_watchman_has_valid_writ(H))
			continue
		var/escorts = 0
		for (var/mob/living/simple_animal/hostile/human/society_watchman/other in range(6, H))
			if (other != src && other.following_mob == H)
				escorts++
		if (escorts < NPC_ESCORT_WRIT_CAP)
			npc_set_following(H)
			if (get_dist(src, H) > 2)
				step_towards(src, H)
			return
	npc_set_following(null)
	if (home_post && !QDELETED(home_post))
		if (get_dist(src, home_post) > 6)
			step_towards(src, home_post)
		else if (prob(35))
			var/list/dirs = get_valid_move_dirs()
			if (length(dirs))
				Move(get_step(src, pick(dirs)))

/proc/npc_watchman_has_valid_writ(mob/living/human/H)
	if (!istype(H))
		return FALSE
	for (var/obj/item/weapon/paper/escort_writ/W in list(H.l_hand, H.r_hand, H.wear_suit, H.w_uniform))
		if (!W.expires_at || world.realtime < W.expires_at)
			return TRUE
	return FALSE

/mob/living/simple_animal/hostile/human/society_watchman/caravan_guard
	name = "caravan guard"
	desc = "An armed escort guarding a waystone merchant caravan; melee reaches 16 to 24 from the Iron Age, firearms from the Industrial Age, and guards fight attackers and non-allies carrying stolen caravan cargo."
	faction = "Caravan Guild"
	should_save = FALSE
	var/tmp/mob/living/simple_animal/npc_vendor/waystone_caravan/guarded_merchant = null

/mob/living/simple_animal/hostile/human/society_watchman/caravan_guard/death()
	if (guarded_merchant && !QDELETED(guarded_merchant))
		var/turf/T = guarded_merchant.waystone_turf || get_turf(src)
		if (T)
			npc_caravan_record_murder(T)
	..()

// --- Contract Laborers, Peaceful Shrine Pilgrims & Frontier Raiders ---

/mob/living/simple_animal/society_laborer
	name = "contract laborer"
	desc = "A hired contract laborer stationed at a funded muster post to clear brush and gather loose timber and stone."
	icon = 'icons/mob/npcs.dmi'
	icon_state = "pirate_friendly1"
	icon_dead = "pirate_friendly_dead"
	faction = "Civilization"
	maxHealth = 90
	health = 90
	wander = FALSE
	starves = FALSE
	speak_chance = 0
	should_save = FALSE
	var/tmp/obj/structure/muster_post/employer_post = null
	var/tmp/shift_until = 0

/mob/living/simple_animal/society_laborer/New()
	..()
	should_save = FALSE

/mob/living/simple_animal/society_laborer/can_fold_to_tier0()
	return FALSE

/mob/living/simple_animal/society_laborer/Destroy()
	if (npc_society_live_laborers)
		npc_society_live_laborers -= src
	SET_WEAK(employer_post, null)
	return ..()

/mob/living/simple_animal/society_laborer/proc/tick_laborer()
	if (QDELETED(src) || stat != CONSCIOUS)
		return
	if (world.time >= shift_until || !employer_post || QDELETED(employer_post))
		qdel(src)
		return
	var/turf/post_turf = get_turf(employer_post)
	if (!post_turf)
		return
	for (var/obj/item/stack/material/S in range(10, post_turf))
		if (!isturf(S.loc) || get_dist(S, post_turf) <= 1 || storey_of_own(S) != 0)
			continue
		if (!istype(S, /obj/item/stack/material/wood) && !istype(S, /obj/item/stack/material/stone))
			continue
		if (get_dist(src, S) > 1)
			step_towards(src, S)
		else
			S.forceMove(post_turf)
		return
	for (var/obj/structure/wild/smallbush/B in range(10, post_turf))
		if (get_dist(src, B) > 1)
			step_towards(src, B)
		else
			qdel(B)
		return
	if (get_dist(src, post_turf) > 3)
		step_towards(src, post_turf)

/proc/npc_society_spawn_laborer(obj/structure/muster_post/post, turf/spawn_turf)
	if (!post || !spawn_turf)
		return null
	npc_society_ensure_state()
	var/mob/living/simple_animal/society_laborer/L = new(spawn_turf)
	SET_WEAK_ON(L, employer_post, post)
	L.shift_until = world.time + NPC_LABORER_SHIFT_DS
	npc_society_live_laborers += L
	return L

/mob/living/simple_animal/society_pilgrim
	name = "travelling pilgrim"
	desc = "A peaceful road traveller who visits ground-level shrines to bow and share regional news."
	icon = 'icons/mob/npcs.dmi'
	icon_state = "pirate_friendly1"
	icon_dead = "pirate_friendly_dead"
	faction = "Pilgrims"
	maxHealth = 80
	health = 80
	wander = FALSE
	starves = FALSE
	speak_chance = 0
	should_save = FALSE
	npc_is_pilgrim = TRUE
	var/tmp/obj/structure/altar/target_shrine = null
	var/tmp/turf/origin_turf = null
	var/tmp/depart_at = 0
	var/tmp/offered = FALSE

/mob/living/simple_animal/society_pilgrim/New()
	..()
	should_save = FALSE
	npc_is_pilgrim = TRUE

/mob/living/simple_animal/society_pilgrim/can_fold_to_tier0()
	return FALSE

/mob/living/simple_animal/society_pilgrim/Destroy()
	if (npc_society_live_pilgrims)
		npc_society_live_pilgrims -= src
	SET_WEAK(target_shrine, null)
	origin_turf = null
	return ..()

/mob/living/simple_animal/society_pilgrim/examine(mob/user)
	. = ..()
	if (stat == CONSCIOUS)
		to_chat(user, "<span class='notice'>The pilgrim shares road news: \"[npc_get_world_rumor_digest()]\"</span>")

/mob/living/simple_animal/society_pilgrim/proc/tick_pilgrim()
	if (QDELETED(src) || stat != CONSCIOUS)
		return
	var/leaving = world.time >= depart_at || !target_shrine || QDELETED(target_shrine)
	if (!leaving)
		if (get_dist(src, target_shrine) > 1)
			step_towards(src, target_shrine)
			return
		if (!offered)
			offered = TRUE
			set_dir(get_dir(src, target_shrine))
			custom_emote(1, "bows quietly before \the [target_shrine].")
			var/turf/shrine_turf = get_turf(target_shrine)
			if (shrine_turf && (map ? map.ordinal_age : 0) >= 1)
				var/obj/item/stack/money/offering = new(shrine_turf)
				offering.amount = 1
		return
	if (!origin_turf || get_dist(src, origin_turf) <= 2 || world.time >= depart_at + 1200)
		qdel(src)
		return
	step_towards(src, origin_turf)

/mob/living/simple_animal/hostile/human/society_raider
	name = "frontier raider"
	desc = "An armed outlaw scouting frontier roads for unguarded camps; attacks deal 14 to 22 damage from the Iron Age onward."
	icon_state = "bandit2"
	icon_dead = "bandit2_dead"
	faction = "Frontier Raiders"
	behaviour = "hostile"
	use_generated_appearance = FALSE
	maxHealth = 95
	health = 95
	melee_damage_lower = 11
	melee_damage_upper = 18
	attacktext = "strikes"
	starves = FALSE
	speak_chance = 0
	should_save = FALSE
	var/tmp/turf/retreat_turf = null
	var/tmp/leave_at = 0
	var/tmp/retreating = FALSE

/mob/living/simple_animal/hostile/human/society_raider/New()
	..()
	should_save = FALSE

/mob/living/simple_animal/hostile/human/society_raider/FindTarget(list/precomputed_targets = null)
	if (retreating || npc_society_raider_retreating || (leave_at && world.time >= leave_at))
		return null
	return ..()

/mob/living/simple_animal/hostile/human/society_raider/Destroy()
	if (npc_society_live_raiders)
		npc_society_live_raiders -= src
	retreat_turf = null
	return ..()

// --- Scheduler entry point driven by /process/npc_lod ---

/proc/npc_society_tick()
	if (world.time < npc_society_next_tick_at || npc_lod_transitions_blocked())
		return
	npc_society_next_tick_at = world.time + NPC_SOCIETY_TICK_DS
	if (!ticker || ticker.current_state != GAME_STATE_PLAYING || !map || !map.persistence)
		return
	if (!length(clients))
		return
	npc_society_ensure_state()
	var/era = map.ordinal_age
	npc_society_tick_caravans(era)
	npc_society_tick_muster_posts(era)
	npc_society_tick_laborers()
	npc_society_tick_pilgrims()
	npc_society_tick_raiders(era)
	npc_society_tick_wildlife()

/proc/npc_society_tick_caravans(era)
	for (var/mob/living/simple_animal/npc_vendor/waystone_caravan/C in npc_society_live_caravans.Copy())
		if (QDELETED(C) || C.stat == DEAD)
			npc_society_live_caravans -= C
			continue
		C.tick_caravan()
	npc_society_active_caravans = length(npc_society_live_caravans)
	if (npc_society_active_caravans >= npc_caravan_cap_for_era(era))
		return
	for (var/obj/structure/trade_waystone/W in npc_society_waystones.Copy())
		if (QDELETED(W))
			npc_society_waystones -= W
			continue
		var/turf/WT = get_turf(W)
		if (!WT || !npc_society_active_player_near(WT, 40) || !npc_caravan_can_visit(WT, era))
			continue
		var/turf/approach = npc_society_find_approach_turf(WT)
		if (!approach)
			continue
		var/mob/living/simple_animal/npc_vendor/waystone_caravan/M = new(approach)
		npc_society_caravan_serial++
		M.caravan_id = "caravan-[npc_society_caravan_serial]"
		M.waystone_turf = WT
		M.origin_turf = approach
		M.depart_at = world.time + NPC_CARAVAN_STAY_DS
		M.stock_for_era(era, npc_society_quadrant_key(WT))
		var/sb_cap = npc_caravan_strongbox_cap(era)
		if (sb_cap > 0)
			var/turf/box_turf = npc_society_open_adjacent(approach) || approach
			var/obj/structure/closet/crate/caravan_strongbox/SB = new(box_turf)
			SET_WEAK_ON(SB, owner_caravan, M)
			SET_WEAK_ON(M, strongbox, SB)
			var/list/table = npc_scarce_imports(era)
			for (var/k in table)
				var/list/row = table[k]
				if (!islist(row) || row["contract_only"])
					continue
				var/ipath = row["path"]
				if (ispath(ipath, /obj/item/stack))
					new ipath(SB, min(4, max(1, round(row["cap"] / 2))))
				break
		var/turf/guard_turf = npc_society_open_adjacent(approach) || approach
		var/mob/living/simple_animal/hostile/human/society_watchman/caravan_guard/G = new(guard_turf)
		SET_WEAK_ON(G, guarded_merchant, M)
		G.arm_for_era(era)
		SET_WEAK_ON(M, escort_guard, G)
		npc_society_live_caravans += M
		npc_society_active_caravans = length(npc_society_live_caravans)
		npc_caravan_record_visit(WT, FALSE)
		break

/proc/npc_society_tick_muster_posts(era)
	var/cap = npc_muster_cluster_cap(era)
	for (var/obj/structure/muster_post/P in npc_society_muster_posts.Copy())
		if (QDELETED(P))
			npc_society_muster_posts -= P
			continue
		var/turf/PT = get_turf(P)
		if (!PT)
			continue
		if (!P.next_pay_at)
			P.next_pay_at = world.time + NPC_MUSTER_PAY_CYCLE_DS
		var/active = P.active_watchmen_count()
		if (world.time >= P.next_pay_at)
			P.next_pay_at = world.time + NPC_MUSTER_PAY_CYCLE_DS
			if (active > 0)
				P.record_pay_cycle(active * 2)
			if (P.should_desert() && islist(P.watchmen))
				for (var/mob/living/simple_animal/hostile/human/society_watchman/W in P.watchmen.Copy())
					if (!QDELETED(W))
						qdel(W)
				P.watchmen = null
				continue
		if (islist(P.watchmen))
			for (var/mob/living/simple_animal/hostile/human/society_watchman/W in P.watchmen.Copy())
				if (QDELETED(W) || W.stat == DEAD)
					P.watchmen -= W
				else
					W.tick_watchman()
		if (P.pay_balance > 0 && !P.should_desert() && P.active_watchmen_count() < cap && npc_society_active_player_near(PT, 48))
			var/turf/spawn_turf = npc_society_open_adjacent(PT)
			if (spawn_turf)
				if (!P.watchmen)
					P.watchmen = list()
				var/mob/living/simple_animal/hostile/human/society_watchman/W = new(spawn_turf)
				SET_WEAK_ON(W, home_post, P)
				W.arm_for_era(era)
				P.watchmen += W

/proc/npc_society_tick_laborers()
	for (var/mob/living/simple_animal/society_laborer/L in npc_society_live_laborers.Copy())
		if (QDELETED(L) || L.stat == DEAD)
			npc_society_live_laborers -= L
			continue
		L.tick_laborer()

/proc/npc_society_tick_pilgrims()
	for (var/mob/living/simple_animal/society_pilgrim/P in npc_society_live_pilgrims.Copy())
		if (QDELETED(P) || P.stat == DEAD)
			npc_society_live_pilgrims -= P
			continue
		P.tick_pilgrim()
	if (length(npc_society_live_pilgrims) >= 2)
		return
	var/day_index = round(world.realtime / 864000)
	for (var/client/C in clients)
		var/mob/living/human/H = C.mob
		if (!istype(H) || H.stat != CONSCIOUS || C.inactivity > 5 MINUTES)
			continue
		var/obj/structure/altar/shrine = locate(/obj/structure/altar) in range(18, H)
		if (!shrine || QDELETED(shrine) || storey_of_own(shrine) != 0)
			continue
		var/turf/ST = get_turf(shrine)
		var/turf/approach = ST ? npc_society_find_approach_turf(ST, 14, 22) : null
		if (!approach || !npc_pilgrim_group_allowed(day_index))
			return
		var/mob/living/simple_animal/society_pilgrim/pilgrim = new(approach)
		SET_WEAK_ON(pilgrim, target_shrine, shrine)
		pilgrim.origin_turf = approach
		pilgrim.depart_at = world.time + NPC_PILGRIM_STAY_DS
		npc_society_live_pilgrims += pilgrim
		return

/proc/npc_society_tick_raiders(era)
	for (var/mob/living/simple_animal/hostile/human/society_raider/R in npc_society_live_raiders.Copy())
		if (QDELETED(R) || R.stat == DEAD)
			npc_society_live_raiders -= R
			continue
		if (world.time >= R.leave_at)
			npc_society_raider_retreating = TRUE
	var/alive_count = length(npc_society_live_raiders)
	if (alive_count > 0)
		if (npc_society_raider_retreating || npc_raider_should_retreat(alive_count, npc_society_raider_initial))
			npc_society_raider_retreating = TRUE
			for (var/mob/living/simple_animal/hostile/human/society_raider/R in npc_society_live_raiders.Copy())
				R.retreating = TRUE
				R.npc_set_combat_target(null)
				R.stance = HOSTILE_STANCE_IDLE
				if (!R.retreat_turf || get_dist(R, R.retreat_turf) <= 2)
					qdel(R)
				else
					step_towards(R, R.retreat_turf)
		return
	npc_society_raider_retreating = FALSE
	if (nomad_raid || !npc_raider_can_raid())
		return
	var/list/cands = nomad_raid_candidates(2)
	if (!length(cands))
		return
	var/list/picked = nomad_raid_pick(cands)
	var/turf/target_turf = islist(picked) ? picked["turf"] : null
	var/turf/approach = target_turf ? npc_society_find_approach_turf(target_turf, 22, 30) : null
	if (!approach)
		return
	npc_society_last_raid_at = world.realtime
	npc_society_raider_initial = era >= 3 ? 3 : 2
	for (var/i = 1, i <= npc_society_raider_initial, i++)
		var/turf/spawn_turf = i == 1 ? approach : (npc_society_open_adjacent(approach) || approach)
		var/mob/living/simple_animal/hostile/human/society_raider/R = new(spawn_turf)
		R.retreat_turf = approach
		R.leave_at = world.time + NPC_RAIDER_STAY_DS
		if (era >= 2)
			R.melee_damage_lower = 14
			R.melee_damage_upper = 22
		R.do_movement(target_turf)
		npc_society_live_raiders += R

/proc/npc_society_tick_wildlife()
	var/total_cells = npc_mob_spatial_cells ? length(npc_mob_spatial_cells) : 0
	if (!total_cells)
		return
	if (npc_society_wildlife_cursor < 1 || npc_society_wildlife_cursor > total_cells)
		npc_society_wildlife_cursor = 1
	var/start_idx = npc_society_wildlife_cursor
	var/is_night = (time_of_day == "Night" || time_of_day == "Dark Night")
	var/is_winter = (season == SEASON_WINTER)
	var/checked = 0
	for (var/offset = 0, offset < total_cells, offset++)
		var/idx = ((start_idx - 1 + offset) % total_cells) + 1
		var/cell_key = npc_mob_spatial_cells[idx]
		var/list/bucket = npc_mob_spatial_cells[cell_key]
		if (!bucket)
			continue
		for (var/mob/living/simple_animal/A in bucket)
			if (++checked > 48)
				npc_society_wildlife_cursor = (idx % total_cells) + 1
				return
			if (!istype(A) || QDELETED(A) || A.stat != CONSCIOUS || A.client || A.npc_lod_tier != NPC_LOD_TIER2)
				continue
			if (A.domesticable || livestock_kind(A) || istype(A, /mob/living/simple_animal/hostile/human) || istype(A, /mob/living/simple_animal/npc_vendor) || A.npc_is_pilgrim)
				continue
			if (!A.npc_base_ai_delay)
				A.npc_base_ai_delay = max(1, initial(A.ai_tick_delay_max))
			if (A.stance == HOSTILE_STANCE_ATTACK || A.target_mob)
				A.ai_tick_delay_max = A.npc_base_ai_delay
				continue
			var/nocturnal = istype(A, /mob/living/simple_animal/hostile/wolf) || istype(A, /mob/living/simple_animal/hostile/fox)
			var/hibernates = istype(A, /mob/living/simple_animal/hostile/bear) || istype(A, /mob/living/simple_animal/hostile/poison/snake) || istype(A, /mob/living/simple_animal/frog)
			var/severe = (weather_at(A) == WEATHER_EXTREME || weather_hail_about)
			var/phase = npc_wildlife_schedule_phase(nocturnal, is_night, severe, is_winter, hibernates)
			switch (phase)
				if ("torpor")
					A.ai_tick_delay_max = max(8, A.npc_base_ai_delay * 4)
				if ("rest", "shelter")
					A.ai_tick_delay_max = max(5, A.npc_base_ai_delay * 2)
				else
					A.ai_tick_delay_max = A.npc_base_ai_delay
	npc_society_wildlife_cursor = 1

// --- Rollback-safe record["npc_society_v1"] persistence ---

/proc/npc_society_capture_record()
	npc_society_ensure_state()
	return list(
		"version" = 1,
		"caravan_serial" = npc_society_caravan_serial,
		"last_caravan_at" = num2text(npc_society_last_caravan_at, 20),
		"last_raid_at" = num2text(npc_society_last_raid_at, 20),
		"quadrant_cd" = npc_society_quadrant_cd.Copy(),
		"boycotts" = npc_society_boycotts.Copy(),
		"anchor_trust" = npc_society_anchor_trust.Copy(),
		"returned_caravans" = npc_society_returned_caravans.Copy(),
		"voided_caravans" = npc_society_voided_caravans.Copy()
	)

/proc/npc_society_restore_record(list/data)
	if (!islist(data) || data["version"] != 1)
		return FALSE
	npc_society_ensure_state()
	if (isnum(data["caravan_serial"]))
		npc_society_caravan_serial = max(npc_society_caravan_serial, round(data["caravan_serial"]))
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
	if (islist(data["returned_caravans"]))
		npc_society_returned_caravans = data["returned_caravans"].Copy()
	if (islist(data["voided_caravans"]))
		npc_society_voided_caravans = data["voided_caravans"].Copy()
	return TRUE

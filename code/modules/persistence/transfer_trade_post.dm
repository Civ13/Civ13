// Trade post: ships allowlisted goods to a peer region through the transfer
// agent (transfer_bridge.dm) and holds goods that arrive for players.
// Admin-placed only and inert while the bridge is off.
//
// Goods travel as amounts of a fixed kind, never as the original object, so a
// stack's other fields cannot cross regions. What arrives waits in the post
// under the recipient's key; collecting it is an ordinary world change.

#define TRADE_POST_MAX_AMOUNT 2000

var/global/list/transfer_trade_goods = transfer_trade_goods_table()
/proc/transfer_trade_goods_table()
	return list(
	"wood" = /obj/item/stack/material/wood,
	"stone" = /obj/item/stack/material/stone,
	"clay" = /obj/item/stack/material/clay,
	"rope" = /obj/item/stack/material/rope,
	"cloth" = /obj/item/stack/material/cloth,
	"leather" = /obj/item/stack/material/leather,
	"copper" = /obj/item/stack/material/copper,
	"tin" = /obj/item/stack/material/tin,
	"bronze" = /obj/item/stack/material/bronze,
	"zinc" = /obj/item/stack/material/zinc,
	"brass" = /obj/item/stack/material/brass,
	"iron" = /obj/item/stack/material/iron,
	"steel" = /obj/item/stack/material/steel,
	"silver" = /obj/item/stack/material/silver,
	"gold" = /obj/item/stack/material/gold,
	"silk" = /obj/item/stack/material/silk,
	"rubber" = /obj/item/stack/material/rubber,
	"aluminium" = /obj/item/stack/material/aluminium,
	"electronics" = /obj/item/stack/material/electronics,
	"bauxite" = /obj/item/stack/ore/bauxite,
	"uranium" = /obj/item/stack/ore/uranium,
	"gems" = /obj/item/stack/ore/gem,
	"nickel" = /obj/item/stack/ore/nickel,
	"cobalt" = /obj/item/stack/ore/cobalt,
	"chromite" = /obj/item/stack/ore/chromite,
	"borax" = /obj/item/stack/ore/feedstock/borax,
	"rutile" = /obj/item/stack/ore/feedstock/rutile,
	"wolframite" = /obj/item/stack/ore/feedstock/wolframite,
	"spodumene" = /obj/item/stack/ore/feedstock/spodumene,
	"fluorite" = /obj/item/stack/ore/feedstock/fluorite,
	"monazite" = /obj/item/stack/ore/feedstock/monazite,
	"beryl" = /obj/item/stack/ore/feedstock/beryl)

var/global/list/transfer_trade_posts = list()

// Exact types only: a subtype may carry different properties.
/proc/transfer_trade_kind(obj/item/stack/S)
	if(!istype(S)) return null
	if(istype(S, /obj/item/stack/material/stone)) return "stone" // includes stone from old saves
	for(var/kind in transfer_trade_goods)
		if(S.type == transfer_trade_goods[kind]) return kind
	return null

// The stack a kind collects as. Holdings credited before all stone became one
// kind are still "quarried stone".
/proc/transfer_trade_path(kind)
	return transfer_trade_goods[kind] || (kind == "quarried stone" ? /obj/item/stack/material/stone : null)

/proc/transfer_trade_max(kind)
	var/obj/item/stack/path = transfer_trade_path(kind)
	if(!path) return 0
	return min(TRADE_POST_MAX_AMOUNT, initial(path.max_amount))

/proc/transfer_trade_payload(kind, amount, sender, recipient)
	return json_encode(list("v" = 1, "kind" = kind, "amount" = amount, "from" = sender, "to" = recipient))

// Returns the decoded payload, or null when any field is out of bounds.
/proc/transfer_trade_decode(payload)
	if(!istext(payload) || length(payload) > 512) return null
	var/list/P
	try
		P = json_decode(payload)
	catch
		return null
	if(!islist(P) || P.len != 5 || P["v"] != 1 || !istext(P["kind"])) return null
	if(P["kind"] == "quarried stone") // shipped before all stone became one kind
		P["kind"] = "stone"
	if(!(P["kind"] in transfer_trade_goods)) return null
	var/amount = P["amount"]
	if(!isnum(amount) || amount < 1 || amount != round(amount) || amount > transfer_trade_max(P["kind"])) return null
	for(var/field in list("from", "to"))
		var/key = P[field]
		if(!istext(key) || !length(key) || length(key) > 32 || ckey(key) != key) return null
	return P

/proc/transfer_trade_arrival_post()
	for(var/obj/structure/transfer_trade_post/post in transfer_trade_posts)
		if(!QDELETED(post)) return post
	return null

// Credits recorded goods into the post: imports to the recipient, returns to
// the sender. Callers have already recorded the effect, so this never refuses.
/proc/transfer_trade_credit(obj/structure/transfer_trade_post/post, list/payloads, incoming)
	if(!islist(payloads)) return
	for(var/payload in payloads)
		var/list/P = transfer_trade_decode(payload)
		if(!P)
			message_admins("Trade post: an unreadable [incoming ? "arriving" : "returned"] payload was dropped.")
			continue
		var/key = "[incoming ? P["to"] : P["from"]]|[P["kind"]]"
		post.holdings[key] = (isnum(post.holdings[key]) ? post.holdings[key] : 0) + P["amount"]

/obj/structure/transfer_trade_post
	name = "trade post"
	desc = "Ships goods to traders in a distant land and holds what they send back."
	icon = 'icons/obj/structures.dmi'
	icon_state = "propstall1"
	density = TRUE
	anchored = TRUE
	flammable = FALSE
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;holdings"
	// "ckey|kind" = amount waiting for that player.
	var/list/holdings = list()
	var/busy = FALSE

/obj/structure/transfer_trade_post/New()
	..()
	transfer_trade_posts |= src

/obj/item/weapon/paper/trade_waybill
	name = "trade post waybill"
	desc = "A stamped shipping claim stub redeeming goods held at a trade post."
	var/claim_owner = ""
	var/claim_kind = ""
	var/claim_amount = 0

/obj/structure/transfer_trade_post/after_load()
	. = ..()
	if (!islist(holdings))
		holdings = list()
	transfer_trade_posts |= src

/obj/structure/transfer_trade_post/Destroy()
	transfer_trade_posts -= src
	return ..()

/obj/structure/transfer_trade_post/examine(mob/user)
	..()
	if(!transfer_bridge.ready() || !transfer_bridge.peers.len)
		to_chat(user, "<span class='notice'>The post is closed. No traders are expected.</span>")
	else
		to_chat(user, "<span class='notice'>Hand it a stack of [english_list(transfer_trade_goods)] to ship it. Use it empty-handed to collect what was sent to you.</span>")

/obj/structure/transfer_trade_post/attackby(obj/item/W, mob/user)
	if(istype(W, /obj/item/weapon/paper/trade_waybill) && ishuman(user))
		var/obj/item/weapon/paper/trade_waybill/WB = W
		if(WB.claim_owner && WB.claim_kind && WB.claim_amount > 0)
			var/got = collect_goods(WB.claim_owner, WB.claim_kind)
			if(got)
				to_chat(user, "<span class='notice'>You redeem the waybill for [got] [WB.claim_kind].</span>")
				qdel(WB)
			else
				to_chat(user, "<span class='warning'>Nothing matching that waybill is held here.</span>")
		return
	if(!istype(W, /obj/item/stack) || !ishuman(user)) return ..()
	send_goods(W, user)

/obj/structure/transfer_trade_post/proc/send_goods(obj/item/stack/S, mob/user)
	var/kind = transfer_trade_kind(S)
	if(!kind)
		to_chat(user, "<span class='warning'>The traders won't ship that.</span>")
		return
	if(!user.ckey || !transfer_bridge.ready() || !transfer_bridge.peers.len)
		to_chat(user, "<span class='warning'>The post is closed.</span>")
		return
	if(busy || persistence_save_active())
		to_chat(user, "<span class='warning'>The post is busy. Try again in a moment.</span>")
		return
	var/peer = transfer_bridge.peers.len == 1 ? transfer_bridge.peers[1] : player_input(user, "Ship to which land?", "Trade post", null, "anything", transfer_bridge.peers, TRUE)
	if(!peer) return
	var/recipient = player_input(user, "Whose key should receive it?", "Trade post", user.ckey, "text", null, TRUE)
	recipient = ckey(recipient)
	if(!recipient || length(recipient) > 32) return
	// The prompts slept: check everything again.
	if(busy || QDELETED(src) || QDELETED(S) || user.get_active_hand() != S || !Adjacent(user) || transfer_trade_kind(S) != kind)
		return
	user.remove_from_mob(S)
	var/amount = S.amount
	var/shipped = ship_stack(S, peer, user.ckey, recipient)
	if(shipped == "sent")
		to_chat(user, "<span class='notice'>The traders pack up [amount] [kind] for [recipient] in [peer].</span>")
	else if(shipped == "too_many")
		to_chat(user, "<span class='warning'>The traders take at most [transfer_trade_max(kind)] at once.</span>")
	else
		to_chat(user, "<span class='warning'>The traders can't take a shipment right now.</span>")

// Ships a whole stack lying in reach of the post. Returns "sent", or a reason;
// on any refusal the stack is left on the post's tile.
/obj/structure/transfer_trade_post/proc/ship_stack(obj/item/stack/S, peer, sender, recipient)
	var/kind = transfer_trade_kind(S)
	if(!kind || !(peer in transfer_bridge.peers)) return "refused"
	if(busy || persistence_save_active() || !transfer_bridge.ready()) return "busy"
	var/amount = S.amount
	if(amount < 1 || amount > transfer_trade_max(kind))
		S.forceMove(get_turf(src))
		return "too_many"
	// Hold the stack while the agent records the escrow, so it can't change.
	busy = TRUE
	S.forceMove(src)
	var/list/result = transfer_bridge.begin_escrow(peer, list(transfer_trade_payload(kind, amount, sender, recipient)))
	busy = FALSE
	if(result)
		// Recorded: remove it now, without sleeping.
		qdel(S)
		return "sent"
	if(!QDELETED(S))
		S.forceMove(get_turf(src))
	return "refused"

/obj/structure/transfer_trade_post/attack_hand(mob/user)
	if(!ishuman(user) || !user.ckey) return ..()
	var/prefix = "[user.ckey]|"
	var/list/mine = list()
	for(var/key in holdings)
		if(copytext(key, 1, length(prefix) + 1) == prefix)
			var/kind = copytext(key, length(prefix) + 1)
			mine["[kind] ([holdings[key]])"] = kind
	if(!mine.len)
		to_chat(user, "<span class='notice'>Nothing is waiting for you here.</span>")
		return
	var/choice = player_input(user, "Collect which goods?", "Trade post", null, "anything", mine, TRUE)
	if(!choice || QDELETED(src) || !Adjacent(user)) return
	var/kind = mine[choice]
	if(real_life_parity_world())
		var/key = "[user.ckey]|[kind]"
		var/have = holdings[key]
		if(isnum(have) && have >= 1)
			var/take = min(have, transfer_trade_max(kind))
			var/obj/item/weapon/paper/trade_waybill/WB = new(get_turf(src))
			WB.claim_owner = user.ckey
			WB.claim_kind = kind
			WB.claim_amount = take
			WB.name = "waybill: [take] [kind]"
			to_chat(user, "<span class='notice'>A waybill for [take] [kind] is issued.</span>")
			return
	var/take = collect_goods(user.ckey, kind)
	if(take)
		to_chat(user, "<span class='notice'>You collect [take] [kind].</span>")

// Moves up to one full stack of a player's goods onto the post's tile.
// Returns the amount collected.
/obj/structure/transfer_trade_post/proc/collect_goods(owner, kind)
	var/key = "[owner]|[kind]"
	var/have = holdings[key]
	var/obj/item/stack/path = transfer_trade_path(kind)
	if(!path || !isnum(have) || have < 1) return 0
	var/take = min(have, transfer_trade_max(kind))
	if(have - take > 0)
		holdings[key] = have - take
	else
		holdings -= key
	new path(get_turf(src), take)
	return take

#undef TRADE_POST_MAX_AMOUNT

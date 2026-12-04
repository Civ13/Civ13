// Minimal stand-ins for the game code the transfer bridge and trade post use.
// The pilot compiles the real transfer_bridge.dm, transfer_trade_post.dm,
// http.dm, _rust_g.dm and the transfer hooks from functions.dm against these.

#define QDELING(X) (X && X:gcDestroyed)
#define QDELETED(X) (!X || QDELING(X))
#define LAZYINITLIST(L) if (!L) L = list()

/datum/var/gcDestroyed
/datum/var/map_storage_saved_vars

/proc/qdel(datum/D)
	if(!D || D.gcDestroyed) return
	D.gcDestroyed = TRUE
	D.Destroy()

/datum/proc/Destroy()
	return

/atom/movable/Destroy()
	loc = null
	return ..()

/proc/message_admins(text)
	world.log << "ADMIN: [text]"

/proc/to_chat(target, text)
	return

/proc/stack_trace(text)
	world.log << "TRACE: [text]"

/proc/trim(text)
	var/start = 1
	var/end = length(text)
	while(start <= end && text2ascii(text, start) <= 32) start++
	while(end >= start && text2ascii(text, end) <= 32) end--
	return copytext(text, start, end + 1)

/proc/english_list(list/L)
	return jointext(L, ", ")

/proc/ishuman(M)
	return ismob(M)

/proc/get_turf(atom/A)
	while(A && !isturf(A)) A = A.loc
	return A

var/global/pilot_save_active = FALSE

/proc/persistence_save_active()
	return pilot_save_active

/map_storage

/obj/var/flammable = TRUE
/obj/var/anchored = FALSE
/obj/structure

/atom/proc/examine(mob/user)
	return

/atom/proc/attackby(obj/item/W, mob/user)
	return

/atom/proc/attack_hand(mob/user)
	return

/atom/proc/Adjacent(atom/A)
	return TRUE

/atom/movable/proc/forceMove(atom/destination)
	loc = destination
	return TRUE

/mob/proc/get_active_hand()
	return null

/mob/proc/remove_from_mob(obj/O)
	O.loc = loc

/obj/item
/obj/item/stack
	var/amount = 1
	var/max_amount = 50

/obj/item/stack/New(loc, new_amount)
	..()
	if(new_amount) amount = new_amount

/obj/item/stack/material
/obj/item/stack/material/wood
/obj/item/stack/material/stone
/obj/item/stack/material/stone/quarried
/obj/item/stack/material/clay
/obj/item/stack/material/rope
/obj/item/stack/material/cloth
/obj/item/stack/material/leather
/obj/item/stack/material/copper
/obj/item/stack/material/tin
/obj/item/stack/material/bronze
/obj/item/stack/material/zinc
/obj/item/stack/material/brass
/obj/item/stack/material/iron
/obj/item/stack/material/silver
/obj/item/stack/material/gold
/obj/item/stack/material/steel
	max_amount = 2000

// This isolated goods pilot has no physical trains or station escrow.
/proc/train_escrow_saved()
	return

/proc/train_arrival_saved()
	return

// Worlds in this pilot are ordinary persistent regions. The driver owns their
// save/load cycle and configures the two transfer agents directly.
// The goods-only pilot has no character receipts in its save operation.
/datum/persistence_world_operation
	var/list/managed_join_effects
	var/list/managed_saved_deaths

var/global/datum/persistence_world_operation/persistence_active_operation
var/global/datum/shard_group/shard_group = new

/datum/shard_group
	var/enabled = FALSE
	var/name
	var/kind
	var/list/peers = list()

/datum/shard_group/proc/peer_transfers_held(id)
	var/list/peer = peers[id]
	return islist(peer) && peer["transfers_held"] ? TRUE : FALSE

// The pilot advertises no character-record capabilities.
/datum/shard_group/proc/poll_peer(id)
	return FALSE

/datum/shard_group/proc/peer_accepts_birth_chart_records(id)
	return FALSE

/datum/shard_group/proc/peer_accepts_immunization_records(id, needs_birth_chart = FALSE)
	return FALSE

/proc/region_raid_resets()
	return FALSE

/proc/managed_source_death_candidates()
	return null // the goods-only pilot has no managed characters

/proc/current_managed_source_deaths(list/candidates)
	return list()

/proc/poll_inactive_dispatch(bridge)
	return // the goods pilot has no character jobs to dispatch

// Goods in the pilot have no character crossing authority or departure notice.
/datum/callback/proc/Invoke()
	CRASH("Unexpected character crossing callback in goods pilot")

/proc/agent_publish_departure(list/row)
	CRASH("Unexpected agent departure in goods pilot")

/proc/expedition_land()
	return null

/proc/log_game(text)
	world.log << text

// Trade-post actions are driven directly. The pilot has no player UI.
/proc/player_input(target, message, title, default, kind = "text", list/choices = null, can_cancel = FALSE)
	return null

// No character or orbital freight is admitted by the goods pilot.
/proc/orbit_freight_payloads(list/payloads)
	return FALSE

/proc/orbit_freight_replay_departure(list/payloads)
	CRASH("Unexpected orbital freight departure in goods pilot")

/proc/orbit_freight_arrive(list/payloads, incoming)
	CRASH("Unexpected orbital freight arrival in goods pilot")

/proc/region_travel_replay_departure(list/payloads)
	CRASH("Unexpected character departure in goods pilot")

/proc/region_travel_arrival_turf()
	return null

/proc/region_travel_arrive(list/payloads, incoming, turf/T, replayed = FALSE, list/return_scholars = null)
	CRASH("Unexpected character arrival in goods pilot")

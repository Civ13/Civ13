// The little of the game that transfer_bridge.dm needs to carry characters in
// lost_reply.py. Trains, ships, freight, goods and vehicle locks are not in it.

#define QDELETED(X) (!X || X:gcDestroyed)
#define LAZYINITLIST(L) if (!L) L = list()
#define GLOBAL_PROC null
#define GLOBAL_PROC_REF(X) (/proc/##X)
#define CALLBACK new /datum/callback
#define TRANSFER_CAPTURE_MAX 1024

/datum/var/gcDestroyed

/datum/callback/proc/Invoke()
	return TRUE

/proc/addtimer(datum/callback/callback, wait)
	return

/proc/message_admins(text)
	world.log << "ADMIN: [text]"

/proc/log_game(text)
	world.log << text

/proc/stack_trace(text)
	world.log << "TRACE: [text]"

/proc/trim(text)
	return trimtext(text)

/proc/new_extraction_item_id()
	return "none"

/proc/persistence_save_active()
	return FALSE

/datum/persistence_world_operation
	var/list/managed_join_effects
	var/list/managed_saved_deaths

var/global/datum/persistence_world_operation/persistence_active_operation

var/global/map_storage/map_storage = new

/map_storage
	var/ship_placement_fault = FALSE

/map_storage/proc/transfer_capture(generation)
/map_storage/proc/transfer_saved(list/capture)
/map_storage/proc/transfer_loaded(list/round_state)

/proc/valid_transfer_capture(list/capture)
	return islist(capture) && capture.len == 3

var/global/datum/shard_group/shard_group = new

/datum/shard_group
	var/enabled = FALSE
	var/name
	var/kind
	var/list/peers = list()

/datum/shard_group/proc/peer_transfers_held(id)
	return FALSE

/datum/shard_group/proc/poll_peer(id)
	return FALSE

/datum/shard_group/proc/peer_accepts_birth_chart_records(id)
	return FALSE

/datum/shard_group/proc/peer_accepts_immunization_records(id, needs_birth_chart = FALSE)
	return FALSE

/datum/shard_group/proc/request_save_soon()
	return

var/global/datum/vehicle_key_service/vehicle_key_service = new

/datum/vehicle_key_service/proc/ready_vehicle(vehicle)
	return FALSE

/datum/vehicle_key_service/proc/accept_crossing_lock(transfer_id, list/lock)
	return FALSE

/obj/structure/vehicleparts/axis
	var/keyed_vehicle_id
	var/key_generation
	var/key_travel_pending
	var/key_service_busy

/obj/structure/hull_tiller
	var/pending_arrival_save

/mob/living/human
	var/pending_ship_arrival_save

/obj/structure/transfer_trade_post

/proc/transfer_trade_arrival_post()
	return null

/proc/transfer_trade_credit(post, list/payloads, incoming)
	return

/proc/region_travel_offer(mob/living/human/H)
	return

/proc/region_travel_wake_ship_crew(list/crew)
	return

/proc/train_escrow_saved()
	return

/proc/train_arrival_saved()
	return

/proc/region_raid_resets()
	return FALSE

/proc/expedition_land()
	return null

/proc/managed_source_death_candidates()
	return null

/proc/current_managed_source_deaths(list/candidates)
	return list()

/proc/poll_inactive_dispatch(bridge)
	return

/proc/pigeon_flight_poll(bridge)
	return

/proc/agent_publish_departure(list/row)
	return

/proc/sea_crossing_place_claim(list/payloads)
	return null

/proc/orbit_freight_payloads(list/payloads)
	return FALSE

/proc/orbit_freight_replay_departure(list/payloads)
	return

/proc/orbit_freight_arrive(list/payloads, incoming)
	return

/proc/get_turf(atom/A)
	return get_step(A, 0)

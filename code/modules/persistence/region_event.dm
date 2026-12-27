// Event regions (shard kind EVENT, docs/event-regions.md). An admin can send
// everyone, or chosen players, from their home land to an event region. Their
// home character is kept whole in its land while they are away: it is taken out
// of play into a hidden event stash on the tile where it stood, saved with the
// world, and frozen (no needs, no food going off), so nobody can see, hurt or
// rob it. When they come back, by an admin's send-back, the event's Leave Event
// verb or simply rejoining their land, the character steps out exactly as it
// was, where it stood or, if the admin chose so, beside its assigned bed (where
// it stood when it has no usable bed). Nobody lives in an event region: it never
// saves and keeps no homes, like the TDM Barracks.
//
// The worlds talk over loopback with the group's config/event-token.txt, which
// scripts/shard-group/shard_group.py setup writes when the group has an EVENT
// region. The home world tells the event world where each player came from; the
// event world tells each home world how to return them.

#define EVENT_RETURN_SPOT "spot"
#define EVENT_RETURN_BED "bed"
#define EVENT_ORIGINS_FILE "data/event_origins.json"

var/global/datum/region_event/region_event = new
// Every event stash in this world (built or loaded), so nothing walks the world for them.
var/global/list/event_stash_registry = list()

/datum/region_event
	var/configured = FALSE
	var/token = null
	// Event arrivals by account: a home region and departure slot, or just the home in older records.
	var/list/origins = list()
	var/origins_loaded = FALSE
	// In-memory identity for each trip, including older slot-less arrivals.
	var/list/arrival_notes = list()
	// One offered link per account. Its home takes effect when the client follows it.
	var/list/offered_arrivals = list()

/datum/region_event/proc/configure()
	configured = TRUE
	token = null
	if(!shard_group.enabled || !fexists("config/event-token.txt") || length(file("config/event-token.txt")) > 128)
		return FALSE
	var/value = trim(file2text("config/event-token.txt"))
	if(length(value) < 16)
		return FALSE
	token = value
	return TRUE

/datum/region_event/proc/ready()
	if(!configured)
		configure()
	return !!token

/proc/region_event_world()
	return shard_group.enabled && shard_group.kind == "EVENT"

/proc/region_event_peer(id)
	if(!shard_group.enabled || !istext(id)) return FALSE
	var/list/peer = shard_group.peers[id]
	return islist(peer) && peer["kind"] == "EVENT"

// The group's event regions, as id -> name.
/proc/region_event_peers()
	. = list()
	if(!shard_group.enabled) return
	for(var/id in shard_group.order)
		var/list/peer = shard_group.peers[id]
		if(peer["kind"] == "EVENT")
			.[id] = peer["name"]

// Sends one message to a peer world over loopback. Wakes it first when asked.
// Prefers async loopback HTTP (transfer_bridge / rust_g) with safe fallback to
// world.Export(). Returns the decoded reply, or null.
/datum/region_event/proc/tell(id, message, list/fields, wake = TRUE)
	if(!ready()) return null
	var/list/peer = shard_group.peers[id]
	if(!peer) return null
	if(peer["state"] != "UP")
		shard_group.refresh_peer(id)
	if(peer["state"] != "UP")
		// A frozen world would hold this world on the connection until it thaws.
		if(!wake || shard_group.wake_peer(id)) return null
	var/list/query = list("[message]" = 1, "token" = token, "format" = "json")
	for(var/key in fields)
		query[key] = fields[key]
	var/answer = null
	try
		var/datum/http_request/R = new
		R.prepare(RUSTG_HTTP_METHOD_GET, "http://[shard_group.peer_address(peer)]/?[list2params(query)]", "", list())
		R.begin_async()
		var/deadline = world.timeofday + 50
		while(!R.is_complete())
			if(world.timeofday > deadline || world.timeofday < deadline - 100)
				break
			sleep(1)
		if(R.is_complete())
			var/datum/http_response/response = R.into_response()
			if(!response.error && istext(response.body))
				answer = response.body
	catch
		answer = null
	if(!istext(answer))
		try
			answer = world.Export("byond://[shard_group.peer_address(peer)]?[list2params(query)]")
		catch
			answer = null
	if(!istext(answer)) return null
	var/list/reply = null
	try
		reply = json_decode(answer)
	catch
		reply = null
	return islist(reply) && reply["ok"] ? reply : null

// ---------------------------------------------------------------------------
// The stash: a home character taken out of play while its player is at an event.

/obj/structure/event_stash
	name = "away at an event"
	desc = "Someone who is away at an event."
	icon = null
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	invisibility = 101
	mouse_opacity = 0
	// Saved: whose character this is, the event it left for, and how it comes back.
	var/owner_ckey = null
	var/event_region = null
	var/return_mode = EVENT_RETURN_SPOT
	var/sent_realtime = 0
	// Saved with this stash. A proposed mode becomes active only on the matching return.
	var/trip_ticket = null
	var/return_ticket = null
	var/return_sequence = 0
	var/return_receipt = null
	var/offered_return_mode = null

/obj/structure/event_stash/New()
	..()
	event_stash_registry |= src

/obj/structure/event_stash/ex_act()
	return
/obj/structure/event_stash/fire_act()
	return
/obj/structure/event_stash/bullet_act(obj/item/projectile/P, def_zone)
	return PROJECTILE_FORCE_MISS
/obj/structure/event_stash/attackby(obj/item/O, mob/user, icon_x, icon_y)
	return
/obj/structure/event_stash/attack_hand(mob/user, icon_x, icon_y)
	return
/obj/structure/event_stash/relaymove(mob/user, direction)
	return
// Never in anyone's way: /obj/structure would bounce projectiles off it.
/obj/structure/event_stash/CanPass(atom/movable/mover, turf/target, height = 0, air_group = 0)
	return TRUE
// Nothing pulls, pushes or carries it off its tile.
/obj/structure/event_stash/Move()
	return FALSE

/obj/structure/event_stash/proc/body()
	for(var/mob/living/human/H in contents)
		if(H.persistence_owner_ckey == owner_ckey && !QDELETED(H))
			return H
	return null

// Where the character steps out: beside its bed when asked and it has a usable
// one, else the tile it stood on, else the nearest safe floor close by, else
// that tile anyway (it is where the character was).
/obj/structure/event_stash/proc/return_turf(mob/living/human/H, mode)
	var/turf/spot = get_turf(src)
	if(mode == EVENT_RETURN_BED)
		var/obj/structure/bed/B = persistence_assigned_return_bed(owner_ckey)
		if(B && B.valid_character_bed(H))
			return get_turf(B)
	if(!spot) return null
	if(persistence_character_turf_safe(spot, H))
		return spot
	var/turf/nearest
	var/nearest_distance
	for(var/turf/T in orange(PERSISTENCE_RETURN_SEARCH_RANGE, spot))
		var/distance = get_dist(spot, T)
		if(nearest && distance >= nearest_distance) continue
		if(!persistence_character_turf_safe(T, H)) continue
		nearest = T
		nearest_distance = distance
	return nearest ? nearest : spot

// Puts the character back into play. TRUE when it stepped out.
/obj/structure/event_stash/proc/release(mode = null)
	var/mob/living/human/H = body()
	if(!mode) mode = return_mode
	var/turf/destination = H ? return_turf(H, mode) : get_turf(src)
	// Anything else that ended up inside goes back out with it.
	for(var/atom/movable/AM in contents)
		if(AM != H)
			AM.forceMove(destination ? destination : loc)
			food_keeping_changed_within(AM) // its food's clock runs again
	if(H && destination)
		H.forceMove(destination)
		if(H.loc != destination)
			// Movement is held (a level save): try again on the next call.
			return FALSE
		food_keeping_changed_within(H) // its food's clock runs again
		H.event_return_spot_pending = (mode == EVENT_RETURN_SPOT && !H.client)
		H.dir = SOUTH
		log_game("Event: [owner_ckey]'s character [H.real_name] came back from [event_region] at [destination.x],[destination.y],[destination.z] ([mode]).")
	var/receipt = trip_ticket ? trip_ticket : return_receipt
	if(H && destination && receipt)
		region_event.report_reclaim(event_region, owner_ckey, receipt)
	qdel(src)
	return H && destination ? TRUE : FALSE

/obj/structure/event_stash/Destroy()
	// Never take a character down with the stash: put whoever is inside back out.
	event_stash_registry -= src
	var/turf/T = get_turf(src)
	for(var/atom/movable/AM in contents)
		if(T) AM.forceMove(T)
	return ..()

/proc/event_stash_of(account)
	if(!istext(account)) return null
	for(var/obj/structure/event_stash/S in event_stash_registry)
		if(S.owner_ckey == account && !QDELETED(S))
			return S
	return null

/proc/event_stashes()
	. = list()
	for(var/obj/structure/event_stash/S in event_stash_registry)
		if(!QDELETED(S)) . += S

// TRUE when A is held in an event stash, at any depth: its clock is stopped.
/proc/event_stash_holds(atom/A)
	var/atom/container = A ? A.loc : null
	for(var/depth = 1, depth <= 16 && container && !isturf(container), depth++)
		if(istype(container, /obj/structure/event_stash)) return TRUE
		container = container.loc
	return FALSE

// Why a character cannot be stashed right now, or null.
/proc/event_stash_refusal(mob/living/human/H, account)
	if(!istype(H) || QDELETED(H)) return "has no character"
	if(H.stat == DEAD) return "is dead"
	if(!istext(account) || H.persistence_owner_ckey != account) return "is not playing their own character"
	if(!isturf(H.loc)) return "is inside something"
	if(H.riding || H.driver || H.driver_vehicle || H.riding_mob) return "is riding or driving"
	if(persistence_save_active()) return "cannot leave during a save"
	return null

// Takes a home character out of play into a new stash on its tile.
/proc/event_stash_character(mob/living/human/H, account, event_id, mode = EVENT_RETURN_SPOT, departure_ticket = null)
	if(event_stash_refusal(H, account) || event_stash_of(account)) return null
	if(H.buckled)
		H.release_protected_sleep_buckle()
	H.stop_pulling()
	for(var/obj/item/weapon/grab/G in list(H.l_hand, H.r_hand))
		qdel(G)
	for(var/obj/item/weapon/grab/G in H.grabbed_by)
		qdel(G)
	if(H.s_active) H.s_active.close(H)
	var/obj/structure/event_stash/S = new(get_turf(H))
	S.owner_ckey = H.persistence_owner_ckey
	// A save can start while the relay prepares the outbound link.
	S.trip_ticket = departure_ticket
	S.event_region = event_id
	S.return_mode = mode == EVENT_RETURN_BED ? EVENT_RETURN_BED : EVENT_RETURN_SPOT
	S.sent_realtime = world.realtime
	H.forceMove(S)
	if(H.loc != S)
		qdel(S)
		return null
	food_keeping_changed_within(H) // what it carries stops ageing (food_decay_step())
	log_game("Event: [S.owner_ckey]'s character [H.real_name] is kept at [S.x],[S.y],[S.z] while they are at [event_id].")
	return S

/client/var/tmp/pending_event_return = null

/client/proc/apply_pending_event_return()
	region_event.accept_return(ckey, pending_event_return)
	pending_event_return = null

// A player coming back to their land: the character steps out before the
// ordinary reclaim hands it over (bed_return.dm prepare_character_return needs
// it on a tile). Only once the world could hand it over at all.
/map_storage/reclaim_saved_player(mob/new_player/lobby)
	if(lobby && lobby.client && region_gateway_expected_slot_ok(lobby.client) && !character_recovery_unready() && !player_restoration_blocked())
		if(lobby.client.pending_event_return)
			lobby.client.apply_pending_event_return()
		var/obj/structure/event_stash/S = event_stash_of(lobby.client.owner_key())
		if(S && S.release())
			to_chat(lobby, SPAN_NOTICE("Welcome back from the event. Your character is as you left it."))
	return ..()

// ---------------------------------------------------------------------------
// Home world: sending players to an event.

/proc/region_event_name(id)
	var/list/peer = shard_group.peers[id]
	return islist(peer) ? peer["name"] : "[id]"

/proc/region_event_send(mob/requester, list/picked, event_id, mode)
	set waitfor = FALSE
	// Open the event first, so nobody waits out of play while it wakes.
	var/list/peer = shard_group.peers[event_id]
	if(!peer) return
	if(peer["state"] != "UP")
		shard_group.refresh_peer(event_id)
	if(peer["state"] != "UP")
		to_chat(requester, SPAN_NOTICE("Waking [html_encode(peer["name"])] first; players are sent once it is up."))
		var/why_not = shard_group.wake_peer(event_id)
		if(why_not)
			to_chat(requester, SPAN_WARNING("Nobody was sent: [why_not]"))
			return
	var/list/sending = list()
	var/list/ckeys = list() // Account -> slot of the body actually stashed; zero for a spectator.
	var/list/refused = list()
	for(var/client/C in picked)
		var/mob/living/human/H = C.mob
		var/slot = 0
		if(istype(H) && H.persistence_owner_ckey == C.owner_key() && H.stat != DEAD)
			var/why = event_stash_refusal(H, C.owner_key())
			if(why)
				refused += "[C.key] [why]"
				to_chat(H, SPAN_WARNING("You could not be sent to the event: you [why]. Ask an admin to try again."))
				continue
			// Until the client link opens, reclaim should put the body back where it stood.
			if(!event_stash_character(H, C.owner_key(), event_id, EVENT_RETURN_SPOT, event_link_ticket(C.ckey)))
				refused += "[C.key] could not be kept safe"
				continue
			slot = owner_key_slot(H.persistence_owner_ckey)
		ckeys[C.ckey] = slot
		sending += C
	if(refused.len)
		to_chat(requester, SPAN_WARNING("Not sent: [jointext(refused, "; ")]."))
	if(!sending.len) return
	log_admin("[key_name(requester)] sent [sending.len] player\s to event region [event_id] (return: [mode]).")
	message_admins("[key_name_admin(requester)] sent [sending.len] player\s to [region_event_name(event_id)].")
	// The stashes are saved with the next world save; ask for it soon.
	shard_group.request_save_soon()
	// The requester goes last, so the whole list is sent.
	sending -= requester ? requester.client : null
	if(requester && requester.client && (requester.client.ckey in ckeys))
		sending += requester.client
	for(var/client/C in sending)
		if(!C) continue
		to_chat(C, SPAN_NOTICE("You are going to [html_encode(region_event_name(event_id))] for an event. Your character here is kept safe and unchanged until you come back."))
		region_event_link(C, event_id, mode, ckeys[C.ckey])

// A route or a peer reply can arrive after a retry has replaced the departure.
/proc/event_same_departure(mob/current_body, mob/departing_body, obj/structure/event_stash/stash, slot)
	return current_body == departing_body && (!slot || (!QDELETED(stash) && stash.body() == departing_body))

/proc/event_link_ticket(account)
	return md5("[shard_group.region]|[account]|[world.realtime]|[world.time]|[rand(1, 1000000000)]|[rand(1, 1000000000)]")

// Links one player to region id; puts their character back if the link fails.
/proc/region_event_link(client/C, id, mode = null, departure_slot = null)
	set waitfor = FALSE
	var/ckey = C.ckey
	// Keep this slot's stash across the relay wait. A retry can create another.
	var/obj/structure/event_stash/S = event_stash_of(C.owner_key())
	var/mob/departing_body = C.mob
	var/datum/arrival = region_event.arrival_notes[ckey]
	var/url = shard_group.prepare_player_link(C, id, TRUE)
	if(C && url && !isnull(departure_slot))
		if(event_same_departure(C?.mob, departing_body, S, departure_slot))
			var/list/traveler = list()
			traveler[ckey] = departure_slot
			// Carry the same ticket even if the event saved the offer but its reply was lost.
			var/ticket = departure_slot && S.trip_ticket ? S.trip_ticket : event_link_ticket(ckey)
			if(departure_slot) S.trip_ticket = ticket
			var/list/reply = region_event.tell(id, "event_arrive", list("origin" = shard_group.region, "ckeys" = json_encode(traveler), "offer" = ticket, "tracks_reclaim" = 1))
			if(!reply)
				log_game("Event: [id] did not confirm [ckey]'s arrival note.")
			else if(reply["trip"] != ticket && !QDELETED(S) && S.trip_ticket == ticket)
				// An older event will send its slot-aware return without a trip ID.
				S.trip_ticket = null
			var/separator = findtext(url, "?") ? "&" : "?"
			url += "[separator]event_arrival=[ticket]"
		if(!event_same_departure(C?.mob, departing_body, S, departure_slot))
			url = null
	else if(C && url && region_event_world())
		if(arrival != region_event.arrival_notes[ckey]) return
		var/list/record = region_event.origins[ckey]
		var/attempt
		if(mode && islist(record) && record["home"] == id)
			var/owner = owner_key_for(ckey, record["slot"])
			var/ticket = event_link_ticket(ckey)
			attempt = isnum(record["return_sequence"]) ? record["return_sequence"] + 1 : 1
			record["return_sequence"] = attempt
			region_event.save_origins()
			var/list/fields = list("attempt" = attempt, "mode" = mode, "event" = shard_group.region, "ckeys" = json_encode(list(owner)), "offer" = ticket)
			if(record["trip"]) fields["trip"] = record["trip"]
			if(!region_event.tell(id, "event_return", fields))
				log_game("Event: [id] did not confirm [ckey]'s return note.")
			var/separator = findtext(url, "?") ? "&" : "?"
			url += "[separator]event_return_ticket=[ticket]"
			if(arrival != region_event.arrival_notes[ckey] || record["return_sequence"] != attempt) return
		if(C && islist(record) && record["home"] == id && !record["receipt"])
			var/receipt = record["tracked"] ? record["trip"] : null
			if(!receipt)
				// Earlier arrivals have no capability flag. Ask the home to identify its stash.
				var/list/status = region_event.stash_status(ckey, record)
				if(!C || arrival != region_event.arrival_notes[ckey] || (attempt && record["return_sequence"] != attempt)) return
				if(status && !status["ready"])
					to_chat(C, SPAN_WARNING("Your home is finishing recovery. Please try again."))
					return
				receipt = status?["receipt"]
			if(istext(receipt) && length(receipt) == 32)
				// The client can disappear between dispatch and reclaim. Save the receipt first.
				record["receipt"] = receipt
				region_event.save_origins()
	if(shard_group.open_player_link(C, url, id))
		if(departure_slot && mode == EVENT_RETURN_BED && !QDELETED(S) && S.body() == departing_body)
			S.return_mode = mode
		if(region_event_world() && (ckey in region_event.origins) && arrival == region_event.arrival_notes[ckey])
			var/list/record = region_event.origins[ckey]
			if(islist(record) && record["receipt"])
				region_event.arrival_notes[ckey] = new /datum
			else
				region_event.forget_origin(ckey)
		return
	if(region_event_world()) return
	if(QDELETED(S) || !departing_body || S.body() != departing_body) return
	if(!C || !C.mob)
		// Reclaim releases this body later. The refused trip never left its tile.
		S.return_mode = EVENT_RETURN_SPOT
	else if(C.mob == departing_body)
		S.release(EVENT_RETURN_SPOT)
		to_chat(C, SPAN_WARNING("The way to the event is closed, so you stay here."))
		message_admins("Event: [ckey] could not be linked to [id]; their character stays here.")

// ---------------------------------------------------------------------------
// Event world: sending players home.

// Slot-less arrivals can still go home with their original return setting.
/datum/region_event/proc/arrival_record(account, home, slot)
	if(!istext(account) || !length(account) || length(account) > 64 || account != ckey(account)) return
	if(!istext(home) || !(home in shard_group.peers) || region_event_peer(home)) return
	if(isnum(slot) && slot == round(slot) && slot >= 1 && slot <= character_slots_max)
		return list("home" = home, "slot" = slot)
	return home

/datum/region_event/proc/remember_origin(account, home, slot, trip = null, return_sequence = 0)
	var/record = arrival_record(account, home, slot)
	if(!record) return
	if(islist(record))
		if(istext(trip) && length(trip) == 32) record["trip"] = trip
		if(isnum(return_sequence) && return_sequence > 0 && return_sequence == round(return_sequence))
			record["return_sequence"] = return_sequence
	offered_arrivals -= account
	arrival_notes[account] = new /datum
	origins[account] = record

// Called on the event world at login. The client supplies only the offered
// ticket; its account, home and character slot come from the two worlds.
/datum/region_event/proc/accept_arrival(account, ticket)
	if(!region_event_world() || !istext(ticket) || length(ticket) != 32) return FALSE
	load_origins()
	var/list/offer = offered_arrivals[account]
	if(!offer || offer["ticket"] != ticket) return FALSE
	remember_origin(account, offer["home"], offer["slot"], ticket)
	var/list/record = origins[account]
	if(islist(record) && offer["tracked"]) record["tracked"] = TRUE
	save_origins()
	return TRUE

// The event cannot choose a different home character through the link. Only
// the stash that accepted its proposal can apply it, once, for the arriving account.
/datum/region_event/proc/accept_return(account, ticket)
	if(region_event_world() || !istext(ticket) || length(ticket) != 32) return FALSE
	for(var/obj/structure/event_stash/S in event_stash_registry)
		if(QDELETED(S) || S.return_ticket != ticket || owner_key_account(S.owner_ckey) != account) continue
		if(!(S.offered_return_mode in list(EVENT_RETURN_BED, EVENT_RETURN_SPOT))) return FALSE
		S.return_mode = S.offered_return_mode
		S.return_ticket = null
		S.offered_return_mode = null
		return TRUE
	return FALSE

/datum/region_event/proc/load_origins()
	if(origins_loaded) return
	origins_loaded = TRUE
	if(!fexists(EVENT_ORIGINS_FILE)) return
	var/list/saved = null
	try
		saved = json_decode(file2text(EVENT_ORIGINS_FILE))
	catch
		saved = null
	if(!islist(saved)) return
	for(var/account in saved)
		if(!istext(account)) continue
		var/record = saved[account]
		if(islist(record))
			remember_origin(account, record["home"], record["slot"], record["trip"], record["return_sequence"])
			var/list/origin = origins[account]
			if(islist(origin) && origin["trip"] && record["tracked"] == TRUE) origin["tracked"] = TRUE
			if(islist(origin) && istext(record["receipt"]) && length(record["receipt"]) == 32)
				origin["receipt"] = record["receipt"]
			var/list/offer = record["offer"]
			if(islist(offer) && istext(offer["ticket"]) && length(offer["ticket"]) == 32 && arrival_record(account, offer["home"], offer["slot"]))
				offered_arrivals[account] = offer
		else
			remember_origin(account, record, null)

/datum/region_event/proc/save_origins()
	if(fexists(EVENT_ORIGINS_FILE)) fdel(EVENT_ORIGINS_FILE)
	var/list/saved = origins.Copy()
	for(var/account in offered_arrivals)
		var/list/record = origins[account]
		var/list/entry = islist(record) ? record.Copy() : list("home" = origins[account])
		entry["offer"] = offered_arrivals[account]
		saved[account] = entry
	if(saved.len) text2file(json_encode(saved), EVENT_ORIGINS_FILE)

/datum/region_event/proc/forget_origin(account)
	origins -= account
	arrival_notes -= account
	save_origins()

/datum/region_event/proc/stash_status(account, list/record)
	var/list/fields = list("event" = shard_group.region, "owner" = owner_key_for(account, record["slot"]))
	if(record["trip"]) fields["trip"] = record["trip"]
	if(record["receipt"]) fields["receipt"] = record["receipt"]
	return tell(record["home"], "event_stash_status", fields)

// A reclaim notice can be lost while the event is down. Before a retry, check
// the saved receipt against the original stash. An unavailable home is inconclusive.
/datum/region_event/proc/recheck_return(account)
	var/list/record = origins[account]
	if(!islist(record) || !record["receipt"]) return TRUE
	var/list/status = stash_status(account, record)
	if(origins[account] != record || !status?["ready"]) return FALSE
	if(status["receipt"] == record["receipt"]) return TRUE
	forget_origin(account)
	return TRUE

/datum/region_event/proc/report_reclaim(event, owner, receipt)
	set waitfor = FALSE
	if(!region_event_world())
		tell(event, "event_reclaimed", list("home" = shard_group.region, "owner" = owner, "receipt" = receipt), FALSE)

// The land a player at this event goes home to.
/datum/region_event/proc/origin_of(ckey)
	load_origins()
	var/record = origins[ckey]
	var/home = islist(record) ? record["home"] : record
	if(istext(home) && (home in shard_group.peers) && !region_event_peer(home)) return home
	// No arrival note (they came another way): ask the world directory.
	if(transfer_bridge && transfer_bridge.enabled())
		var/list/answer = transfer_bridge.request("/account", list("ckey" = ckey, "op" = "claim"))
		if(islist(answer) && answer["ok"] && islist(answer["result"]))
			var/list/result = answer["result"]
			home = result["home"]
			if(istext(home) && (home in shard_group.peers) && !region_event_peer(home)) return home
	return (shard_group.start_region in shard_group.peers) ? shard_group.start_region : null

/proc/region_event_send_home(mob/requester, list/picked, mode)
	set waitfor = FALSE
	region_event.load_origins()
	for(var/client/C in picked)
		if(!region_event.recheck_return(C.ckey))
			if(C) to_chat(C, SPAN_WARNING("Your return is still being checked. Please try again."))
			continue
		if(!C) continue
		var/datum/arrival = region_event.arrival_notes[C.ckey]
		var/home = region_event.origin_of(C.ckey)
		if(!C || arrival != region_event.arrival_notes[C.ckey]) continue
		if(!home)
			to_chat(C, SPAN_WARNING("Nobody knows where your home is. Ask an admin."))
			continue
		to_chat(C, SPAN_NOTICE("The event is over for you. Back to [html_encode(region_event_name(home))]!"))
		region_event_link(C, home, mode)
	if(requester)
		log_admin("[key_name(requester)] sent [picked.len] player\s home from the event ([mode]).")
		message_admins("[key_name_admin(requester)] sent [picked.len] player\s home from the event.")

/client/proc/region_event_leave()
	set name = "Leave Event"
	set category = "OOC"
	if(!region_event_world()) return
	if(WWinput(src, "Leave the event and go back to your own land?", "Leave Event", "Stay", list("Go back", "Stay")) != "Go back")
		return
	region_event_send_home(null, list(src), null)

/mob/new_player/Login()
	. = ..()
	if(!QDELETED(src) && client && client.mob == src && region_event_world())
		client.verbs |= /client/proc/region_event_leave
		to_chat(src, SPAN_NOTICE("This is an event. Nothing here is kept; your own character waits safely at home. Use Leave Event (OOC) to go back at any time."))

// ---------------------------------------------------------------------------
// The loopback messages.

/datum/world_topic/event_arrive
	keyword = "event_arrive"

/datum/world_topic/event_arrive/Run(list/input)
	if(!region_event_world() || !region_event.ready() || input["token"] != region_event.token)
		return list("ok" = 0)
	var/origin = input["origin"]
	if(!istext(origin) || !(origin in shard_group.peers) || region_event_peer(origin))
		return list("ok" = 0)
	var/list/ckeys = null
	try
		ckeys = json_decode(input["ckeys"])
	catch
		ckeys = null
	if(!islist(ckeys) || ckeys.len > 500)
		return list("ok" = 0)
	region_event.load_origins()
	// Older sources send an immediate arrival. A source requesting an offer
	// can carry the ticket to the event without replacing an earlier trip.
	var/ticket = input["offer"]
	if(!isnull(ticket))
		if(!istext(ticket) || length(ticket) != 32 || ckeys.len != 1) return list("ok" = 0)
		var/account = ckeys[1]
		var/slot = ckeys[account]
		var/record = region_event.arrival_record(account, origin, slot)
		if(!record) return list("ok" = 0)
		var/list/offer = list("ticket" = ticket, "home" = origin, "slot" = islist(record) ? record["slot"] : null)
		if(input["tracks_reclaim"] in list(1, "1")) offer["tracked"] = TRUE
		region_event.offered_arrivals[account] = offer
		region_event.save_origins()
		return list("ok" = 1, "trip" = ticket)
	for(var/account in ckeys)
		if(istext(account))
			region_event.remember_origin(account, origin, ckeys[account])
	region_event.save_origins()
	return list("ok" = 1)

/datum/world_topic/event_stash_status
	keyword = "event_stash_status"

/datum/world_topic/event_stash_status/Run(list/input)
	if(region_event_world() || !region_event_peer(input["event"]) || !region_event.ready() || input["token"] != region_event.token)
		return list("ok" = 0)
	if(map_storage.character_recovery_unready()) return list("ok" = 1, "ready" = 0)
	var/obj/structure/event_stash/S = event_stash_of(input["owner"])
	var/receipt = input["receipt"]
	if(!S || S.event_region != input["event"] || !S.body()) return list("ok" = 1, "ready" = 1)
	if(S.trip_ticket != input["trip"])
		// Historical checkpoints without a departure ID cannot disprove a verified return.
		if(receipt && input["trip"] && !S.trip_ticket && !S.return_receipt) return list("ok" = 1, "ready" = 0)
		return list("ok" = 1, "ready" = 1)
	var/proof = S.trip_ticket ? S.trip_ticket : S.return_receipt
	if(receipt && !proof) return list("ok" = 1, "ready" = 0)
	if(receipt && receipt != proof) return list("ok" = 1, "ready" = 1)
	S.return_receipt = proof ? proof : event_link_ticket(S.owner_ckey)
	return list("ok" = 1, "ready" = 1, "receipt" = S.return_receipt)

/datum/world_topic/event_reclaimed
	keyword = "event_reclaimed"

/datum/world_topic/event_reclaimed/Run(list/input)
	if(!region_event_world() || !region_event.ready() || input["token"] != region_event.token)
		return list("ok" = 0)
	region_event.load_origins()
	var/owner = input["owner"]
	var/account = owner_key_account(owner)
	var/list/record = region_event.origins[account]
	if(islist(record) && record["home"] == input["home"] && owner_key_for(account, record["slot"]) == owner && record["receipt"] && record["receipt"] == input["receipt"])
		region_event.forget_origin(account)
	return list("ok" = 1)

/datum/world_topic/event_return
	keyword = "event_return"

/datum/world_topic/event_return/Run(list/input)
	if(!shard_group.enabled || region_event_world() || !region_event.ready() || input["token"] != region_event.token)
		return list("ok" = 0)
	var/mode = input["mode"]
	if(!(mode in list(EVENT_RETURN_SPOT, EVENT_RETURN_BED)))
		return list("ok" = 0)
	var/list/ckeys = null
	try
		ckeys = json_decode(input["ckeys"])
	catch
		ckeys = null
	if(!islist(ckeys) || ckeys.len > 500)
		return list("ok" = 0)
	// Older event worlds sent account names only. They can link the player home,
	// but cannot identify which character should receive a new return setting.
	var/event = input["event"]
	var/ticket = input["offer"]
	if(!isnull(ticket) && (!istext(ticket) || length(ticket) != 32 || ckeys.len != 1)) return list("ok" = 0)
	var/attempt = input["attempt"]
	if(istext(attempt)) attempt = text2num(attempt)
	if(ticket && (!isnum(attempt) || attempt < 1 || attempt != round(attempt))) return list("ok" = 0)
	var/list/found = list()
	for(var/account in ckeys)
		var/obj/structure/event_stash/S = istext(account) ? event_stash_of(account) : null
		if(!istext(event) || !S || S.event_region != event || S.trip_ticket != input["trip"]) continue
		if(ticket)
			// A delayed note cannot supersede a later choice or re-arm a used ticket.
			if(attempt <= S.return_sequence) continue
			S.return_sequence = attempt
			S.return_ticket = ticket
			S.offered_return_mode = mode
		else
			// Legacy peers can still set the mode of a matching legacy stash.
			if(S.return_sequence) continue
			S.return_mode = mode
			S.return_ticket = null
			S.offered_return_mode = null
		found += account
	return list("ok" = 1, "found" = found)

/hook/startup/proc/region_event_startup()
	region_event.configure()
	return TRUE

#undef EVENT_ORIGINS_FILE
#undef EVENT_RETURN_SPOT
#undef EVENT_RETURN_BED

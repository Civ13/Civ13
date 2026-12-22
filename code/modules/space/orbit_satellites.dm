// ============================================================
// Satellites in orbit (docs/orbit-drift.md)
// ------------------------------------------------------------
// A satellite launched from a ground world (satellites.dm) is still recorded
// in its ground station there, and now also flies up to the orbit world as a
// real object: a "freight" payload with a "satellite" field and no cargo
// (orbit_freight.dm). It appears on the arrival plane, facing the world below
// (south, ORBIT_SATELLITE_AIM), and floats on the free heading and drift core
// (orbit_drift.dm).
//
// Pointing: a satellite serves its ground station only while its heading is
// within ORBIT_SATELLITE_SLACK degrees of its aim and it is not spinning.
// The orbit world tells the other worlds which satellites are off pointing
// (shard status "satellites"); a ground station drops that satellite's
// service until it points again. With no orbit world in the group, or no word
// about it, a satellite counts as pointing, as before.
//
// Knocks: anyone floating beside it can shove it, and a pod that bumps into
// it shoves it too. With its attitude hold on it turns back: 1969 kinds burn
// a unit of RCS propellant per correction (and brake any drift); 2013 kinds
// hold attitude on gyroscopes with no propellant, but cannot brake a drift.
// Only its own party may switch the hold or refill it.
//
// Saved: kind, id, home world, party, heading, propellant and hold. Drift is
// runtime only (orbit_drift.dm). Nothing here is a world.time stamp.
// ============================================================

#define ORBIT_SATELLITE_AIM 180
#define ORBIT_SATELLITE_SLACK 20
#define ORBIT_SATELLITE_TANK 40
#define ORBIT_SATELLITE_SHOVE 12
#define ORBIT_SATELLITE_SHOVE_SPIN 25
#define ORBIT_SATELLITE_HOLD_DELAY 20
#define ORBIT_SATELLITE_ADVERTISED 64

/obj/structure/orbit_satellite
	name = "satellite"
	desc = "A satellite in orbit, solar wings spread, its instruments pointed down at the world below."
	icon = 'icons/obj/orbit_satellites.dmi'
	icon_state = "sat_weather"
	pixel_x = -16
	pixel_y = -16
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/kind = "weather"
	var/sat_id = null
	var/home = null
	var/party = null
	var/propellant = ORBIT_SATELLITE_TANK
	var/hold = TRUE
	var/tmp/hold_timer = null
	var/tmp/next_shove = 0

/obj/structure/orbit_satellite/New()
	..()
	LAZYINITLIST(orbit_satellites)
	orbit_satellites |= src

/obj/structure/orbit_satellite/Destroy()
	if (orbit_satellites)
		orbit_satellites -= src
	if (hold_timer)
		deltimer(hold_timer)
		hold_timer = null
	return ..()

/obj/structure/orbit_satellite/ex_act(severity)
	return

/obj/structure/orbit_satellite/after_load()
	..()
	set_kind(kind)
	orbit_heading_drawn()
	// Saved mid-turn it loads at rest, still off pointing: its hold takes over again.
	if (!pointing())
		hold_soon()

/// Sets the satellite's kind, name and sprite.
/obj/structure/orbit_satellite/proc/set_kind(new_kind)
	var/list/info = satellite_kinds()[new_kind]
	if (!info)
		return FALSE
	kind = new_kind
	name = info[1]
	icon_state = "sat_[kind == "navigation" ? "nav" : kind]"
	return TRUE

/// Returns TRUE when this kind holds attitude on gyroscopes (2013 and later).
/obj/structure/orbit_satellite/proc/gyroscopic()
	var/list/info = satellite_kinds()[kind]
	return info && info[2] >= 8

/// Returns TRUE when it points at the world within the slack and is not spinning.
/obj/structure/orbit_satellite/proc/pointing()
	if (abs(orbit_heading_delta(orbit_heading, ORBIT_SATELLITE_AIM)) > ORBIT_SATELLITE_SLACK)
		return FALSE
	return !orbit_body_drift || abs(orbit_body_drift.spin) < ORBIT_DRIFT_REST

/obj/structure/orbit_satellite/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("It faces [orbit_heading] degrees ([orbit_heading_name(orbit_heading)]). [pointing() ? "Its instruments point at the world below." : "It has swung off pointing: its ground station has lost it."]"))
	to_chat(user, SPAN_NOTICE("Attitude hold: [hold ? "on" : "off"], [gyroscopic() ? "on gyroscopes" : "RCS propellant [round(propellant)]/[ORBIT_SATELLITE_TANK]"]."))
	if (party)
		to_chat(user, SPAN_NOTICE("It answers to [party_train_party_name(party)]."))

/obj/structure/orbit_satellite/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents && !gyroscopic())
		if (party && !party_train_may_board(user, party))
			to_chat(user, SPAN_WARNING("Its filler cap is locked to [party_train_party_name(party)]."))
			return
		var/amount = min(ORBIT_SATELLITE_TANK - propellant, W.reagents.get_reagent_amount("rocket_propellant"))
		if (amount <= 0)
			to_chat(user, SPAN_WARNING(propellant >= ORBIT_SATELLITE_TANK ? "\The [src]'s tank is full." : "\The [src] takes only rocket propellant."))
			return
		W.reagents.remove_reagent("rocket_propellant", amount)
		propellant += amount
		to_chat(user, SPAN_NOTICE("You top up \the [src]'s RCS tank ([round(propellant)]/[ORBIT_SATELLITE_TANK])."))
		hold_soon()
		return
	return ..()

/obj/structure/orbit_satellite/attack_hand(mob/living/human/user)
	if (!istype(user) || !user.client || !orbit_world())
		return
	var/own = !party || party_train_may_board(user, party)
	var/list/options = list("Shove it")
	if (own)
		options = list("Point it at the world", hold ? "Switch the attitude hold off" : "Switch the attitude hold on", "Shove it")
	options += "Cancel"
	var/choice = WWinput(user, "\The [src] faces [orbit_heading_name(orbit_heading)][pointing() ? ", pointing at the world" : ", off pointing"].", capitalize(name), "Cancel", options)
	if (!choice || choice == "Cancel" || QDELETED(src) || !within_reach(user, src) || user.incapacitated())
		return
	switch (choice)
		if ("Point it at the world")
			to_chat(user, SPAN_NOTICE(correct(TRUE) ? "\The [src]'s thrusters puff as it swings back to point at the world." : "\The [src] cannot turn: [gyroscopic() ? "its gyroscopes are spinning down" : "its RCS tank is empty"]."))
		if ("Switch the attitude hold off", "Switch the attitude hold on")
			hold = !hold
			to_chat(user, SPAN_NOTICE("Attitude hold [hold ? "on" : "off"]."))
			if (hold)
				hold_soon()
		if ("Shove it")
			if (world.time < next_shove)
				return
			next_shove = world.time + 10
			var/heading = dir2angle(get_dir(user, src))
			knock(ORBIT_SATELLITE_SHOVE, isnum(heading) ? heading : user.dir, pick(-1, 1) * ORBIT_SATELLITE_SHOVE_SPIN)
			user.visible_message(SPAN_WARNING("[user] shoves \the [src], setting it turning."))
			log_game("Orbit satellite: [key_name(user)] shoved the [kind] satellite [sat_id] of [party].")

/// Knocks the satellite: px px/s toward heading and spin deg/s. Its hold answers shortly after.
/obj/structure/orbit_satellite/proc/knock(px, heading, spin)
	var/datum/vehicle_offset/drift/D = drift_body()
	if (isnum(px) && px > 0)
		D.push(px, heading)
	if (isnum(spin) && spin)
		D.heading_float = orbit_heading
		D.twist(spin)
	hold_soon()

/// Takes a knock from something drifting into it at speed px/s from direction dir.
/obj/structure/orbit_satellite/proc/rammed(speed, dir)
	knock(max(ORBIT_SATELLITE_SHOVE, speed / 2), dir2angle(dir), pick(-1, 1) * ORBIT_SATELLITE_SHOVE_SPIN)
	visible_message(SPAN_WARNING("\The [src] is knocked spinning."))

/// Schedules an attitude correction.
/obj/structure/orbit_satellite/proc/hold_soon()
	if (!hold || hold_timer)
		return
	hold_timer = addtimer(CALLBACK(src, PROC_REF(hold_step)), ORBIT_SATELLITE_HOLD_DELAY, TIMER_STOPPABLE)

/// The timed attitude correction.
/obj/structure/orbit_satellite/proc/hold_step()
	hold_timer = null
	if (!hold || QDELETED(src))
		return
	correct(FALSE)

/// Corrects the satellite's attitude back to its aim. Returns TRUE when it could.
/obj/structure/orbit_satellite/proc/correct(by_hand)
	var/datum/vehicle_offset/drift/D = drift_body()
	var/delta = orbit_heading_delta(orbit_heading, ORBIT_SATELLITE_AIM)
	var/drifting = D.speed() >= ORBIT_DRIFT_REST
	if (!delta && abs(D.spin) < ORBIT_DRIFT_REST && (gyroscopic() || !drifting))
		return TRUE
	if (!gyroscopic())
		if (propellant < 1)
			return FALSE
		propellant = max(0, propellant - 1)
		if (drifting)
			D.brake(D.speed())
	D.stop_spin()
	D.heading_float = orbit_heading
	if (delta)
		D.turn_by(delta, ORBIT_DRIFT_TURN_RATE)
	return TRUE

/obj/structure/orbit_satellite/orbit_drift_bumped(dir, speed)
	hold_soon()

/obj/structure/orbit_satellite/orbit_drift_stopped()
	if (hold && !pointing())
		hold_soon()

// ---------------------------------------------------------------- arrival

// Every satellite in this orbit (lazy: the global initialiser is full).
var/global/list/orbit_satellites = null

/// Returns a clear open-space turf in the arrival lot for a new satellite, or null.
/proc/orbit_satellite_site()
	var/lot = orbit_arrival_lot()
	var/size = orbit_lot_size()
	for (var/i in 1 to 40)
		var/turf/T = orbit_lot_turf(lot, rand(8, size - 8), rand(8, size - 8))
		if (!istype(T, /turf/floor/space/orbit) || !orbit_clear_of_seams(T, 2))
			continue
		var/clear = TRUE
		for (var/turf/N in range(2, T))
			if (!istype(N, /turf/floor/space/orbit))
				clear = FALSE
				break
			for (var/atom/movable/A in N) // any storey: a satellite needs clear space above and below
				if (A.density || istype(A, /obj/structure))
					clear = FALSE
					break
			if (!clear)
				break
		if (clear)
			return T
	return null

/// Builds the satellite a launch payload P carries. Returns it, or null.
/proc/orbit_satellite_arrive(list/P)
	if (!orbit_world() || !islist(P) || !istext(P["satellite"]))
		return null
	for (var/obj/structure/orbit_satellite/S in orbit_satellites)
		if (S.sat_id == P["id"])
			return S
	var/turf/T = orbit_satellite_site()
	if (!T)
		log_game("Orbit satellite: no room on the arrival plane for [P["satellite"]] satellite [P["id"]].")
		return null
	var/obj/structure/orbit_satellite/S = new(T)
	S.set_kind(P["satellite"])
	S.sat_id = P["id"]
	S.home = P["from"]
	S.party = P["party"]
	S.set_orbit_heading(ORBIT_SATELLITE_AIM)
	S.visible_message(SPAN_NOTICE("\A [S] coasts in from below and spreads its solar wings."))
	log_game("Orbit satellite: [S.kind] satellite [S.sat_id] of [S.party] from [S.home] reached orbit at [T.x],[T.y],[T.z].")
	return S

// ---------------------------------------------------------------- status

// What the orbit world tells the other worlds: each satellite and whether it points.
/// Returns the list of satellites and their pointing state to advertise.
/proc/orbit_satellite_advertisements()
	. = list()
	if (!orbit_world())
		return
	for (var/obj/structure/orbit_satellite/S in orbit_satellites)
		if (length(.) >= ORBIT_SATELLITE_ADVERTISED)
			break
		if (QDELETED(S) || !orbit_satellite_valid_id(S.sat_id))
			continue
		. += list(list("id" = S.sat_id, "ok" = S.pointing() ? 1 : 0))

/// Returns TRUE when id looks like a satellite id.
/proc/orbit_satellite_valid_id(id)
	return istext(id) && length(id) && length(id) <= 64 && !findtext(id, "\"")

/// Returns a sanitised copy of a peer's satellite advertisements.
/proc/orbit_satellite_clean_advertisements(list/records)
	. = list()
	if (!islist(records) || records.len > ORBIT_SATELLITE_ADVERTISED)
		return
	for (var/list/entry in records)
		if (!orbit_satellite_valid_id(entry["id"]))
			continue
		. += list(list("id" = entry["id"], "ok" = entry["ok"] ? 1 : 0))

/// Returns TRUE when an orbit world says satellite id is off pointing.
/proc/satellite_off_pointing(id)
	if (!orbit_satellite_valid_id(id) || !shard_group)
		return FALSE
	for (var/peer_id in shard_group.peers)
		var/list/peer = shard_group.peers[peer_id]
		if (!islist(peer) || !islist(peer["satellites"]))
			continue
		for (var/list/entry in peer["satellites"])
			if (entry["id"] == id)
				return !entry["ok"]
	return FALSE

/// Flies a satellite of kind for party up to the orbit world destination and records its id on ground station G. Returns TRUE when it went.
/proc/orbit_satellite_send_up(obj/structure/satellite_station/G, kind, party, destination, turf/T, by)
	if (!G || !T || !shard_group || !shard_group.enabled || !istext(destination) || !shard_group.peers[destination] || !transfer_bridge)
		return FALSE
	if (!party_train_valid_party(party) || !satellite_kinds()[kind] || kind == "survey")
		return FALSE
	var/id = orbit_satellite_new_id(kind)
	var/list/P = list("v" = 1, "kind" = "freight", "id" = id, "party" = party, "from" = shard_group.region, "at" = list(T.x, T.y, T.z), "cargo" = list(), "satellite" = kind)
	if (by)
		P["by"] = by
	var/payload = json_encode(P)
	if (!orbit_freight_decode(payload))
		return FALSE
	if (!transfer_bridge.begin_escrow(destination, list(payload), TRUE))
		log_game("Orbit satellite: the flight network refused [kind] satellite [id]; it stays a ground record only.")
		return FALSE
	if (QDELETED(G))
		return TRUE
	LAZYSET(G.sat_ids, kind, id)
	return TRUE

/// Returns a new satellite id for a launch from this world.
/proc/orbit_satellite_new_id(kind)
	return copytext("sat-[shard_group ? shard_group.region : "local"]-[kind]-[rand(100000, 999999)][rand(100000, 999999)]", 1, 65)

#undef ORBIT_SATELLITE_TANK
#undef ORBIT_SATELLITE_SHOVE
#undef ORBIT_SATELLITE_SHOVE_SPIN
#undef ORBIT_SATELLITE_HOLD_DELAY
#undef ORBIT_SATELLITE_ADVERTISED
#undef ORBIT_SATELLITE_AIM
#undef ORBIT_SATELLITE_SLACK

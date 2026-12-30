// Roads between the raid maps. The server runs one raid map at a time, so a
// raider who takes a road goes home with what they carry and waits for the
// next round. The road they took is kept in the profile as "travel", a list
// with the map they left ("from") and the one they are going to ("to"). Their
// next raid on that map starts at the road back, with their finds still found.

/// Returns the raid maps a road can lead to, each with its name.
/proc/extraction_road_maps()
	var/static/list/maps = list(
		MAP_EXTRACTION_SURVIVAL = "Industrial District",
		MAP_EXTRACTION_CITY = "Modern City",
		MAP_EXTRACTION_MALL = "Interchange Mall",
		MAP_EXTRACTION_FACTORY = "Factory",
		MAP_EXTRACTION_CUSTOMS = "Customs",
		MAP_EXTRACTION_WOODS = "Woods",
		MAP_EXTRACTION_RESERVE = "Reserve",
		MAP_EXTRACTION_LABS = "The Lab")
	return maps

/// Returns TRUE when profile P has no journey recorded, or a well formed one.
/proc/extraction_travel_valid(list/P)
	var/list/travel = P["travel"]
	if (isnull(travel)) return TRUE
	return islist(travel) && travel.len == 2 && extraction_road_maps()[travel["to"]] && extraction_road_maps()[travel["from"]] && travel["to"] != travel["from"]

/// Returns the map profile P is travelling from when this map is where they are going, or null.
/proc/extraction_travelled_from(list/P, map_id)
	var/list/travel = P["travel"]
	return islist(travel) && travel["to"] == map_id ? travel["from"] : null

/datum/extraction_session
	/// The map this raider came from by road on their current raid, if any.
	var/tmp/came_from

/obj/map_metadata/extraction_survival
	/// How many raiders took the road to each map this round.
	var/tmp/list/travellers

/obj/effect/extraction_exit/road
	name = "road out of the district"
	desc = "Leave on foot for another raid map. You wait at home with what you carry until that map is open."
	icon_state = "direction"
	players_only = TRUE
	/// The map this road leads to.
	var/destination_map = MAP_EXTRACTION_MALL
	New()
		..()
		name = "road to [extraction_road_maps()[destination_map]]"
	eligible(mob/living/human/H)
		return ..() && H.extraction_session.came_from != destination_map
	condition()
		return "Your next raid can start there."
	refusal(mob/living/human/H)
		. = ..()
		if (. && available() && H.extraction_session?.came_from == destination_map) return "You came this way. Leave by another way out."
	used_by(mob/living/human/H)
		var/obj/map_metadata/extraction_survival/M = map
		M.travel_by(H, src)

/// Records that H left by road E, and counts them towards the next map. Returns FALSE when it can't be saved.
/obj/map_metadata/extraction_survival/proc/travel_by(mob/living/human/H, obj/effect/extraction_exit/road/E)
	var/datum/extraction_session/S = H.extraction_session
	var/list/candidate = S?.copy_profile()
	if (!candidate || E.destination_map == ID) return FALSE
	candidate["travel"] = list("from" = ID, "to" = E.destination_map)
	if (!S.commit(candidate)) return FALSE
	LAZYINITLIST(travellers)
	travellers[E.destination_map]++
	to_chat(H, "You are on the way to [extraction_road_maps()[E.destination_map]]. If your next raid is there, you arrive by this road and what you found still counts as found in a raid. The next round goes there unless raiders vote for another map or more of them take another road.")
	return TRUE

/// Returns where a raider coming from the map called from arrives: beside the road back there, or null.
/obj/map_metadata/extraction_survival/proc/road_arrival_turf(from)
	if (!from) return null
	for (var/obj/effect/extraction_exit/road/E in extraction_exits())
		if (E.destination_map != from || !mission_z(E.z)) continue
		for (var/turf/T in range(1, E))
			if (T != E.loc && !is_blocked_turf(T)) return T

/// Returns the next round's map: the one voted for, or the one most raiders took a road to, or null.
/obj/map_metadata/extraction_survival/proc/chosen_next_map()
	if (next_map_id) return next_map_id
	var/most = 0
	for (var/id in travellers)
		if (travellers[id] > most)
			most = travellers[id]
			. = id

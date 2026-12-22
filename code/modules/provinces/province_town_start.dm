// Starting near a town (docs/provinces.md, "Starting near a town"). Home
// decoration plan, phase 3 (Val, 2026-11-16): new characters choosing where
// to start see the settlements of Village rank or higher and can start near
// one. The draw is other players: nobody is put into a faction, and the
// newcomer arrives as a nomad a short walk outside the settlement.
//
// A town is a held province whose seat (province_ranks.dm) ranks Village,
// Town or City. The start tile is TOWN_START_MIN to TOWN_START_MAX tiles from
// the seat, so it falls outside the settlement and its wall ring, on a tile
// that passes the usual safe-start checks. Nothing is saved: the choice lives
// on the lobby until the character is made.

#define TOWN_START_MIN 44
#define TOWN_START_MAX 60
#define TOWN_START_ATTEMPTS 60
#define TOWN_START_GREET_RANGE 40

// The province this lobby chose to start near, set by faction_start_prompt.
/mob/new_player/var/town_start_choice = null

// The seat of a town that takes starts now, or null.
/// Returns the faction hall that lets players start in town c, or null if the town does not qualify.
/proc/town_start_seat(c)
	var/obj/map_metadata/nomads/N = map
	if (!c || !istype(N) || !N.province_map())
		return null
	var/group = province_holder_of(c)
	if (!group || province_rank_effective(c) < 2)
		return null
	var/obj/structure/faction_hall/seat = province_seat(c, group)
	if (!seat || seat.z != N.new_player_start_z)
		return null
	return seat

// One town's name, e.g. "Town of Rivermen in the Lowlands", or "Town of Newport
// (Rivermen) in the Lowlands" once its faction has named it.
/// Returns the display title of the town in province c, with its rank and holder.
/proc/town_title(c)
	var/datum/province_map/P = map.province_map()
	var/where = P && P.names[c] ? " in the [P.names[c]]" : ""
	var/group = province_holder_of(c)
	var/called = province_group_name(group)
	// The name its faction gave the town the hall stands in (faction_towns.dm).
	var/obj/structure/faction_hall/seat = province_seat(c, group)
	var/own_name = seat ? map.faction_town_name_at(seat.faction, get_turf(seat)) : null
	if (own_name && own_name != called)
		called = "[own_name] ([called])"
	return "[province_rank_name(province_rank_effective(c))] of [called][where]"

// The lobby label for one town, e.g. "Near the Town of Rome in the Lowlands".
/// Returns the lobby label for starting near the town in province c.
/proc/town_start_label(c)
	return "Near the [town_title(c)]"

// Every settlement of Village rank or higher on this land, best rank first,
// for the world heartbeat the Discord bot lists (world.dm). Public facts only:
// the rank, the holder and the province, all shown in the lobby too.
/// Returns up to limit town titles for the lobby, highest rank first.
/proc/town_listing(limit = 8)
	var/list/out = list()
	var/datum/province_map/P = map ? map.province_map() : null
	if (!P)
		return out
	for (var/rank = 4, rank >= 2, rank--)
		for (var/c in map.province_holders())
			if (out.len >= limit)
				return out
			var/group = province_holder_of(c)
			if (!group || province_rank_effective(c) != rank || !province_seat(c, group))
				continue
			out += town_title(c)
	return out

// The heartbeat field: url-encoded titles joined by "&" (no ";" can leak in).
/// Returns the encoded town list as a query string field.
/proc/town_listing_field()
	var/list/encoded = list()
	for (var/title in town_listing())
		encoded += url_encode(title)
	return "towns=[jointext(encoded, "&")]"

// label -> province char, best rank first.
/// Returns the list of towns a new player can choose to start near.
/proc/town_start_choices()
	var/list/choices = list()
	if (!map || !istype(map, /obj/map_metadata/nomads) || !map.province_map())
		return choices
	for (var/rank = 4, rank >= 2, rank--)
		for (var/c in map.province_holders())
			if (province_rank_effective(c) != rank || !town_start_seat(c))
				continue
			var/label = town_start_label(c)
			if (!(label in choices))
				choices[label] = c
	return choices

// A safe start a short walk outside the settlement around seat.
/// Returns a random open turf near the faction hall seat to start on, or null.
/proc/town_start_ground(obj/structure/faction_hall/seat)
	var/obj/map_metadata/nomads/N = map
	if (!istype(N) || !seat)
		return null
	for (var/attempt = 1, attempt <= TOWN_START_ATTEMPTS, attempt++)
		var/angle = rand(0, 359)
		var/distance = rand(TOWN_START_MIN, TOWN_START_MAX)
		var/tx = round(seat.x + distance * cos(angle), 1)
		var/ty = round(seat.y + distance * sin(angle), 1)
		if (tx < 1 || ty < 1 || tx > world.maxx || ty > world.maxy)
			continue
		var/turf/T = locate(tx, ty, seat.z)
		if (T && N.new_player_has_exit(T))
			return T
	return null

// Where this lobby's new character starts if it chose a town. The town is
// checked again here: if it lost its rank or hall the player starts as usual.
/// Returns the starting turf for the town chosen by a lobby player, or null.
/proc/town_start_turf(mob/new_player/lobby)
	if (!istype(lobby))
		return null
	var/c = lobby.town_start_choice
	lobby.town_start_choice = null
	if (!c)
		return null
	var/obj/structure/faction_hall/seat = town_start_seat(c)
	var/turf/T = seat ? town_start_ground(seat) : null
	if (!T)
		to_chat(lobby, SPAN_WARNING("That town no longer takes newcomers. You start on your own instead."))
		return null
	var/label = town_start_label(c)
	var/turf/hall_turf = get_turf(seat)
	to_chat(lobby, SPAN_NOTICE("You start a short walk from the [copytext(label, length("Near the ") + 1)]. Its hall is [signal_fire_bearing(T, hall_turf)]."))
	for (var/client/C in clients)
		var/mob/living/human/H = C.mob
		if (istype(H) && H.stat == CONSCIOUS && H.z == seat.z && get_dist(H, seat) <= TOWN_START_GREET_RANGE)
			to_chat(H, SPAN_NOTICE("<b>A newcomer is on the way to your settlement, arriving [signal_fire_bearing(get_turf(H), T)].</b>"))
	log_game("[key_name(lobby)] starts near the settlement in province [c] at ([T.x],[T.y],[T.z]).")
	return T

#undef TOWN_START_MIN
#undef TOWN_START_MAX
#undef TOWN_START_ATTEMPTS
#undef TOWN_START_GREET_RANGE

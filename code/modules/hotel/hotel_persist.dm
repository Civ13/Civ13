// Persistence and guest profiles for Hotel Delphine.
// Stores profiles, personal rooms, and moderation records as JSON under data/hotel/.

#define HOTEL_DATA_DIR "data/hotel"
#define HOTEL_MAX_FRIENDS 100
#define HOTEL_MAX_SAVED_LOOKS 8

/// Available badges (starter, hotel-earned, and Civ13 crossover).
/proc/hotel_badges()
	var/static/list/badges = null
	if (!badges)
		badges = list(
			"guest" = list("name" = "Guest", "icon" = "key", "desc" = "Checked in at Hotel Delphine.", "source" = "starter"),
			"host" = list("name" = "Room Host", "icon" = "door", "desc" = "Created a personal room.", "source" = "hotel"),
			"decorator" = list("name" = "Decorator", "icon" = "lamp", "desc" = "Arranged furniture in a personal room.", "source" = "hotel"),
			"dancer" = list("name" = "Dance Floor Star", "icon" = "music", "desc" = "Matched a Dance Hall callout.", "source" = "hotel"),
			"gamer" = list("name" = "Table Champion", "icon" = "dice", "desc" = "Won a game of Tic-Tac-Toe.", "source" = "hotel"),
			"veteran" = list("name" = "Civ13 Veteran", "icon" = "star", "desc" = "Earned through Civ13 accolades.", "source" = "civ13"),
			"architect" = list("name" = "Master Builder", "icon" = "trophy", "desc" = "Earned through Civ13 builder accolades.", "source" = "civ13"),
			"patron" = list("name" = "Delphine Patron", "icon" = "crown", "desc" = "Recognized supporter of Civ13.", "source" = "civ13"))
	return badges

/// Safely reads a JSON file into a list, returning an empty list if missing or invalid.
/proc/hotel_load_json(path)
	if (!fexists(path))
		return list()
	var/raw = file2text(path)
	if (!length(raw))
		return list()
	var/decoded = null
	try
		decoded = json_decode(raw)
	catch ()
		return list()
	return islist(decoded) ? decoded : list()

/// Safely writes a list to a JSON file, replacing any previous contents.
/proc/hotel_save_json(path, list/data)
	if (!istext(path) || !length(path))
		return FALSE
	if (fexists(path))
		fdel(path)
	var/encoded = json_encode(data)
	if (!istext(encoded))
		return FALSE
	text2file(encoded, path)
	return TRUE

/// Loads persisted profiles, personal rooms, and moderation state when the hotel opens.
/datum/hotel/proc/load_data()
	var/dir = data_dir || HOTEL_DATA_DIR
	profiles = hotel_load_json("[dir]/profiles.json")
	if (!islist(profiles))
		profiles = list()
	var/list/mod_data = hotel_load_json("[dir]/moderation.json")
	if (islist(mod_data))
		mutes = islist(mod_data["mutes"]) ? mod_data["mutes"] : list()
		bans = islist(mod_data["bans"]) ? mod_data["bans"] : list()
		mod_log = islist(mod_data["log"]) ? mod_data["log"] : list()
	var/list/saved_rooms = hotel_load_json("[dir]/rooms.json")
	if (islist(saved_rooms))
		for (var/room_id in saved_rooms)
			if (rooms[room_id])
				continue
			var/list/rplan = saved_rooms[room_id]
			if (!islist(rplan) || !rplan["owner"])
				continue
			var/datum/hotel_room/R = new /datum/hotel_room(room_id, rplan)
			R.is_public = FALSE
			R.owner = "[rplan["owner"]]"
			R.access = rplan["access"] || "open"
			R.max_guests = isnum(rplan["max_guests"]) ? clamp(round(rplan["max_guests"]), 2, 32) : 16
			R.radio_station = rplan["radio_station"] || "lounge"
			rooms[room_id] = R

/datum/hotel/proc/save_profiles()
	var/dir = data_dir || HOTEL_DATA_DIR
	hotel_save_json("[dir]/profiles.json", profiles)

/datum/hotel/proc/save_rooms()
	var/dir = data_dir || HOTEL_DATA_DIR
	var/list/out = list()
	for (var/room_id in rooms)
		var/datum/hotel_room/R = rooms[room_id]
		if (R.is_public || !R.owner)
			continue
		out[room_id] = R.serialize_plan()
	hotel_save_json("[dir]/rooms.json", out)

/datum/hotel/proc/save_moderation()
	var/dir = data_dir || HOTEL_DATA_DIR
	hotel_save_json("[dir]/moderation.json", list("mutes" = mutes, "bans" = bans, "log" = mod_log))

/// Returns or creates the saved profile record for a Discord player id.
/datum/hotel/proc/profile_of(player)
	player = "[player]"
	var/list/P = profiles[player]
	if (!islist(P))
		P = list(
			"name" = null,
			"outfit" = null,
			"woman" = FALSE,
			"hair" = null,
			"hair_colour" = null,
			"skin" = 0,
			"badge" = "guest",
			"badges_earned" = list("guest"),
			"unlocks" = list(),
			"friends" = list())
		profiles[player] = P
	if (!islist(P["badges_earned"]))
		P["badges_earned"] = list("guest")
	if (!("guest" in P["badges_earned"]))
		P["badges_earned"] += "guest"
	if (!islist(P["unlocks"]))
		P["unlocks"] = list()
	if (!islist(P["friends"]))
		P["friends"] = list()
	if (!islist(P["saved_looks"]))
		P["saved_looks"] = list()
	return P

/// Ensures a profile has a starter look seeded before first check-in so the entry mirror shows their character.
/datum/hotel/proc/ensure_profile_look(player)
	var/list/P = profile_of(player)
	if (!isnum(P["outfit"]))
		var/list/starter = hotel_random_look_spec()
		write_spec_to_profile(P, starter)
		save_profiles()
	return P

/// Writes a normalized look spec into a profile list without touching social/account fields.
/datum/hotel/proc/write_spec_to_profile(list/P, list/spec)
	P["outfit"] = spec["outfit"]
	P["woman"] = !!spec["woman"]
	P["hair"] = spec["hair"]
	P["hair_colour"] = spec["hair_colour"]
	P["hair_design"] = islist(spec["hair_design"]) && length(spec["hair_design"]) == 3 ? spec["hair_design"].Copy() : null
	P["facial_hair"] = spec["facial_hair"] || "Shaved"
	P["facial_colour"] = spec["facial_colour"] || ""
	P["eye_colour"] = spec["eye_colour"] || "#5a4028"
	P["skin"] = spec["skin"]
	P["custom_under"] = spec["custom_under"] || ""
	P["under_fabric"] = spec["under_fabric"] || ""
	P["suit"] = spec["suit"] || ""
	P["shoes"] = spec["shoes"] || ""
	P["head"] = spec["head"] || ""
	P["glasses"] = spec["glasses"] || ""
	P["neck"] = spec["neck"] || ""
	P["neck_colour"] = spec["neck_colour"] || ""
	P["gloves"] = spec["gloves"] || ""
	P["belt"] = spec["belt"] || ""
	P["badge"] = spec["badge"]

/// Updates a player's saved look directly in their profile when they are not yet checked into a room.
/datum/hotel/proc/set_profile_look(player, list/req)
	var/list/P = ensure_profile_look(player)
	var/list/earned = P["badges_earned"]
	var/list/res = hotel_clean_look_spec(hotel_profile_look_spec(P), req, earned, FALSE)
	if (res["error"])
		return res["error"]
	write_spec_to_profile(P, res["spec"])
	save_profiles()
	return null

/// Saves or overwrites a named look in the player's wardrobe closet (up to HOTEL_MAX_SAVED_LOOKS).
/datum/hotel/proc/save_named_look(player, slot_name, list/req)
	var/clean_name = trim(hotel_plain_text(slot_name, 24))
	if (!length(clean_name))
		return "Give your saved look a name."
	var/list/P = ensure_profile_look(player)
	var/list/earned = P["badges_earned"]
	var/datum/hotel_guest/G = guest_of(player)
	var/list/base = G ? G.look_spec() : hotel_profile_look_spec(P)
	var/list/res = hotel_clean_look_spec(base, req, earned, FALSE)
	if (res["error"])
		return res["error"]
	var/list/spec = res["spec"]
	spec -= "drink"
	var/list/saved = P["saved_looks"]
	var/low = lowertext(clean_name)
	for (var/i = 1 to saved.len)
		var/list/entry = saved[i]
		if (islist(entry) && lowertext("[entry["name"]]") == low)
			entry["name"] = clean_name
			entry["look"] = spec
			save_profiles()
			return null
	if (saved.len >= HOTEL_MAX_SAVED_LOOKS)
		return "You can save up to [HOTEL_MAX_SAVED_LOOKS] looks. Delete one first."
	var/list/ids = list()
	for (var/list/entry in saved)
		ids += entry["id"]
	var/number = 1
	while ("look_[number]" in ids)
		number++
	var/slot_id = "look_[number]"
	saved += list(list("id" = slot_id, "name" = clean_name, "look" = spec))
	save_profiles()
	return null

/// Deletes a saved look by id or name from the player's wardrobe closet.
/datum/hotel/proc/delete_named_look(player, target_id)
	target_id = trim("[target_id]")
	if (!length(target_id))
		return "Choose a saved look to delete."
	var/list/P = profile_of(player)
	var/list/saved = P["saved_looks"]
	for (var/i = 1 to saved.len)
		var/list/entry = saved[i]
		if (islist(entry) && (entry["id"] == target_id || lowertext("[entry["name"]]") == lowertext(target_id)))
			saved.Cut(i, i + 1)
			save_profiles()
			return null
	return "Saved look not found."

/// Saves a guest's current look and name into their persistent profile.
/datum/hotel/proc/save_guest_profile(datum/hotel_guest/G)
	if (!G || !G.player)
		return
	var/list/P = profile_of(G.player)
	P["name"] = G.name
	var/list/spec = G.look_spec()
	spec["badge"] = G.badge
	write_spec_to_profile(P, spec)
	save_profiles()

/// Applies a saved profile to a guest on entry. Returns TRUE if a saved look was applied.
/datum/hotel/proc/apply_profile(datum/hotel_guest/G)
	var/list/P = profile_of(G.player)
	G.badge = (P["badge"] == null || P["badge"] == "") ? null : ((P["badge"] in P["badges_earned"]) ? P["badge"] : "guest")
	if (!isnum(P["outfit"]))
		return FALSE
	var/list/outfits = hotel_outfits()
	var/o = round(P["outfit"])
	if (o < 1 || o > outfits.len)
		return FALSE
	var/list/spec = hotel_profile_look_spec(P)
	G.apply_look_spec(spec)
	G.badge = spec["badge"]
	return TRUE

/// Grants a badge (and any linked unlocks) to a player.
/datum/hotel/proc/grant_badge(player, badge_id)
	var/list/all_badges = hotel_badges()
	if (!(badge_id in all_badges))
		return FALSE
	var/list/P = profile_of(player)
	var/changed = FALSE
	if (!(badge_id in P["badges_earned"]))
		P["badges_earned"] += badge_id
		changed = TRUE
	if (badge_id == "architect" && !("trophy_case" in P["unlocks"]))
		P["unlocks"] += "trophy_case"
		changed = TRUE
	if (changed)
		save_profiles()
	return changed

/// Syncs optional Civ13 accolades passed by the host bridge on enter.
/datum/hotel/proc/sync_accolades(player, list/accolades)
	if (!islist(accolades) || !accolades.len)
		return
	for (var/acc in accolades)
		var/key = lowertext("[acc]")
		if (key in list("veteran", "civ13_veteran", "long_service"))
			grant_badge(player, "veteran")
		else if (key in list("architect", "builder", "master_builder"))
			grant_badge(player, "architect")
		else if (key in list("patron", "supporter", "donor"))
			grant_badge(player, "patron")

/// Returns a player's profile payload for hotel_read(what="profile").
/datum/hotel/proc/profile_view(player)
	var/list/P = ensure_profile_look(player)
	var/list/spec = hotel_profile_look_spec(P)
	var/preview_id = ensure_look(spec)
	var/rem = mute_remaining(player)
	return list(
		"player" = "[player]",
		"name" = P["name"],
		"outfit" = spec["outfit"],
		"woman" = !!spec["woman"],
		"hair" = spec["hair"],
		"hair_colour" = spec["hair_colour"],
		"hair_design" = spec["hair_design"],
		"facial_hair" = spec["facial_hair"],
		"facial_colour" = spec["facial_colour"],
		"eye_colour" = spec["eye_colour"],
		"skin" = spec["skin"],
		"custom_under" = spec["custom_under"],
		"under_fabric" = spec["under_fabric"],
		"suit" = spec["suit"],
		"shoes" = spec["shoes"],
		"head" = spec["head"],
		"glasses" = spec["glasses"],
		"neck" = spec["neck"],
		"neck_colour" = spec["neck_colour"],
		"gloves" = spec["gloves"],
		"belt" = spec["belt"],
		"badge" = spec["badge"],
		"preview_id" = preview_id,
		"saved_looks" = P["saved_looks"],
		"badges_earned" = P["badges_earned"],
		"unlocks" = P["unlocks"],
		"friends" = P["friends"],
		"muted_until" = rem > 0 ? world.realtime + rem * 10 : 0,
		"banned" = is_banned(player))

/// Adds a friend by player id or active guest id. Returns error text or null.
/datum/hotel/proc/friend_add(player, target)
	var/target_player = resolve_player_id(target)
	if (!target_player)
		return "Guest not found."
	if (target_player == "[player]")
		return "You can't add yourself as a friend."
	var/list/P = profile_of(player)
	var/list/F = P["friends"]
	if (target_player in F)
		return null
	if (F.len >= HOTEL_MAX_FRIENDS)
		return "Your friends list is full."
	F += target_player
	save_profiles()
	return null

/// Removes a friend by player id or active guest id.
/datum/hotel/proc/friend_remove(player, target)
	var/target_player = resolve_player_id(target) || "[target]"
	var/list/P = profile_of(player)
	var/list/F = P["friends"]
	if (target_player in F)
		F -= target_player
		save_profiles()
	return null

/// Returns friend list with live online status and current room.
/datum/hotel/proc/friends_view(player)
	var/list/P = profile_of(player)
	var/list/out = list()
	for (var/fid in P["friends"])
		var/datum/hotel_guest/G = guest_of(fid)
		var/list/FP = profiles[fid]
		var/fname = G ? G.name : (islist(FP) && FP["name"] ? FP["name"] : fid)
		out += list(list(
			"player" = fid,
			"name" = fname,
			"online" = !!G,
			"room_id" = G?.room?.id,
			"room_name" = G?.room?.plan?["name"]))
	return list("friends" = out)

/// Resolves a guest id, Discord player id, or active guest name (case-insensitive) to a Discord player id.
/datum/hotel/proc/resolve_player_id(target)
	target = "[target]"
	if (!length(target))
		return null
	var/datum/hotel_guest/G = guests[target]
	if (G)
		return G.player
	G = guest_of(target)
	if (G)
		return G.player
	var/low = lowertext(target)
	for (var/gid in guests)
		var/datum/hotel_guest/other = guests[gid]
		if (other && lowertext(other.name) == low)
			return other.player
	if (profiles[target])
		return target
	return null

#undef HOTEL_DATA_DIR
#undef HOTEL_MAX_FRIENDS
#undef HOTEL_MAX_SAVED_LOOKS

// Homes on streamed ground (streamed_ground.dm): a safehouse stays loaded while
// anyone who lives there is online, wherever they are and whether or not they
// move, so what works in it goes on working. It unloads like other ground
// after the last of them has gone.
//
// Players claim and share one on the HOME page (code/modules/mfd/home_mfd.dm);
// a mode may also hand them out with set_home() and drop_home(). Homes are kept
// in <folder>/homes.json. A claimed one is free again when nobody who lives
// there has been online for the map's streamed_home_days. Living there opens no
// door: that is for keys and locks.

/obj/map_metadata
	/// Real days a claimed safehouse is kept while nobody who lives there comes online. Time the server is down does not count. 0 for always.
	var/streamed_home_days = 7

/datum/ground_home
	/// Its corner tiles.
	var/x1
	var/y1
	var/x2
	var/y2
	/// Ckeys of everyone who lives there.
	var/list/people
	/// Ckey of whoever claimed it and may share it or give it up. Null for a home the mode handed out.
	var/keeper
	/// Ckey -> the name the others who live there read.
	var/list/names = list()
	/// Ckey -> what they call the one who asked them to live there. Not written down.
	var/list/asked = list()
	/// Minutes the server has been up since anyone who lives there was online.
	var/away = 0

/datum/streamed_ground
	/// ground_minute() up to which the homes' away has been counted.
	var/homes_counted = null
	/// Name -> /datum/ground_home.
	var/list/homes = list()
	/// world.time to try writing the homes down again, or 0 when they are.
	var/homes_retry_at = 0

/// Keeps the ground from x1, y1 to x2, y2 loaded while any of people (ckeys) is online. A home that has that name already is moved and keeps the rest. Returns FALSE when it is off the map or too large. It holds from now on; write_homes() is tried again until the disk takes it.
/datum/streamed_ground/proc/set_home(name, x1, y1, x2, y2, list/people)
	if (!istext(name) || !length(people) || min(x1, x2) < 1 || min(y1, y2) < 1 || max(x1, x2) > width || max(y1, y2) > height)
		return FALSE
	if (abs(x2 - x1) >= GROUND_HOME_MAX || abs(y2 - y1) >= GROUND_HOME_MAX)
		return FALSE
	var/datum/ground_home/H = homes[name] || new /datum/ground_home
	H.x1 = min(x1, x2)
	H.y1 = min(y1, y2)
	H.x2 = max(x1, x2)
	H.y2 = max(y1, y2)
	H.people = people.Copy()
	homes[name] = H
	write_homes()
	return TRUE

/// Forgets the home of that name.
/datum/streamed_ground/proc/drop_home(name)
	homes -= name
	write_homes()

/// Returns the name of the home tile x, y belongs to, or null.
/datum/streamed_ground/proc/home_at(x, y)
	for (var/name in homes)
		var/datum/ground_home/H = homes[name]
		if (x >= H.x1 && x <= H.x2 && y >= H.y1 && y <= H.y2)
			return name

/// Returns the name of the home person (a ckey) lives in, or null.
/datum/streamed_ground/proc/home_of(person)
	for (var/name in homes)
		var/datum/ground_home/H = homes[name]
		if (person in H.people)
			return name

/// Returns TRUE when any claimed or assigned safehouse currently has a resident online.
/datum/streamed_ground/proc/has_online_homes()
	if (!homes.len)
		return FALSE
	var/list/online = extra_online.Copy()
	for (var/client/C in clients)
		online[C.ckey] = TRUE
	for (var/mob/M in agent_characters)
		var/datum/agent_character/discord/play = discord_play_session(M)
		if (play)
			online[owner_key_account(play.owner)] = TRUE
	if (!online.len)
		return FALSE
	for (var/name in homes)
		if (home_wanted(homes[name], online))
			return TRUE
	return FALSE

/// Returns TRUE when anyone who lives in H is connected.
/datum/streamed_ground/proc/home_wanted(datum/ground_home/H, list/online)
	for (var/person in H.people)
		if (online[person])
			return TRUE
	return FALSE

/// Counts how long nobody has been online for each claimed home, and frees those left for the map's streamed_home_days.
/datum/streamed_ground/proc/count_away(list/online)
	var/now = ground_minute()
	var/passed = isnull(homes_counted) ? 0 : now - homes_counted
	homes_counted = now
	if (passed <= 0)
		return
	var/note = FALSE
	for (var/name in homes.Copy())
		var/datum/ground_home/H = homes[name]
		if (!H.keeper || home_wanted(H, online))
			continue
		var/before = H.away
		H.away = before + passed
		if (map.streamed_home_days && H.away >= map.streamed_home_days * 1440)
			homes -= name
			log_game("Streamed ground: the safehouse at [name], kept by [H.keeper], is free again: nobody came for [map.streamed_home_days] days.")
			note = TRUE
		// Written down by the hour.
		else if (round(H.away / 60) != round(before / 60))
			note = TRUE
	if (note)
		write_homes()

/// Marks the squares of homes in use as wanted. Those not loaded go into missing, behind everything a visitor needs.
/datum/streamed_ground/proc/mark_homes(list/missing)
	if (!homes.len)
		homes_counted = null
		return
	var/list/online = extra_online.Copy()
	for (var/client/C in clients)
		online[C.ckey] = TRUE
	for (var/mob/M in agent_characters)
		var/datum/agent_character/discord/play = discord_play_session(M)
		if (play)
			online[owner_key_account(play.owner)] = TRUE
	count_away(online)
	for (var/name in homes)
		var/datum/ground_home/H = homes[name]
		if (!home_wanted(H, online))
			continue
		if (H.away)
			// Whatever was written down for it goes too.
			var/known = H.away >= 60
			H.away = 0
			if (known)
				write_homes()
		for (var/cx = round((H.x1 - 1) / GROUND_SQUARE) to round((H.x2 - 1) / GROUND_SQUARE))
			for (var/cy = round((H.y1 - 1) / GROUND_SQUARE) to round((H.y2 - 1) / GROUND_SQUARE))
				var/key = "[cx],[cy]"
				var/datum/ground_square/S = squares[key]
				if (S && !S.clearing)
					S.wanted_at = world.time
					// What works in a home changes it with nobody near.
					if (S.ready && !S.prints && isnull(unprinted[S]))
						unprinted[S] = GROUND_TOUCH_RANGE
				else if (isnull(missing[key]))
					missing[key] = GROUND_KEEP_RANGE

/// Writes down the homes. Returns FALSE when the disk refuses; work() and write_all() then try again.
/datum/streamed_ground/proc/write_homes()
	var/list/data = list()
	for (var/name in homes)
		var/datum/ground_home/H = homes[name]
		data[name] = list(H.x1, H.y1, H.x2, H.y2, H.people, H.keeper, H.names, H.away)
	var/path = "[folder]homes.json"
	fdel("[path].new")
	if (!text2file(json_encode(data), "[path].new") || !fcopy("[path].new", path))
		log_game("Streamed ground: [path] could not be written; it is tried again in a minute.")
		homes_retry_at = world.time + 1 MINUTES
		return FALSE
	fdel("[path].new")
	homes_retry_at = 0
	return TRUE

/datum/streamed_ground/proc/read_homes()
	var/path = "[folder]homes.json"
	for (var/name in list(path, "[path].new"))
		if (!fexists(name))
			continue
		var/list/data = null
		try
			data = json_decode(file2text(name))
		catch
			data = null
		if (!islist(data))
			log_game("Streamed ground: [name] cannot be read.")
			continue
		for (var/home in data)
			var/list/L = data[home]
			var/datum/ground_home/H = new
			H.x1 = L[1]
			H.y1 = L[2]
			H.x2 = L[3]
			H.y2 = L[4]
			H.people = L[5]
			if (L.len >= 7)
				H.keeper = L[6]
				H.names = L[7]
			if (L.len >= 8)
				H.away = L[8]
			homes[home] = H
		return

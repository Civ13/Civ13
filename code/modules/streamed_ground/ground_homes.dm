// Homes on streamed ground (streamed_ground.dm): a safehouse stays loaded while
// anyone who lives there is online, wherever they are and whether or not they
// move, so what works in it goes on working. It unloads like other ground
// after the last of them has gone.
//
// Players claim and share one on the HOME page (code/modules/mfd/home_mfd.dm);
// a mode may also hand them out with set_home() and drop_home(). Homes are kept
// in <folder>/homes.json. Living there opens no door: that is for keys and locks.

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

/datum/streamed_ground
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

/// Returns TRUE when anyone who lives in H is connected.
/datum/streamed_ground/proc/home_wanted(datum/ground_home/H, list/online)
	for (var/person in H.people)
		if (online[person])
			return TRUE
	return FALSE

/// Marks the squares of homes in use as wanted. Those not loaded go into missing, behind everything a visitor needs.
/datum/streamed_ground/proc/mark_homes(list/missing)
	if (!homes.len)
		return
	var/list/online = extra_online.Copy()
	for (var/client/C in clients)
		online[C.ckey] = TRUE
	for (var/name in homes)
		var/datum/ground_home/H = homes[name]
		if (!home_wanted(H, online))
			continue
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
		data[name] = list(H.x1, H.y1, H.x2, H.y2, H.people, H.keeper, H.names)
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
			homes[home] = H
		return

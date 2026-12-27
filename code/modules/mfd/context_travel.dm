// ============================================================
// The context display's TRAVEL page (docs/vehicle-mfd.md "Context display")
// ------------------------------------------------------------
// On foot and not in a closed room, the context display (context_mfd.dm)
// shows where the character is going and what is around them:
//
// - heading, the land and its region, the season and time of day;
// - the ground underfoot and the kinds of ground in sight around it;
// - the sky as the almanac reads it (open or sheltered, the weather, the
//   wind and where it comes from, the outlook) and how the air feels;
// - their own marks, and with a radio the marks their group shares (spots and
//   rally points, cmss13_marks.dm); their click-to-move walk in progress, and
//   the edges of this land that lead on to another;
// - the places they chose to remember (their house, a camp), so they can find
//   the way back;
// - their own finds: what the prospector's kit, a seismic survey, an oil seep
//   or foraging actually told them (field_finds below), newest first.
//
// It shows only what the character already knows or can see from where they
// stand: never a field they have not sampled or ground they cannot see, and
// never what other people know unless their gear tells them. Equipment turns
// the rough words into numbers: a compass gives distances in metres, a
// thermometer the air temperature, a radio the marks other people share and
// who made them. Without them the page says "close", "a way off", "cold".
// The finds and remembered places travel with the character
// (region_travel_condition.dm) and are kept with the body, so a new
// character starts with none. Nothing else is saved.
// ============================================================

#define CONTEXT_TRAVEL_SIGHT 3        // tiles around the character whose ground is counted
#define CONTEXT_TRAVEL_GROUND_ROWS 4  // kinds of ground the page lists
#define CONTEXT_TRAVEL_MARKS 6        // marks the page lists, nearest first
#define CONTEXT_FINDS_MAX 20          // finds a character keeps
#define CONTEXT_FIND_TEXT_MAX 160     // characters of one find's text
#define CONTEXT_FIND_SAME 3           // tiles within which the same find replaces the older one
#define CONTEXT_PLACES_MAX 10         // places a character remembers
#define CONTEXT_PLACE_NAME_MAX 40     // characters of a remembered place's name

// Saved with the body and carried between regions: newest first, each
// list("t" = text, "r" = region id, "x", "y", "z").
/mob/living/human/var/list/field_finds = null

// A find in region id, or this region when none is given.
/// Notes a find the character made at T, newest first, replacing the same find made close by.
/mob/living/human/proc/note_field_find(text, turf/T)
	if (!istext(text) || !length(text) || !istype(T))
		return
	text = copytext(strip_html_properly(text), 1, CONTEXT_FIND_TEXT_MAX + 1)
	var/region = context_travel_region_id()
	LAZYINITLIST(field_finds)
	for (var/list/F in field_finds.Copy())
		if (F["t"] == text && F["r"] == region && F["z"] == T.z && abs(F["x"] - T.x) <= CONTEXT_FIND_SAME && abs(F["y"] - T.y) <= CONTEXT_FIND_SAME)
			field_finds -= list(F)
	field_finds.Insert(1, list(list("t" = text, "r" = region, "x" = T.x, "y" = T.y, "z" = T.z)))
	if (field_finds.len > CONTEXT_FINDS_MAX)
		field_finds.Cut(CONTEXT_FINDS_MAX + 1)

// Saved with the body and carried between regions: newest first, each
// list("n" = name, "r" = region id, "x", "y", "z", "s" = storey). Older places have no "s".
/mob/living/human/var/list/remembered_places = null

/// Remembers T on the given storey, replacing a place of the same name or a nearby place on the same floor. Returns null or why not.
/mob/living/human/proc/remember_place(name, turf/T, storey = null)
	if (!istype(T))
		return "You are nowhere to remember."
	name = istext(name) ? trim(copytext(strip_html_properly(name), 1, CONTEXT_PLACE_NAME_MAX + 1)) : ""
	if (!length(name))
		return "Name the place first."
	if (isnull(storey) && T == get_turf(src))
		storey = storey_of(src)
	var/region = context_travel_region_id()
	LAZYINITLIST(remembered_places)
	for (var/list/P in remembered_places.Copy())
		if (P["n"] == name || (P["r"] == region && P["z"] == T.z && isnum(P["s"]) && P["s"] == storey && abs(P["x"] - T.x) <= CONTEXT_FIND_SAME && abs(P["y"] - T.y) <= CONTEXT_FIND_SAME))
			remembered_places -= list(P)
	remembered_places.Insert(1, list(list("n" = name, "r" = region, "x" = T.x, "y" = T.y, "z" = T.z, "s" = storey)))
	if (remembered_places.len > CONTEXT_PLACES_MAX)
		remembered_places.Cut(CONTEXT_PLACES_MAX + 1)
	return null

/// Returns remembered places as they may travel: at most CONTEXT_PLACES_MAX well-formed entries, or null.
/proc/context_places_clean(list/places)
	if (!islist(places))
		return null
	var/list/out = list()
	for (var/list/P in places)
		if (out.len >= CONTEXT_PLACES_MAX)
			break
		if (!istext(P["n"]) || !length(P["n"]) || !istext(P["r"]) || !isnum(P["x"]) || !isnum(P["y"]) || !isnum(P["z"]))
			continue
		var/list/place = list("n" = copytext(P["n"], 1, CONTEXT_PLACE_NAME_MAX + 1), "r" = copytext(P["r"], 1, 41), "x" = round(P["x"]), "y" = round(P["y"]), "z" = round(P["z"]))
		if (isnum(P["s"]))
			place["s"] = round(P["s"])
		out += list(place)
	return out.len ? out : null

/// Returns this world's region id, or "" off the shard group.
/proc/context_travel_region_id()
	return shard_group && shard_group.enabled && istext(shard_group.region) ? shard_group.region : ""

/// Returns finds as they may travel: at most CONTEXT_FINDS_MAX well-formed entries, or null.
/proc/context_finds_clean(list/finds)
	if (!islist(finds))
		return null
	var/list/out = list()
	for (var/list/F in finds)
		if (out.len >= CONTEXT_FINDS_MAX)
			break
		if (!istext(F["t"]) || !length(F["t"]) || !istext(F["r"]) || !isnum(F["x"]) || !isnum(F["y"]) || !isnum(F["z"]))
			continue
		out += list(list("t" = copytext(F["t"], 1, CONTEXT_FIND_TEXT_MAX + 1), "r" = copytext(F["r"], 1, 41), "x" = round(F["x"]), "y" = round(F["y"]), "z" = round(F["z"])))
	return out.len ? out : null

// ---------------------------------------------------------------- the source

/obj/context_travel_survey
	name = "travel"
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	var/mob/living/human/owner = null
	// The ground rows as last counted, and where.
	var/turf/ground_at = null
	var/list/ground_rows = null
	var/tmp/prompting = FALSE

/obj/context_travel_survey/New(loc, mob/living/human/H)
	..()
	SET_WEAK(owner, H)

/obj/context_travel_survey/Destroy()
	SET_WEAK(owner, null)
	ground_at = null
	ground_rows = null
	prompting = FALSE
	return ..()

/obj/context_travel_survey/mfd_kind()
	return "travel"

/obj/context_travel_survey/mfd_usable(mob/user)
	return user == owner && !QDELETED(owner) && isturf(owner.loc)

/obj/context_travel_survey/mfd_pages(mob/user)
	return mfd_usable(user) ? list("TRAVEL") : null

/obj/context_travel_survey/mfd_title(mob/user)
	return "[context_travel_land_name()]"

/// Returns the name of this land.
/proc/context_travel_land_name()
	if (shard_group && shard_group.enabled && length(shard_group.name))
		return shard_group.name
	return map && length(map.title) ? map.title : "Open land"

// What the character carries decides how exact the page can be.
/// Returns TRUE when the owner carries a thing of type path (worn, held or packed).
/obj/context_travel_survey/proc/carries(path)
	for (var/obj/item/I in owner.get_contents())
		if (istype(I, path))
			return TRUE
	return FALSE

/// Returns TRUE when the owner carries a compass, which gives distances.
/obj/context_travel_survey/proc/has_compass()
	return carries(/obj/item/weapon/compass)

/// Returns TRUE when the owner carries a radio, which brings other people's marks.
/obj/context_travel_survey/proc/has_radio()
	return carries(/obj/item/weapon/radio)

/// Returns TRUE when the owner carries a filled thermometer.
/obj/context_travel_survey/proc/has_thermometer()
	for (var/obj/item/weapon/thermometer/I in owner.get_contents())
		if (!istype(I, /obj/item/weapon/thermometer/empty))
			return TRUE
	return FALSE

/// Scans the owner's carried items once and returns list("compass", "radio", "thermometer").
/obj/context_travel_survey/proc/gear_flags()
	var/compass = FALSE
	var/radio = FALSE
	var/thermometer = FALSE
	for (var/obj/item/I in owner.get_contents())
		if (!compass && istype(I, /obj/item/weapon/compass))
			compass = TRUE
		else if (!radio && istype(I, /obj/item/weapon/radio))
			radio = TRUE
		else if (!thermometer && istype(I, /obj/item/weapon/thermometer) && !istype(I, /obj/item/weapon/thermometer/empty))
			thermometer = TRUE
		if (compass && radio && thermometer)
			break
	return list("compass" = compass, "radio" = radio, "thermometer" = thermometer)

/// Returns the distance in tiles when the owner has a compass, else -1.
/obj/context_travel_survey/proc/measured(dist, compass)
	return compass ? dist : -1

/// Returns how far dist tiles feels without anything to measure it.
/proc/context_travel_rough(dist)
	if (dist <= 0)
		return "here"
	if (dist <= 10)
		return "close"
	if (dist <= 40)
		return "near"
	if (dist <= 150)
		return "a way off"
	return "far"

/// Returns how the air feels at celsius to someone with no thermometer.
/proc/context_travel_feel(celsius)
	if (celsius < -10)
		return "bitter"
	if (celsius < 1)
		return "freezing"
	if (celsius < 10)
		return "cold"
	if (celsius < 18)
		return "cool"
	if (celsius < 26)
		return "mild"
	if (celsius < 33)
		return "warm"
	return "hot"

/// Returns the direction word from the owner to A, or "here".
/obj/context_travel_survey/proc/way(atom/A)
	var/turf/T = get_turf(A)
	return T == get_turf(owner) ? "here" : dir2text(get_dir(owner, T))

// The kinds of ground in sight around the owner, most first: list(name,
// count, direction of the nearest), counted again only when they move.
/// Returns the ground rows around the owner.
/obj/context_travel_survey/proc/ground()
	var/turf/T = get_turf(owner)
	if (T == ground_at && ground_rows)
		return ground_rows
	ground_at = T
	var/list/count = list()
	var/list/nearest = list()
	for (var/turf/R in view(CONTEXT_TRAVEL_SIGHT, owner))
		if (R == T || !length(R.name))
			continue
		count[R.name] = (count[R.name] || 0) + 1
		var/turf/N = nearest[R.name]
		if (!N || get_dist(T, R) < get_dist(T, N))
			nearest[R.name] = R
	ground_rows = list()
	while (count.len && ground_rows.len < CONTEXT_TRAVEL_GROUND_ROWS)
		var/best = null
		for (var/name in count)
			if (!best || count[name] > count[best])
				best = name
		ground_rows += list(list("name" = best, "count" = count[best], "dir" = way(nearest[best])))
		count -= best
	return ground_rows

/// Returns the sky over the owner as the almanac reads it.
/obj/context_travel_survey/proc/sky(thermometer = null)
	if (isnull(thermometer))
		thermometer = has_thermometer()
	var/turf/T = get_turf(owner)
	var/area/A = get_area(T)
	var/sheltered = !A || A.location == AREA_INSIDE || !weather_instrument_open(T)
	var/wind = weather_wind_at(T)
	var/from = weather_wind_dir_at(T) // the wind here, which a ship sails by, not the map's
	var/feel = owner.outside_temperature_c(T)
	var/celsius = round(isnum(feel) ? feel : get_temp(owner))
	return list(
		"sheltered" = sheltered,
		"weather" = sheltered ? "sheltered" : farmers_almanac_weather_phrase(weather_look_at(T)),
		"wind" = weather_wind_word(wind),
		"wind_from" = wind > 0 && from ? dir2text(from) : "",
		"outlook" = sheltered ? "" : weather_forecast_line(T),
		"temp" = thermometer ? celsius : null,
		"feel" = context_travel_feel(celsius),
		"time" = "[time_of_day]",
		"season" = farmers_almanac_season_name(season))

/// Returns the marks the owner may know of: their own, and with a radio the ones their groups share.
/obj/context_travel_survey/proc/known_marks(radio = null)
	var/list/all = field_marks_for(owner)
	if (isnull(radio))
		radio = has_radio()
	if (radio)
		return all
	. = list()
	for (var/datum/field_mark/M in all)
		if (M.owner == owner)
			. += M

/// Returns the marks the owner knows of, nearest first.
/obj/context_travel_survey/proc/marks(compass = null, radio = null)
	. = list()
	var/list/all = known_marks(radio)
	if (isnull(compass))
		compass = has_compass()
	while (all.len && length(.) < CONTEXT_TRAVEL_MARKS)
		var/datum/field_mark/best = null
		for (var/datum/field_mark/M in all)
			if (!best || get_dist(owner, M.where) < get_dist(owner, best.where))
				best = M
		all -= best
		. += list(list(
			"id" = "\ref[best]",
			"kind" = best.kind,
			"by" = best.owner == owner ? "you" : best.owner ? best.owner.real_name : "",
			"dir" = way(best.where),
			"dist" = measured(get_dist(owner, best.where), compass),
			"rough" = context_travel_rough(get_dist(owner, best.where)),
			"left" = max(0, round((best.expires - world.time) / 10))))

/// Returns the owner's walk in progress, or null.
/obj/context_travel_survey/proc/route(compass = null)
	var/datum/click_route/R = owner.click_route
	if (!R || !R.goal || !islist(R.path))
		return null
	if (isnull(compass))
		compass = has_compass()
	var/dist = get_dist(owner, R.goal)
	return list("dir" = way(R.goal), "floor" = context_place_floor(storey_of(owner), R.goal_storey),
		"dist" = measured(dist, compass), "rough" = context_travel_rough(dist), "steps" = R.left())

// The edges of this land that lead on, on the level crossings are walked:
// which way, how far to the border and the land beyond.
/// Returns the edges of this land that lead on to another, nearest first.
/obj/context_travel_survey/proc/edges(compass = null)
	. = list()
	var/turf/T = get_turf(owner)
	var/list/links = region_edge_links()
	if (!links || !T || !map || T.z != map.edge_crossing_z)
		return
	var/list/rows = list()
	if (isnull(compass))
		compass = has_compass()
	for (var/side in list("north", "east", "south", "west"))
		if (!links[side])
			continue
		var/dist = side == "north" ? world.maxy - T.y : side == "south" ? T.y - 1 : side == "east" ? world.maxx - T.x : T.x - 1
		for (var/id in region_edge_destinations(side))
			if (!region_edge_span(side, id))
				continue
			rows += list(list("side" = side, "to" = shard_group ? "[shard_group.region_name(id)]" : "[id]", "dist" = dist, "shown" = measured(dist, compass), "rough" = context_travel_rough(dist)))
	while (rows.len)
		var/best = 1
		for (var/i in 2 to rows.len)
			var/list/a = rows[i]
			var/list/b = rows[best]
			if (a["dist"] < b["dist"])
				best = i
		var/list/row = rows[best]
		rows.Cut(best, best + 1)
		. += list(list("side" = row["side"], "to" = row["to"], "dist" = row["shown"], "rough" = row["rough"]))

/// Returns the owner's finds as the page shows them, newest first.
/obj/context_travel_survey/proc/finds(compass = null)
	. = list()
	if (!owner.field_finds)
		return
	var/turf/T = get_turf(owner)
	var/region = context_travel_region_id()
	if (isnull(compass))
		compass = has_compass()
	for (var/list/F in owner.field_finds)
		var/here = F["r"] == region && T && F["z"] == T.z
		var/turf/at = here ? locate(F["x"], F["y"], F["z"]) : null
		. += list(list(
			"text" = F["t"],
			"where" = here ? (at ? way(at) : "") : (shard_group ? "[shard_group.region_name(F["r"])]" : "elsewhere"),
			"dist" = at ? measured(get_dist(owner, at), compass) : -1,
			"rough" = at ? context_travel_rough(get_dist(owner, at)) : ""))

/// Gives the vertical part of a remembered place's bearing on this map level.
/proc/context_place_floor(current, saved)
	if (!isnum(saved))
		return "storey unknown"
	if (saved == AIRCRAFT_SKY_STOREY)
		return "in the sky"
	if (current == saved)
		return null
	if (current == AIRCRAFT_SKY_STOREY)
		return "below you"
	var/steps = abs(saved - current)
	return "[steps] storey\s [saved > current ? "up" : "down"]"

/// Returns the places the owner remembers, newest first, with the way to each one in this land.
/obj/context_travel_survey/proc/places(compass = null)
	. = list()
	if (!owner.remembered_places)
		return
	var/turf/T = get_turf(owner)
	var/region = context_travel_region_id()
	if (isnull(compass))
		compass = has_compass()
	var/current_storey = storey_of(owner)
	var/i = 0
	for (var/list/P in owner.remembered_places)
		i++
		var/here = P["r"] == region && T && P["z"] == T.z
		var/turf/at = here ? locate(P["x"], P["y"], P["z"]) : null
		. += list(list(
			"i" = i,
			"name" = P["n"],
			"floor" = at ? context_place_floor(current_storey, P["s"]) : null,
			"where" = at ? way(at) : (P["r"] != region && shard_group ? "[shard_group.region_name(P["r"])]" : "elsewhere"),
			"dist" = at ? measured(get_dist(owner, at), compass) : -1,
			"rough" = at ? context_travel_rough(get_dist(owner, at)) : ""))

/obj/context_travel_survey/mfd_reading(page, mob/user, datum/mfd/view)
	if (page != "TRAVEL" || user != owner || !isturf(owner.loc))
		return list()
	var/turf/T = owner.loc
	var/list/gear = gear_flags()
	var/compass = gear["compass"]
	var/radio = gear["radio"]
	var/thermometer = gear["thermometer"]
	return list(
		"heading" = dir2text(owner.dir),
		"land" = context_travel_land_name(),
		"here" = "[T.name]",
		"ground" = ground(),
		"sky" = sky(thermometer),
		"marks" = marks(compass, radio),
		"route" = route(compass),
		"edges" = edges(compass),
		"finds" = finds(compass),
		"places" = places(compass),
		"gear" = gear)

/obj/context_travel_survey/mfd_order(page, order, value, mob/user, datum/mfd/view)
	if (page != "TRAVEL" || user != owner)
		return "Nothing answers."
	switch (order)
		if ("mark")
			var/datum/field_mark/M = istext(value) ? locate(value) : null
			if (!istype(M) || M.expired() || !(M in known_marks()))
				return "That mark is gone."
			owner.click_route_to(M.where)
			return null
		if ("stop")
			if (!owner.click_route)
				return "You are not walking anywhere."
			owner.click_route_cancel()
			return null
		if ("forget")
			if (!owner.field_finds)
				return "You have no finds to forget."
			owner.field_finds = null
			return null
		if ("remember")
			if (prompting)
				return "Finish naming the place first."
			var/turf/at = get_turf(owner)
			var/storey = storey_of(owner)
			if (isnull(value)) // the window's REMEMBER key: ask for the name here
				prompting = TRUE
				value = player_input(owner, "What do you call this place?", "Remember this place", null, "text", null, TRUE)
				prompting = FALSE
				if (isnull(value) || QDELETED(src) || QDELETED(owner) || owner.stat != CONSCIOUS || !mfd_usable(owner))
					return null
			return owner.remember_place(value, at, storey)
		if ("goplace", "unremember")
			var/n = text2num(value)
			if (!owner.remembered_places || !isnum(n) || n < 1 || n > owner.remembered_places.len)
				return "You do not remember that place."
			var/list/P = owner.remembered_places[n]
			if (order == "unremember")
				owner.remembered_places.Cut(n, n + 1)
				if (!owner.remembered_places.len)
					owner.remembered_places = null
				return null
			var/turf/T = get_turf(owner)
			if (P["r"] != context_travel_region_id() || !T || P["z"] != T.z)
				return "That place is not in this land."
			var/turf/goal = locate(P["x"], P["y"], P["z"])
			if (!goal)
				return "That place is gone."
			var/atom/destination = goal
			if (isnum(P["s"]) && P["s"] != 0)
				destination = loft_at(goal, P["s"])
				if (!destination)
					return "There is no floor to walk to at that place."
			owner.click_route_to(destination)
			return null
	return "Nothing answers."

#undef CONTEXT_TRAVEL_SIGHT
#undef CONTEXT_TRAVEL_GROUND_ROWS
#undef CONTEXT_TRAVEL_MARKS
#undef CONTEXT_FINDS_MAX
#undef CONTEXT_FIND_TEXT_MAX
#undef CONTEXT_FIND_SAME
#undef CONTEXT_PLACES_MAX
#undef CONTEXT_PLACE_NAME_MAX

// Room descriptions (docs/room-descriptions.md). Players build a room as usual;
// someone allowed to describe it gives it a name, a short description and up
// to three details a visitor can look at. Visitors read it with Look Around
// instead of getting text in chat when they walk in.
//
// A room is the walkable indoor space around the reader, bounded by walls,
// windows and doors. The game works it out each time from the tiles, so it
// follows the building as it is now. The description itself is one hidden
// marker object standing in the room; it is an ordinary structure, so it
// saves and loads with the world. Persistent worlds only.
//
// Who may describe a room:
// - on a registered plot (land_registry.dm), whoever holds its valid deed in
//   hand, or the registering faction's leader or an office with the registry
//   or works power;
// - elsewhere, anyone standing in a room nobody has described yet; after
//   that, only the author's house.
//
// Walking into a described room shows its description once in chat, filed
// under the Flavor chat tab (CHAT_FLAVOR). Steps only look the tile up in
// room_description_index; the room is re-read when its descriptions change,
// after load, and each time someone walks into it, so walk-in text and Look
// Around always read the same room.
//
// Renovation: knocking down a wall can join two described rooms. Both
// descriptions are kept and shown until someone allowed to describe both
// keeps one. Any edit opened before the room's walls changed is cancelled.
// The data and actions live here; the window layout and the chat line are in
// room_descriptions_view.dm.

#define ROOM_DESC_MAX_TILES 400
#define ROOM_DESC_NAME_MAX 40
#define ROOM_DESC_TEXT_MAX 400
#define ROOM_DESC_DETAILS 3
#define ROOM_DESC_DETAIL_NAME_MAX 24
#define ROOM_DESC_DETAIL_TEXT_MAX 200
#define ROOM_DESC_EXITS 6
#define ROOM_DESC_EXIT_NAME_MAX 24

// Lazy runtime indexes (never an eager global list, see civ13-global-init-limit).
/// room_place_key() (the tile on the ground, "x,y,z,storey" up or down a storey) -> the room descriptions covering it, in room_description_all() order (one shared list per room).
var/global/list/room_description_index = null
/// Every room description there is, whether or not its room is closed now.
var/global/list/room_description_markers = null
/// Player ckey -> room_description_key() of the room they last walked into.
var/global/list/room_description_last_seen = null
/// Descriptions whose room is not closed right now (a wall is down); retried as people walk near.
var/global/list/room_description_unplaced = null
/// config/region_look_around.json, read once.
var/global/list/region_look_around_cache = null

// The default Look Around text of this region: list(name, text). Regions keep
// their own entry in config/region_look_around.json by shard region id;
// "default" covers the rest. Shown where no room has been described.
/// Returns this region's default Look Around name and text as list(name, text), or null.
/proc/region_look_around()
	if (!islist(region_look_around_cache))
		region_look_around_cache = list()
		if (fexists("config/region_look_around.json"))
			try
				var/list/L = json_decode(file2text("config/region_look_around.json"))
				if (islist(L))
					region_look_around_cache = L
			catch(var/exception/e)
				log_debug("region_look_around.json ignored: [e]")
	var/list/entry = region_look_around_cache[shard_group?.region]
	if (!islist(entry))
		entry = region_look_around_cache["default"]
	if (!islist(entry) || !istext(entry["text"]) || !length(entry["text"]))
		return null
	return list(istext(entry["name"]) ? entry["name"] : "", entry["text"])

// Its name is set at creation, not declared, so the Crafting Atlas (which
// lists types by their declared names) never offers this hidden marker.
/obj/structure/room_description
	needs_world_init = TRUE
	desc = "The written description of a room."
	icon = null
	icon_state = null
	invisibility = INVISIBILITY_MAXIMUM
	mouse_opacity = 0
	density = FALSE
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/room_name = ""
	var/room_text = ""
	/// Detail name -> its text, in the order they were added.
	var/list/room_details = null
	/// The house of whoever first described the room.
	var/author_house = null
	var/author_name = null
	var/edited_at = 0
	/// Exit key ("x,y,z" of its door, ladder or stairs) -> the name the builder gave it.
	var/list/exit_names = null
	/// The tiles this description covered when last read, and when.
	var/list/room_tiles = null
	var/room_tiles_at = 0
	/// The storey of the room it describes: 0 the ground floor, 1 a loft, -1 a cellar or hold (room_descriptions_storeys.dm).
	var/room_storey = 0

/obj/structure/room_description/persistence_runtime_var(key)
	return key == "room_tiles" || key == "room_tiles_at" || ..()

/obj/structure/room_description/New(loc, storey = 0)
	// A marker laid in a map names its storey in its own vars.
	if (storey)
		room_storey = storey
	..()
	name = "room description"
	LAZYINITLIST(room_description_markers)
	room_description_markers |= src

/obj/structure/room_description/initialize()
	..()
	if (!restoring)
		reindex()

/obj/structure/room_description/after_load()
	..()
	reindex()

/obj/structure/room_description/Destroy()
	if (room_description_markers)
		room_description_markers -= src
	if (room_description_unplaced)
		room_description_unplaced -= src
	var/list/others = room_description_index ? room_description_index[room_place_key(loc, room_storey)] : null
	others = islist(others) ? others - src : null
	unindex()
	. = ..()
	// A description that shared this room now has it to itself.
	for (var/obj/structure/room_description/D in others)
		if (!QDELETED(D))
			D.reindex()

/// Removes this description's tiles from the room index.
/obj/structure/room_description/proc/unindex()
	if (room_description_index && islist(room_tiles))
		for (var/turf/T in room_tiles)
			var/key = room_place_key(T, room_storey)
			var/list/here = room_description_index[key]
			if (islist(here) && (src in here))
				room_description_index -= key
	room_tiles = null

// Re-reads the room around this description and indexes its tiles to every
// description standing in it. Descriptions that shared its old room but no
// longer do (a wall went up between them) re-read their own rooms.
/// Re-reads the room around this description and indexes its tiles.
/obj/structure/room_description/proc/reindex()
	var/list/before = room_description_index ? room_description_index[room_place_key(loc, room_storey)] : null
	before = islist(before) ? before.Copy() : list()
	unindex()
	room_tiles_at = world.time
	var/list/markers = list()
	if (room_description_unplaced)
		room_description_unplaced -= src
	if (!QDELETED(src) && isturf(loc))
		var/list/tiles = room_description_tiles(loc, room_storey)
		if (!tiles)
			// Not a closed room now (a wall is down): retry when someone walks near.
			LAZYINITLIST(room_description_unplaced)
			room_description_unplaced |= src
		if (tiles)
			markers = room_description_all(tiles, room_storey)
			LAZYINITLIST(room_description_index)
			for (var/obj/structure/room_description/D in markers)
				D.unindex()
				D.room_tiles = tiles
				D.room_tiles_at = world.time
			for (var/turf/T in tiles)
				room_description_index[room_place_key(T, room_storey)] = markers
	for (var/obj/structure/room_description/D in before)
		if (D != src && !QDELETED(D) && !(D in markers))
			D.reindex()

// The marker is never hit, pushed, burned or pulled; it is text, not a thing.
/obj/structure/room_description/ex_act(severity)
	return

/obj/structure/room_description/bullet_act(obj/item/projectile/P)
	return

/obj/structure/room_description/fire_act(temperature)
	return

/obj/structure/room_description/attackby(obj/item/W, mob/user)
	return

/obj/structure/room_description/attack_hand(mob/user)
	return

/// Returns this room's detail names in order.
/obj/structure/room_description/proc/detail_names()
	. = list()
	if (islist(room_details))
		for (var/key in room_details)
			if (istext(key) && istext(room_details[key]))
				. += key

/// Returns TRUE when the description has anything a visitor could read.
/obj/structure/room_description/proc/has_text()
	return length(room_name) || length(room_text) || length(detail_names()) || length(exit_names)

// --- Exits ---------------------------------------------------------------------
// A room's exits come from what is really there: the doors in its walls and
// the ladders and stairs standing in it. Builders may rename an exit, never
// invent one. Clicking an exit walks there with click-to-move (click_route.dm),
// which still refuses locked doors, walls and danger.

/// Returns the "x,y,z" key of turf T.
/proc/room_exit_key(turf/T)
	return "[T.x],[T.y],[T.z]"

/// Returns the plain direction word for dir, such as north. Aboard a vessel on turf at whose crew cannot tell north, the word is told from her bow, such as port (naval/sea_bearings.dm).
/proc/room_exit_direction(dir, turf/at)
	if (at)
		var/bow = sea_hidden_bow_at(at)
		if (!isnull(bow))
			return sea_bow_dir_word(bow, dir)
	switch (dir)
		if (NORTH) return "north"
		if (SOUTH) return "south"
		if (EAST) return "east"
		if (WEST) return "west"
	return ""

// The room's exits now: list(key -> list(default name, turf)), doors first
// in the order found, at most ROOM_DESC_EXITS. A room on a storey, and the
// stairs, ladders and hatches of a ground room, come from
// room_storey_exits (room_descriptions_storeys.dm).
/// Returns the current exits of the room made of tiles on storey, keyed by exit key.
/proc/room_description_exits(list/tiles, storey = 0)
	. = list()
	if (!islist(tiles))
		return
	if (storey)
		room_storey_exits(tiles, storey, ., ROOM_DESC_EXITS)
		return
	for (var/turf/T in tiles)
		for (var/dir in cardinal)
			var/turf/N = get_step(T, dir)
			var/obj/structure/simple_door/door = null
			for (var/obj/structure/simple_door/D in N) // any storey: the storey is checked below
				// A trapdoor hidden under a rug or furniture is no way out (trapdoor_covers.dm).
				if (!D.storey_fitting && !D.cover_hidden)
					door = D
					break
			if (!door || QDELETED(door))
				continue
			var/key = room_exit_key(N)
			if (!.[key])
				.[key] = list("[room_exit_direction(dir, T)] [door.name]", N)
				if (length(.) >= ROOM_DESC_EXITS)
					return
	for (var/turf/T in tiles)
		var/obj/structure/multiz/climb = locate() in T // any storey: a tunnel or ladder between levels takes the whole tile
		if (!climb || QDELETED(climb))
			continue
		var/key = room_exit_key(T)
		if (!.[key])
			.[key] = list("[climb.name]", T)
			if (length(.) >= ROOM_DESC_EXITS)
				return
	room_storey_exits(tiles, 0, ., ROOM_DESC_EXITS)

/// Returns the name shown for exit key, given its default name.
/obj/structure/room_description/proc/exit_name(key, default_name)
	var/custom = islist(exit_names) ? exit_names[key] : null
	return length(custom) ? custom : default_name

/// Renames exit key, or restores its default name when value is empty. Returns TRUE on success.
/obj/structure/room_description/proc/rename_exit(key, value)
	var/list/exits = room_description_exits(room_description_tiles(loc, room_storey), room_storey)
	if (!istext(key) || !exits[key])
		return FALSE
	var/clean = room_description_clean(value, ROOM_DESC_EXIT_NAME_MAX)
	if (isnull(clean))
		return FALSE
	if (length(clean))
		LAZYINITLIST(exit_names)
		exit_names[key] = clean
	else if (exit_names)
		exit_names -= key
		if (!length(exit_names))
			exit_names = null
	touch()
	return TRUE

// A reader standing in this room walks to one of its exits.
/// Starts click-to-move for H to exit key of the room H stands in. Returns TRUE when a route was asked for.
/proc/room_description_walk_exit(mob/living/human/H, key)
	if (!istype(H) || !istext(key) || !room_description_can_look(H))
		return FALSE
	var/storey = storey_of(H)
	var/list/tiles = room_description_tiles(get_turf(H), storey)
	var/list/exits = room_description_exits(tiles, storey)
	var/list/exit = exits[key]
	if (!exit)
		to_chat(H, SPAN_WARNING("That way out is not part of the room you are in."))
		return FALSE
	var/turf/T = exit[2]
	if (T == get_turf(H))
		return TRUE
	// Up on a storey, across its boards (room_descriptions_storeys.dm).
	if (storey)
		return room_storey_walk(H, T, ROOM_DESC_MAX_TILES)
	return H.click_route_to(T)

/obj/structure/room_description/Topic(href, href_list)
	if (href_list["room_exit"])
		room_description_walk_exit(usr, href_list["room_exit"])
		return
	if (href_list["room_detail"])
		room_description_show_detail(usr, src, href_list["room_detail"])
		return
	return ..()

// A detail link in the walk-in text reads that detail into chat. Only someone
// who can look and stands in the room it describes reads it, so an old chat
// line is no window into a room left behind.
/// Shows H the text of detail `name` of description D in Flavor chat. Returns TRUE when shown.
/proc/room_description_show_detail(mob/living/human/H, obj/structure/room_description/D, name)
	if (!istype(H) || QDELETED(D) || !istext(name) || !room_description_can_look(H))
		return FALSE
	var/list/markers = room_description_index ? room_description_index[room_place_key(get_turf(H), storey_of(H))] : null
	if (!markers || !(D in markers))
		to_chat(H, SPAN_NOTICE("You need to be in that room to look closer."))
		return FALSE
	if (!D.room_details || !(name in D.room_details))
		return FALSE
	to_chat(H, room_description_detail_line(D, name)) // room_descriptions_view.dm
	return TRUE

// --- Finding the room ------------------------------------------------------------

/// Returns TRUE when T is an indoor tile a person could stand in as part of a room.
/proc/room_description_turf_open(turf/T)
	if (!isturf(T) || T.density)
		return FALSE
	var/area/A = get_area(T)
	if (!A || A.location != AREA_INSIDE)
		return FALSE
	for (var/obj/O in T) // any storey: room_storey_holds() checks the storey
		// Built up on a storey or down in a cellar: not part of the ground room.
		if (!room_storey_holds(O, 0))
			continue
		if (istype(O, /obj/structure/simple_door))
			return FALSE
		if (O.density && O.anchored && (istype(O, /obj/covers) || istype(O, /obj/structure/window)))
			return FALSE
	return TRUE

/// Returns TRUE when T stops a room: a wall, window, door or solid ground.
/proc/room_description_turf_bounds(turf/T)
	if (!isturf(T) || T.density)
		return TRUE
	for (var/obj/O in T) // any storey: room_storey_holds() checks the storey
		if (!room_storey_holds(O, 0))
			continue
		if (istype(O, /obj/structure/simple_door))
			return TRUE
		if (O.density && O.anchored && (istype(O, /obj/covers) || istype(O, /obj/structure/window)))
			return TRUE
	return FALSE

// The tiles of the enclosed room around start, or null when start is not
// indoors, the space opens onto the outdoors, or it is larger than a room.
// On a storey other than the ground, the room on that storey's floor
// (room_descriptions_storeys.dm).
/// Returns the list of tiles in the enclosed indoor room on storey containing start, or null.
/proc/room_description_tiles(turf/start, storey = 0)
	if (storey)
		return room_storey_tiles(start, storey, ROOM_DESC_MAX_TILES)
	if (!room_description_turf_open(start))
		return null
	var/list/seen = list()
	seen[start] = TRUE
	var/list/queue = list(start)
	var/index = 1
	while (index <= queue.len)
		var/turf/T = queue[index++]
		for (var/dir in cardinal)
			var/turf/N = get_step(T, dir)
			if (!N || seen[N])
				continue
			seen[N] = TRUE
			if (room_description_turf_bounds(N))
				continue
			// An open tile that is not indoors: the room is not closed in.
			if (!room_description_turf_open(N))
				return null
			queue += N
			if (queue.len > ROOM_DESC_MAX_TILES)
				return null
	return queue

// Every description standing among tiles, in a fixed order (south to north,
// then west to east), so walk-in text and Look Around list them the same way.
/// Returns all room descriptions of storey among tiles, ordered by position.
/proc/room_description_all(list/tiles, storey = 0)
	. = list()
	if (!islist(tiles))
		return
	var/list/order = list()
	for (var/turf/T in tiles)
		for (var/obj/structure/room_description/D in T) // any storey: the storey is checked below
			if (!QDELETED(D) && D.room_storey == storey)
				order[D] = T.y * 10000 + T.x
	while (order.len)
		var/obj/structure/room_description/best = null
		for (var/obj/structure/room_description/D in order)
			if (!best || order[D] < order[best])
				best = D
		. += best
		order -= best

/// Returns the first description marker among tiles, or null.
/proc/room_description_in(list/tiles)
	var/list/all = room_description_all(tiles)
	return all.len ? all[1] : null

/// Returns a text key naming exactly this set of descriptions.
/proc/room_description_key(list/markers)
	if (!length(markers))
		return null
	var/list/refs = list()
	for (var/D in markers)
		refs += "\ref[D]"
	return jointext(refs, ",")

/// Returns TRUE when two room tile lists hold exactly the same tiles.
/proc/room_description_same_tiles(list/a, list/b)
	if (!islist(a) || !islist(b))
		return !islist(a) && !islist(b)
	if (a.len != b.len)
		return FALSE
	var/list/seen = list()
	for (var/T in a)
		seen[T] = TRUE
	for (var/T in b)
		if (!seen[T])
			return FALSE
	return TRUE

// --- Who may read and write ------------------------------------------------------

/// Returns TRUE when H can look around a room now: awake, able to see, not travelling.
/proc/room_description_can_look(mob/living/human/H)
	return istype(H) && H.stat == CONSCIOUS && !is_blind(H) && isturf(H.loc) && !H.travel_held()

/// Returns TRUE when H holds a valid deed to the registered plot plot.
/proc/room_description_holds_deed(mob/living/human/H, list/plot)
	if (!istype(H) || !islist(plot))
		return FALSE
	for (var/obj/item/land_deed/D in list(H.get_active_hand(), H.get_inactive_hand()))
		if (D.faction == plot[1] && D.plot_id == plot[2] && D.verdict() == "valid")
			return TRUE
	return FALSE

// Whether H may describe or change the room whose tiles are given and whose
// marker (if any) is D. Returns null when allowed, or the reason it is not.
/// Returns null when H may describe the room, or text saying why not.
/proc/room_description_refusal(mob/living/human/H, list/tiles, obj/structure/room_description/D)
	if (!map || !map.persistence)
		return "Rooms can only be described on persistent worlds."
	if (!room_description_can_look(H) || H.incapacitated() || !H.can_use_hands())
		return "You are in no state to do that."
	if (!islist(tiles))
		return "Stand inside a closed room first: walls, a roof and a door."
	// A room may span several registered plots: H must be allowed on each.
	var/list/plots = list()
	for (var/turf/T in tiles)
		var/list/plot = map.land_plot_at(T)
		if (plot)
			plots["[plot[1]]\n[plot[2]]"] = plot
	for (var/key in plots)
		var/list/plot = plots[key]
		if (room_description_holds_deed(H, plot))
			continue
		var/faction = plot[1]
		if (H.civilization == faction && (map.faction_power(H, faction, "registry") || map.faction_power(H, faction, "works")))
			continue
		return "This room stands on land registered with [faction]. Only the deed holder, or its registrar or works office, can describe it."
	if (plots.len)
		return null
	// Unregistered land belongs to the first describer's house, so a
	// describer must have one: an ownerless description could be claimed.
	var/house = faction_house_key(H)
	if (!house)
		return "Only a character with a house can describe a room here."
	if (!D || !length(D.author_house))
		return null
	if (faction_house_same(D.author_house, house))
		return null
	return "[D.author_name ? D.author_name : "Someone else"] described this room. Only their house can change it."

// --- Changing a description ------------------------------------------------------

/// Cleans text typed for a room: no markup, one line, within max. Returns null when unusable.
/proc/room_description_clean(value, max)
	if (!istext(value))
		return null
	var/clean = sanitize(value, max + 1, FALSE)
	if (!istext(clean))
		return ""
	clean = trim(clean)
	if (length(clean) > max)
		clean = copytext(clean, 1, max + 1)
	return clean

// The marker of the room H stands in, made when missing. Returns null and
// tells H why when H may not describe it.
/// Returns the room description H may write to, creating it when needed, or null.
/proc/room_description_for_writing(mob/living/human/H)
	var/list/tiles = room_description_tiles(get_turf(H), storey_of(H))
	var/list/markers = room_description_all(tiles, storey_of(H))
	if (markers.len > 1)
		to_chat(H, SPAN_WARNING("Since its walls changed, this room holds [markers.len] descriptions. Keep one in Describe This Room before editing."))
		return null
	var/obj/structure/room_description/D = markers.len ? markers[1] : null
	var/refusal = room_description_refusal(H, tiles, D)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		return null
	if (persistence_admission_blocked())
		to_chat(H, SPAN_WARNING("The world is saving. Try again in a moment."))
		return null
	if (!D)
		D = new /obj/structure/room_description(get_turf(H), storey_of(H))
	if (!length(D.author_house))
		D.author_house = faction_house_key(H)
		D.author_name = H.real_name
	return D

// After renovation joined rooms: H keeps one description and the rest are
// erased. H must be allowed to change every one of them.
/// Keeps description keep in H's room and erases the others. Returns TRUE on success.
/proc/room_description_keep(mob/living/human/H, obj/structure/room_description/keep)
	var/list/tiles = room_description_tiles(get_turf(H), storey_of(H))
	var/list/markers = room_description_all(tiles, storey_of(H))
	if (markers.len < 2 || !(keep in markers))
		return FALSE
	for (var/obj/structure/room_description/D in markers)
		var/refusal = room_description_refusal(H, tiles, D)
		if (refusal)
			to_chat(H, SPAN_WARNING(refusal))
			return FALSE
	if (persistence_admission_blocked())
		to_chat(H, SPAN_WARNING("The world is saving. Try again in a moment."))
		return FALSE
	for (var/obj/structure/room_description/D in markers)
		if (D != keep)
			qdel(D)
	keep.reindex()
	return TRUE

/// Marks the description as changed now.
/obj/structure/room_description/proc/touch()
	edited_at = world.realtime
	reindex()

/// Sets the room's name. Returns TRUE when it changed.
/obj/structure/room_description/proc/set_room_name(value)
	var/clean = room_description_clean(value, ROOM_DESC_NAME_MAX)
	if (isnull(clean))
		return FALSE
	room_name = clean
	touch()
	return TRUE

/// Sets the room's description text. Returns TRUE when it changed.
/obj/structure/room_description/proc/set_room_text(value)
	var/clean = room_description_clean(value, ROOM_DESC_TEXT_MAX)
	if (isnull(clean))
		return FALSE
	room_text = clean
	touch()
	return TRUE

// Adds or rewrites a detail. old_name renames an existing one in place.
/// Sets detail detail_name to text, replacing old_name when given. Returns TRUE on success.
/obj/structure/room_description/proc/set_detail(detail_name, text, old_name)
	var/clean_name = room_description_clean(detail_name, ROOM_DESC_DETAIL_NAME_MAX)
	var/clean_text = room_description_clean(text, ROOM_DESC_DETAIL_TEXT_MAX)
	if (!length(clean_name) || !length(clean_text))
		return FALSE
	var/list/names = detail_names()
	if (old_name && !(old_name in names))
		return FALSE
	if (!old_name && !(clean_name in names) && names.len >= ROOM_DESC_DETAILS)
		return FALSE
	if (old_name && clean_name != old_name && (clean_name in names))
		return FALSE
	var/list/rebuilt = list()
	for (var/key in names)
		if (key == old_name)
			rebuilt[clean_name] = clean_text
		else
			rebuilt[key] = room_details[key]
	if (!old_name)
		rebuilt[clean_name] = clean_text
	room_details = rebuilt
	touch()
	return TRUE

/// Removes a detail by name. Returns TRUE when it was there.
/obj/structure/room_description/proc/remove_detail(detail_name)
	var/list/names = detail_names()
	if (!(detail_name in names))
		return FALSE
	room_details -= detail_name
	if (!length(room_details))
		room_details = null
	touch()
	return TRUE

// --- Walking in ------------------------------------------------------------------

// Called on every step (human.dm Move). Shows the room's description once
// when its reader walks into a described room.
/// Shows the description of a room this human just walked into, once per visit.
/mob/living/human/proc/room_description_step()
	place_landmark_step() // place_landmarks.dm
	faction_town_step() // faction_towns.dm
	if (!room_description_index || !ckey || !client)
		return
	var/last = room_description_last_seen ? room_description_last_seen[ckey] : null
	var/list/entered = room_description_entering(loc, last, storey_of(src))
	if (!entered)
		return
	var/seen = entered[1]
	LAZYINITLIST(room_description_last_seen)
	if (!seen)
		room_description_last_seen -= ckey
		return
	// Someone who cannot see on the way in reads it on a later step instead.
	if (!room_description_can_look(src))
		return
	room_description_last_seen[ckey] = seen
	var/line = room_description_chat_lines(entered[2])
	if (line)
		to_chat(src, line)

// What a step onto T means for someone who last walked into the room keyed
// last: null when nothing changed, else list(key or null, descriptions).
// Walking into a room re-reads it first, so walls built or knocked down since
// it was last read count, and the result matches Look Around.
// storey: the storey the step is on (a loft, a cellar), 0 the ground.
/// Returns null when stepping onto T on storey changes nothing, else list(room key, descriptions).
/proc/room_description_entering(turf/T, last, storey = 0)
	var/place = room_place_key(T, storey)
	var/list/markers = room_description_index ? room_description_index[place] : null
	// Indoors with no description indexed: a nearby description whose room
	// was open when last read may be closed again (a wall was rebuilt).
	if (!markers && length(room_description_unplaced) && isturf(T))
		var/area/A = get_area(T)
		if (storey ? room_storey_indoors(T, storey) : (A && A.location == AREA_INSIDE))
			for (var/obj/structure/room_description/D in room_description_unplaced.Copy())
				if (!QDELETED(D) && D.room_storey == storey && D.z == T.z && get_dist(D, T) <= 24 && world.time - D.room_tiles_at >= 10 SECONDS)
					D.reindex()
			markers = room_description_index ? room_description_index[place] : null
	var/seen = room_description_key(markers)
	if (seen == last)
		return null
	if (markers)
		var/obj/structure/room_description/D = markers[1]
		D.reindex()
		markers = room_description_index ? room_description_index[place] : null
		seen = room_description_key(markers)
		if (seen == last)
			return null
	return list(seen, markers ? markers.Copy() : list())

// --- Verbs ----------------------------------------------------------------------

/// Player verb: reads the description of the room you are standing in.
/mob/living/human/verb/look_around()
	set name = "Look Around"
	set category = "IC"
	set desc = "Read the description of the room you are standing in."
	room_view_open(src, FALSE)

/// Player verb: names and describes the room you are standing in.
/mob/living/human/verb/describe_room()
	set name = "Describe This Room"
	set category = "IC"
	set desc = "Give the room you are standing in a name, a short description and details visitors can look at."
	room_view_open(src, TRUE)

// --- The window -----------------------------------------------------------------

// One reader's window. It belongs to the reader, follows them, and re-reads
// the room they stand in on every refresh, so walking out of the room changes
// what it shows.
/datum/room_view
	var/mob/living/human/viewer
	var/editing = FALSE
	var/selected_detail = null
	/// The room tiles and descriptions the window last showed; edits started
	/// from a window showing an older layout are cancelled.
	var/list/shown_tiles = null
	var/shown_key = null

/datum/room_view/New(mob/living/human/H, edit)
	viewer = H
	editing = edit

/datum/room_view/Destroy()
	viewer = null
	return ..()

var/global/datum/topic_state/room_view/room_view_state = new

/datum/topic_state/room_view/can_use_topic(datum/room_view/V, mob/user)
	if (!istype(V) || V.viewer != user || !ishuman(user) || !nano_viewer_present(user))
		return STATUS_CLOSE
	return max(STATUS_UPDATE, user.shared_nano_interaction())

/// Opens H's room window, in edit mode when edit is TRUE.
/proc/room_view_open(mob/living/human/H, edit)
	if (!istype(H) || !H.client && !agent_character_for(H))
		return
	if (!map || !map.persistence)
		to_chat(H, SPAN_WARNING("Rooms can only be described on persistent worlds."))
		return
	if (!room_description_can_look(H))
		to_chat(H, SPAN_WARNING("You cannot take in your surroundings right now."))
		return
	var/datum/room_view/V
	for (var/datum/nanoui/ui in H.open_uis)
		if (istype(ui.src_object, /datum/room_view))
			V = ui.src_object
			break
	if (!V)
		V = new /datum/room_view(H, edit)
	else
		V.editing = edit
	V.ui_interact(H)

/// Returns the room tiles and marker the viewer stands in, as list(tiles, marker).
/// Returns the room tiles and descriptions the viewer stands in, as list(tiles, markers).
/datum/room_view/proc/current_room()
	var/list/tiles = room_description_tiles(get_turf(viewer), storey_of(viewer))
	return list(tiles, room_description_all(tiles, storey_of(viewer)))

// After a prompt: the description to write to, or null when the room's
// walls or descriptions changed while the viewer was typing.
/// Returns the writable description after a prompt, or null when the room changed since before_tiles and before_key.
/datum/room_view/proc/write_target(list/before_tiles, before_key)
	var/list/now = room_description_tiles(get_turf(viewer), storey_of(viewer))
	if (!room_description_same_tiles(before_tiles, now) || room_description_key(room_description_all(now, storey_of(viewer))) != before_key)
		to_chat(viewer, SPAN_WARNING("The room changed while you were writing, so nothing was saved. Look Around again."))
		return null
	return room_description_for_writing(viewer)

/datum/room_view/ui_actions(ui_key)
	return list("detail", "exit", "landmark", "name_place", "rename_exit", "keep", "edit_mode", "set_name", "set_text", "add_detail", "edit_detail", "remove_detail", "clear")

/datum/room_view/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (user != viewer)
		return
	// A reader who can no longer look (blinded, knocked out) loses the window.
	if (!room_description_can_look(viewer))
		GLOB.nanomanager.close_user_uis(viewer, src)
		return
	var/list/room = current_room()
	var/list/tiles = room[1]
	var/list/markers = room[2]
	shown_tiles = tiles
	shown_key = room_description_key(markers)
	// May the viewer change every description here? (One, or each of a joined room's.)
	var/refusal = room_description_refusal(viewer, tiles, null)
	for (var/obj/structure/room_description/D in markers)
		refusal = room_description_refusal(viewer, tiles, D)
		if (refusal)
			break
	if (selected_detail)
		var/found = FALSE
		for (var/obj/structure/room_description/D in markers)
			if (selected_detail in D.detail_names())
				found = TRUE
		if (!found)
			selected_detail = null
	var/list/sections = room_view_sections(tiles, markers, refusal)
	var/list/towns = editing ? null : faction_town_here_section(viewer) // faction_towns.dm
	if (towns)
		sections += list(towns)
	open_tgui(user, ui_key, "panel.tmpl", room_view_title(markers), 460, editing ? 560 : 380, list("sections" = sections), ui, force_open, room_view_state, TRUE)

/datum/room_view/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (user != viewer || !room_description_can_look(viewer))
		return TRUE
	var/value = params["value"]
	switch (action)
		if ("detail")
			selected_detail = (istext(value) && selected_detail != value) ? value : null
			return TRUE
		if ("edit_mode")
			editing = !editing
			return TRUE
		if ("exit")
			room_description_walk_exit(viewer, value)
			return TRUE
		if ("landmark") // place_landmarks.dm
			var/obj/structure/place_landmark/L = istext(value) ? locate(value) : null
			if (istype(L) && (L in place_landmarks_near(viewer, PLACE_LANDMARK_NEARBY)))
				place_landmark_walk(viewer, L)
			return TRUE
		if ("name_place")
			place_landmark_name_here(viewer)
			return TRUE
	// Every change below is refused when the window showed an older layout,
	// prompts, then rechecks the room and the right to change it, since the
	// walls may have changed or the reader moved or lost the deed meanwhile.
	var/client/asker = viewer.client
	var/list/before_tiles = room_description_tiles(get_turf(viewer), storey_of(viewer))
	var/list/before_markers = room_description_all(before_tiles, storey_of(viewer))
	var/before_key = room_description_key(before_markers)
	if (!room_description_same_tiles(before_tiles, shown_tiles) || before_key != shown_key)
		to_chat(viewer, SPAN_WARNING("This room has changed since the window last showed it. Check it again before editing."))
		return TRUE
	var/obj/structure/room_description/D = before_markers.len ? before_markers[1] : null
	switch (action)
		if ("keep")
			var/obj/structure/room_description/keep = istext(value) ? locate(value) : null
			if (!istype(keep) || !(keep in before_markers) || before_markers.len < 2)
				return TRUE
			var/sure = player_alert(viewer, "Keep [length(keep.room_name) ? keep.room_name : "this description"] for the whole room and erase the other [before_markers.len - 1]?", "Keep one description", list("Keep it", "Cancel"))
			if (sure != "Keep it" || viewer.client != asker)
				return TRUE
			var/list/now = room_description_tiles(get_turf(viewer), storey_of(viewer))
			if (!room_description_same_tiles(before_tiles, now) || room_description_key(room_description_all(now, storey_of(viewer))) != before_key)
				to_chat(viewer, SPAN_WARNING("The room changed while you were deciding, so nothing was erased. Look Around again."))
				return TRUE
			if (room_description_keep(viewer, keep))
				to_chat(viewer, SPAN_NOTICE("You keep one description for the whole room."))
			return TRUE
		if ("set_name")
			var/typed = player_input(viewer, "Name this room (up to [ROOM_DESC_NAME_MAX] letters).", "Room name", D ? D.room_name : "", "text", null, TRUE)
			if (isnull(typed) || viewer.client != asker)
				return TRUE
			D = write_target(before_tiles, before_key)
			if (D && D.set_room_name(typed))
				to_chat(viewer, SPAN_NOTICE("You name the room."))
		if ("set_text")
			var/typed = player_input(viewer, "Describe the room in a sentence or two (up to [ROOM_DESC_TEXT_MAX] letters). Put a detail's name in \[brackets\] so visitors know to look at it.", "Room description", D ? D.room_text : "", "message", null, TRUE)
			if (isnull(typed) || viewer.client != asker)
				return TRUE
			D = write_target(before_tiles, before_key)
			if (D && D.set_room_text(typed))
				to_chat(viewer, SPAN_NOTICE("You describe the room."))
		if ("add_detail", "edit_detail")
			var/old_name = action == "edit_detail" ? value : null
			if (old_name && (!D || !(old_name in D.detail_names())))
				return TRUE
			if (!old_name && D && length(D.detail_names()) >= ROOM_DESC_DETAILS)
				to_chat(viewer, SPAN_WARNING("A room can have [ROOM_DESC_DETAILS] details. Remove one first."))
				return TRUE
			var/typed_name = player_input(viewer, "What can visitors look at? One or two words, such as notches or mantel.", "Detail", old_name ? old_name : "", "text", null, TRUE)
			if (isnull(typed_name) || viewer.client != asker)
				return TRUE
			var/typed_text = player_input(viewer, "What do they see when they look at it (up to [ROOM_DESC_DETAIL_TEXT_MAX] letters)?", "Detail", old_name ? D.room_details[old_name] : "", "message", null, TRUE)
			if (isnull(typed_text) || viewer.client != asker)
				return TRUE
			D = write_target(before_tiles, before_key)
			if (D && D.set_detail(typed_name, typed_text, old_name))
				to_chat(viewer, SPAN_NOTICE("You add the detail."))
			else if (D)
				to_chat(viewer, SPAN_WARNING("That detail needs a name and a description, and a name the room does not already use."))
		if ("rename_exit")
			var/list/exits = room_description_exits(room_description_tiles(get_turf(viewer), storey_of(viewer)), storey_of(viewer))
			var/list/exit = istext(value) ? exits[value] : null
			if (!exit)
				return TRUE
			var/typed = player_input(viewer, "Name this way out (up to [ROOM_DESC_EXIT_NAME_MAX] letters), such as front door or cellar stairs. Leave it empty for its plain name.", "Exit", D ? D.exit_name(value, exit[1]) : exit[1], "text", null, TRUE)
			if (isnull(typed) || viewer.client != asker)
				return TRUE
			D = write_target(before_tiles, before_key)
			if (D && D.rename_exit(value, typed))
				to_chat(viewer, SPAN_NOTICE("You name the exit."))
		if ("remove_detail")
			D = write_target(before_tiles, before_key)
			if (D && istext(value) && D.remove_detail(value))
				to_chat(viewer, SPAN_NOTICE("You remove the detail."))
		if ("clear")
			if (!D)
				return TRUE
			var/sure = player_alert(viewer, "Erase this room's name, description and details?", "Clear description", list("Erase", "Keep"))
			if (sure != "Erase" || viewer.client != asker)
				return TRUE
			D = write_target(before_tiles, before_key)
			if (D)
				qdel(D)
				to_chat(viewer, SPAN_NOTICE("You erase the room's description."))
	if (D && !QDELETED(D) && !D.has_text())
		qdel(D)
	return TRUE

#undef ROOM_DESC_MAX_TILES
#undef ROOM_DESC_NAME_MAX
#undef ROOM_DESC_TEXT_MAX
#undef ROOM_DESC_DETAILS
#undef ROOM_DESC_DETAIL_NAME_MAX
#undef ROOM_DESC_DETAIL_TEXT_MAX
#undef ROOM_DESC_EXITS
#undef ROOM_DESC_EXIT_NAME_MAX

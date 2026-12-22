// Safe rooms on the TDM Barracks (Val, 2026-12-06): a corridor of empty
// rooms on level 3, up the stairs from the annex hallway. A player claims one
// room at a time at the panel by its door. While the owner stays connected
// to the Barracks the room is loaded: what they leave in it is theirs, only
// they may take or move it, and only the owner and the players in their
// party may come in. Nobody fights or hurts anybody in a safe room. When
// the owner leaves the server, or unloads the room (or an admin does), the
// things in it are written to the owner's safe room record and the room
// empties for the next player. The next claim, of any room, puts them back.
//
// Records are plain JSON, one file per account (docs/safe-room-records.md),
// world independent (items through the equipment codec, places as offsets
// in the room) and leased while a world has them loaded, so another world
// that shares or syncs the folder never loads the same room twice.

#define SAFE_ROOM_SCHEMA 1
#define SAFE_ROOM_KIND "civ13_safe_room"
#define SAFE_ROOM_ITEMS 64 // top-level things a room keeps
#define SAFE_ROOM_NODES 2048 // saved items, counting what they hold
#define SAFE_ROOM_PARTY 8
#define SAFE_ROOM_LEASE_SECONDS 900 // a loaded room renews its lease on every save
#define SAFE_ROOM_WATCH 100 // deciseconds between looks for owners who left
#define SAFE_ROOM_AUTOSAVE 1200 // deciseconds between saves of a loaded room
#define SAFE_ROOM_DIR_FILE "config/safe_rooms_dir.txt"

/mob/living/human/var/tmp/barracks_safe_room_pacified = FALSE

var/global/datum/barracks_safe_rooms/barracks_safe_rooms = null

/// Returns the safe room registry, creating it on first use.
/proc/barracks_safe_room_registry()
	if (!barracks_safe_rooms)
		barracks_safe_rooms = new
	return barracks_safe_rooms

// -- the record store -------------------------------------------------------------

/datum/safe_room_store
	var/dir = "data/safe_rooms/"
	var/origin = null
	var/last_error = null

/datum/safe_room_store/New()
	..()
	if (fexists(SAFE_ROOM_DIR_FILE))
		var/line = trim(replacetext(file2text(SAFE_ROOM_DIR_FILE), ascii2text(13), ""))
		var/newline = findtext(line, "\n")
		if (newline)
			line = trim(copytext(line, 1, newline))
		if (length(line))
			line = replacetext(line, "\\", "/")
			dir = copytext(line, length(line)) == "/" ? line : "[line]/"
	origin = "[shard_group && shard_group.group ? shard_group.group : "local"]:[shard_group && shard_group.region ? shard_group.region : world.port]"

/// Returns the record file path for ckey, or null when ckey is not a plain ckey.
/datum/safe_room_store/proc/path_for(owner)
	if (!istext(owner) || !length(owner) || ckey(owner) != owner || length(owner) > 64)
		return null
	return "[dir][owner].json"

/// Returns a new empty record for owner.
/datum/safe_room_store/proc/blank(owner)
	return list("schema" = SAFE_ROOM_SCHEMA, "kind" = SAFE_ROOM_KIND, "ckey" = owner, "revision" = 0, "updated" = null, "origin" = null, "lease" = null, "party" = list(), "items" = list())

/// Records message as the last error and returns null.
/datum/safe_room_store/proc/fail(message)
	last_error = message
	return null

/// Reads owner's record, a blank one when there is none. Returns null when the file is unreadable or invalid: it is left as it is.
/datum/safe_room_store/proc/read(owner)
	last_error = null
	var/path = path_for(owner)
	if (!path)
		return fail("not a valid account")
	if (!fexists(path))
		return blank(owner)
	var/list/R = null
	try
		R = json_decode(file2text(path))
	catch
		R = null
	if (!valid(R, owner))
		return fail("the saved room could not be read ([last_error ? last_error : "not a safe room record"])")
	return R

/// Returns TRUE when R is a well formed record of owner. Sets last_error when it is not.
/datum/safe_room_store/proc/valid(list/R, owner)
	if (!islist(R) || R["schema"] != SAFE_ROOM_SCHEMA || R["kind"] != SAFE_ROOM_KIND || R["ckey"] != owner)
		last_error = "wrong schema or owner"
		return FALSE
	if (!isnum(R["revision"]) || !islist(R["party"]) || !islist(R["items"]))
		last_error = "missing fields"
		return FALSE
	var/list/party = R["party"]
	if (party.len > SAFE_ROOM_PARTY)
		last_error = "party too large"
		return FALSE
	for (var/member in party)
		if (!istext(member) || ckey(member) != member)
			last_error = "bad party member"
			return FALSE
	var/list/items = R["items"]
	if (items.len > SAFE_ROOM_ITEMS)
		last_error = "too many items"
		return FALSE
	var/datum/extraction_equipment_codec/codec = new
	var/nodes = 0
	for (var/list/entry in items)
		if (!islist(entry) || !isnum(entry["x"]) || !isnum(entry["y"]) || !codec.validate(entry["equipment"]))
			last_error = "bad item entry"
			return FALSE
		var/list/equipment = entry["equipment"]
		var/list/graph = equipment["nodes"]
		nodes += graph.len
	if (items.len != length(R["items"]) || nodes > SAFE_ROOM_NODES)
		last_error = "bad item list"
		return FALSE
	var/list/lease = R["lease"]
	if (!isnull(lease) && (!islist(lease) || !istext(lease["origin"]) || !istext(lease["until"])))
		last_error = "bad lease"
		return FALSE
	return TRUE

/// Returns the origin holding a live lease on R that is not this world, or null.
/datum/safe_room_store/proc/leased_elsewhere(list/R)
	var/list/lease = R["lease"]
	if (!islist(lease) || lease["origin"] == origin)
		return null
	if (!shared_records.unix_after(lease["until"], shared_records.now_unix()))
		return null // expired: its world stopped without letting go
	return lease["origin"]

/// Writes record R of owner, bumping its revision. Returns TRUE when it reached the disk.
/datum/safe_room_store/proc/write(owner, list/R)
	last_error = null
	var/path = path_for(owner)
	if (!path || !islist(R))
		fail("not a valid account")
		return FALSE
	R["revision"] = R["revision"] + 1
	R["updated"] = shared_records.now_unix()
	R["origin"] = origin
	var/text = json_encode(R)
	var/temporary = "[path].new"
	fdel(temporary)
	// text2file may end the file with a line break: compare what was asked for.
	if (!text2file(text, temporary) || copytext(file2text(temporary), 1, length(text) + 1) != text)
		fdel(temporary)
		fail("could not write [temporary]")
		return FALSE
	fdel(path)
	if (!fcopy(temporary, path))
		fail("could not replace [path]")
		return FALSE
	fdel(temporary)
	return TRUE

/// Returns a new lease of this world on a record.
/datum/safe_room_store/proc/lease()
	return list("origin" = origin, "until" = shared_records.unix_add(shared_records.now_unix(), SAFE_ROOM_LEASE_SECONDS))

// -- rooms --------------------------------------------------------------------------

// Marks a room's south-west floor tile and its size. The panel with the same
// room_id stands in the corridor by its door; people leave the room there.
/obj/effect/barracks_safe_room
	name = "safe room"
	icon = null
	invisibility = 101
	anchored = TRUE
	var/room_id = 0
	var/width = 6
	var/height = 6

/obj/effect/barracks_safe_room/New()
	..()
	if (room_id)
		barracks_safe_room_registry().add_marker(src)

/area/caribbean/barracks/safe_room
	name = "Barracks Safe Room"
	icon_state = "yellow"

/area/caribbean/barracks/safe_room/corridor
	name = "Barracks Safe Room Corridor"
	icon_state = "green1"

// Only the owner, their party and admins come into a claimed room; nobody into an empty one.
/area/caribbean/barracks/safe_room/Entered(atom/movable/A, atom/OldLoc)
	..()
	if (type != /area/caribbean/barracks/safe_room || !ismob(A) || !barracks_safe_rooms)
		return
	var/mob/M = A
	if (!M.client || isobserver(M) || M.client.holder)
		return
	var/datum/barracks_safe_room/R = barracks_safe_rooms.room_at(get_turf(M))
	if (R && R.admits(M))
		return
	var/turf/back = isturf(OldLoc) && !(R && R.contains(OldLoc)) ? OldLoc : (R ? R.exit_turf() : null)
	if (back)
		M.forceMove(back)
	to_chat(M, SPAN_WARNING(R && R.owner ? "This is [R.owner_key]'s safe room. Only their party may come in." : "This room is empty. Claim it at the panel by the door."))

/datum/barracks_safe_room
	var/id = 0
	var/turf/corner = null
	var/width = 6
	var/height = 6
	var/obj/structure/barracks/safe_room_panel/panel = null
	var/obj/structure/simple_door/key_door/faction_door/barracks/safe_room/door = null
	var/owner = null // ckey
	var/ready = FALSE // loaded and open: the doors stay locked until then
	var/owner_key = null
	var/list/record = null
	var/last_save = 0
	var/busy = FALSE

/// Returns the room's floor tiles.
/datum/barracks_safe_room/proc/turfs()
	if (!corner)
		return list()
	return block(corner, locate(corner.x + width - 1, corner.y + height - 1, corner.z))

/// Returns TRUE when tile T is in the room.
/datum/barracks_safe_room/proc/contains(turf/T)
	return corner && T && T.z == corner.z && T.x >= corner.x && T.x < corner.x + width && T.y >= corner.y && T.y < corner.y + height

/// Returns the corridor tile people step out to.
/datum/barracks_safe_room/proc/exit_turf()
	return panel ? get_turf(panel) : null

/// Returns the party ckeys of the loaded room.
/datum/barracks_safe_room/proc/party()
	return record && islist(record["party"]) ? record["party"] : list()

/// Returns TRUE when mob M may be in the room.
/datum/barracks_safe_room/proc/admits(mob/M)
	if (!owner || !ready || !M || !M.ckey)
		return FALSE
	return M.ckey == owner || (M.ckey in party())

/// Returns TRUE when M is a player whose presence keeps the room loaded: connected and not a ghost.
/datum/barracks_safe_room/proc/counts_as_player(mob/M)
	return M.client && !isobserver(M)

/// Returns the connected players standing in the room.
/datum/barracks_safe_room/proc/players_inside()
	. = list()
	for (var/turf/T in turfs())
		for (var/mob/M in T) // any storey: everyone in the room counts
			if (counts_as_player(M))
				. += M

/// Locks or unlocks the door, shutting it first when it locks.
/datum/barracks_safe_room/proc/set_ready(value)
	ready = value
	if (!ready && door && door.state)
		var/turf/exit = exit_turf()
		for (var/mob/M in storey_contents(get_turf(door), door))
			if (exit)
				M.forceMove(exit)
		if (!door.isSwitchingStates)
			door.Close()
	door?.update_icon()

/// Returns the things lying loose in the room, the room's storage.
/datum/barracks_safe_room/proc/stored_items()
	. = list()
	for (var/turf/T in turfs())
		for (var/obj/item/I in T) // any storey: everything in the room is stored
			if (I.loc == T && !I.anchored)
				. += I

/datum/barracks_safe_rooms
	var/list/rooms = list()
	var/list/by_owner = list() // ckey -> room
	var/datum/safe_room_store/store = null
	var/watching = FALSE
	var/last_refusal = null // why the last unload did not happen

/datum/barracks_safe_rooms/New()
	..()
	store = new

/// Returns the room with id, creating its entry.
/datum/barracks_safe_rooms/proc/room_by_id(id)
	for (var/datum/barracks_safe_room/R in rooms)
		if (R.id == id)
			return R
	var/datum/barracks_safe_room/R = new
	R.id = id
	rooms += R
	return R

/// Registers a room marker.
/datum/barracks_safe_rooms/proc/add_marker(obj/effect/barracks_safe_room/marker)
	var/datum/barracks_safe_room/R = room_by_id(marker.room_id)
	R.corner = get_turf(marker)
	R.width = max(1, marker.width)
	R.height = max(1, marker.height)

/// Registers a room panel.
/datum/barracks_safe_rooms/proc/add_panel(obj/structure/barracks/safe_room_panel/P)
	var/datum/barracks_safe_room/R = room_by_id(P.room_id)
	R.panel = P

/// Registers a room door.
/datum/barracks_safe_rooms/proc/add_door(obj/structure/simple_door/key_door/faction_door/barracks/safe_room/D)
	var/datum/barracks_safe_room/R = room_by_id(D.room_id)
	R.door = D

/// Returns the room containing tile T, or null.
/datum/barracks_safe_rooms/proc/room_at(turf/T)
	if (!T)
		return null
	for (var/datum/barracks_safe_room/R in rooms)
		if (R.contains(T))
			return R
	return null

/// Returns the room owned by ckey, or null.
/datum/barracks_safe_rooms/proc/room_of(owner)
	return owner ? by_owner[owner] : null

/// Claims room R for H and puts back what H's record holds. Returns TRUE on success.
/datum/barracks_safe_rooms/proc/claim(mob/living/human/H, datum/barracks_safe_room/R)
	if (!istype(H) || !H.ckey || !R || !R.corner || R.busy)
		return FALSE
	if (R.owner)
		to_chat(H, SPAN_WARNING("This room is taken."))
		return FALSE
	if (room_of(H.ckey))
		to_chat(H, SPAN_WARNING("You already have a safe room loaded (room [room_of(H.ckey):id]). Unload it first."))
		return FALSE
	R.busy = TRUE
	. = FALSE
	var/list/record = store.read(H.ckey)
	if (!record)
		to_chat(H, SPAN_WARNING("Your safe room could not be loaded: [store.last_error]. Ask an admin to look at it; nothing was changed."))
	else if (store.leased_elsewhere(record))
		to_chat(H, SPAN_WARNING("Your safe room is open on another server ([store.leased_elsewhere(record)]). Unload it there first."))
	else if (R.owner || room_of(H.ckey))
		to_chat(H, SPAN_WARNING("This room was just taken."))
	else
		record["lease"] = store.lease()
		if (!store.write(H.ckey, record))
			to_chat(H, SPAN_WARNING("Your safe room could not be opened: [store.last_error]."))
		else
			R.owner = H.ckey
			R.owner_key = H.key
			R.record = record
			R.last_save = world.time
			by_owner[H.ckey] = R
			var/restored = restore(R, record["items"])
			R.set_ready(TRUE) // the door unlocks only once everything is back
			R.panel?.update_icon()
			to_chat(H, SPAN_NOTICE("Safe room [R.id] is yours[restored ? "; [restored] thing\s from your last visit are back in it" : ""]. It stays loaded while you are on this server. Only you can take what is in it, and only your party can come in. Use <b>Safe Room</b> in the Barracks tab to invite people, trade or unload it."))
			log_game("TDM barracks: [H.key] claimed safe room [R.id] (revision [record["revision"]]).")
			watch()
			. = TRUE
	R.busy = FALSE

/// Builds the saved items into room R. Returns how many came back.
/datum/barracks_safe_rooms/proc/restore(datum/barracks_safe_room/R, list/items)
	. = 0
	var/datum/extraction_equipment_codec/codec = new
	for (var/list/entry in items)
		var/turf/T = locate(R.corner.x + clamp(round(entry["x"]), 0, R.width - 1), R.corner.y + clamp(round(entry["y"]), 0, R.height - 1), R.corner.z)
		if (T && codec.decode(entry["equipment"], T))
			.++

/// Returns list(entries, lost) for what lies in room R: saved entries and the things the record cannot keep.
/datum/barracks_safe_rooms/proc/snapshot(datum/barracks_safe_room/R)
	var/list/entries = list()
	var/list/lost = list()
	var/nodes = 0
	var/datum/extraction_equipment_codec/codec = new
	for (var/obj/item/I in R.stored_items())
		var/list/equipment = entries.len < SAFE_ROOM_ITEMS ? codec.encode(I, TRUE, FALSE) : null
		var/list/graph = equipment ? equipment["nodes"] : null
		if (!graph || nodes + graph.len > SAFE_ROOM_NODES)
			lost += I
			continue
		nodes += graph.len
		var/turf/T = I.loc
		entries += list(list("x" = T.x - R.corner.x, "y" = T.y - R.corner.y, "equipment" = equipment))
	return list(entries, lost)

/// Saves room R to its owner's record, keeping the lease when keep_lease. Returns TRUE when written.
/datum/barracks_safe_rooms/proc/save(datum/barracks_safe_room/R, keep_lease = TRUE)
	if (!R || !R.owner || !R.record)
		return FALSE
	var/list/snap = snapshot(R)
	var/list/record = R.record.Copy()
	record["items"] = snap[1]
	record["lease"] = keep_lease ? store.lease() : null
	if (!store.write(R.owner, record))
		log_game("TDM barracks: could not save [R.owner]'s safe room: [store.last_error]")
		return FALSE
	R.record = record
	R.last_save = world.time
	return TRUE

/// Saves and empties room R. Returns TRUE when it was unloaded.
/datum/barracks_safe_rooms/proc/unload(datum/barracks_safe_room/R, reason = "unloaded")
	last_refusal = null
	if (!R || !R.owner || R.busy)
		return FALSE
	var/list/inside = R.players_inside()
	if (inside.len)
		last_refusal = "[english_list(inside)] [inside.len == 1 ? "is" : "are"] still inside"
		return FALSE // never with anyone in it: the watch loop tries again
	R.busy = TRUE
	R.set_ready(FALSE) // lock the door before anything moves
	var/list/snap = snapshot(R)
	var/list/lost = snap[2]
	if (!save(R, FALSE))
		last_refusal = "it could not be saved ([store.last_error])"
		R.set_ready(TRUE)
		R.busy = FALSE
		return FALSE // keep it loaded: nothing is lost, the next look tries again
	var/turf/exit = R.exit_turf()
	for (var/turf/T in R.turfs())
		for (var/mob/M in T) // any storey: the whole room is emptied
			if (exit)
				M.forceMove(exit)
	for (var/obj/item/I in R.stored_items())
		qdel(I)
	var/old_owner = R.owner
	var/old_key = R.owner_key
	barracks_safe_room_close_trades(R)
	by_owner -= old_owner
	R.owner = null
	R.owner_key = null
	R.record = null
	R.busy = FALSE
	R.panel?.update_icon()
	var/client/C = directory[old_owner]
	if (C)
		to_chat(C, SPAN_NOTICE("Your safe room was [reason] and saved.[lost.len ? " [lost.len] thing\s in it could not be kept and [lost.len == 1 ? "was" : "were"] cleared away." : ""]"))
	log_game("TDM barracks: [old_key]'s safe room [R.id] [reason][lost.len ? ", [lost.len] unkeepable things cleared" : ""].")
	return TRUE

/// Loop that unloads rooms whose owners left the server and saves the others now and then.
/datum/barracks_safe_rooms/proc/watch()
	set waitfor = FALSE
	if (watching)
		return
	watching = TRUE
	while (by_owner.len)
		sleep(SAFE_ROOM_WATCH)
		for (var/owner in by_owner.Copy())
			var/datum/barracks_safe_room/R = by_owner[owner]
			if (!R || R.busy)
				continue
			if (!directory[owner])
				unload(R, "unloaded when you left the server")
			else if (world.time - R.last_save >= SAFE_ROOM_AUTOSAVE)
				save(R)
	watching = FALSE

/// Returns TRUE when tile T belongs to a loaded room (the Barracks reset leaves those alone).
/proc/barracks_safe_room_loaded_at(turf/T)
	if (!barracks_safe_rooms || !T)
		return FALSE
	var/datum/barracks_safe_room/R = barracks_safe_rooms.room_at(T)
	return R && R.owner

// -- what a safe room refuses -------------------------------------------------------

/// Returns TRUE (and tells user) when user may not take or move AM because it is in somebody else's loaded room.
/proc/barracks_safe_room_take_refused(mob/user, atom/movable/AM)
	if (!barracks_safe_rooms || !user || !AM)
		return FALSE
	if (user.client && user.client.holder)
		return FALSE
	var/atom/top = AM.loc
	while (top && !isturf(top))
		if (ismob(top))
			return FALSE // carried by someone: theirs to handle
		top = top.loc
	if (!isturf(top) || !istype(get_area(top), /area/caribbean/barracks/safe_room))
		return FALSE
	var/datum/barracks_safe_room/R = barracks_safe_rooms.room_at(top)
	if (!R || !R.owner || R.owner == user.ckey)
		return FALSE
	to_chat(user, SPAN_WARNING("Only [R.owner_key] can take or move things in this room. Ask them for a trade."))
	return TRUE

/// Returns TRUE (and tells user) when user may not lay hands on target with a fighting intent in a safe room.
/proc/barracks_safe_room_refuses(mob/user, mob/target)
	if (!barracks_safe_rooms || !user || !target || user == target || user.a_intent == I_HELP)
		return FALSE
	if (!istype(get_area(target), /area/caribbean/barracks/safe_room) && !istype(get_area(user), /area/caribbean/barracks/safe_room))
		return FALSE
	to_chat(user, SPAN_WARNING("Nobody fights in the safe rooms."))
	return TRUE

/// Makes H unable to fight inside safe rooms and gives it back outside.
/proc/barracks_safe_room_pacify(mob/living/human/H, area/B)
	var/peaceful = istype(B, /area/caribbean/barracks/safe_room)
	if (peaceful && !H.pacifist)
		H.pacifist = TRUE
		H.barracks_safe_room_pacified = TRUE
	else if (!peaceful && H.barracks_safe_room_pacified)
		H.pacifist = FALSE
		H.barracks_safe_room_pacified = FALSE

// -- the door panel ---------------------------------------------------------------

/obj/structure/barracks/safe_room_panel
	name = "safe room panel"
	desc = "Claim the room behind it, or see whose it is."
	icon_state = "rent"
	density = FALSE
	var/room_id = 0

/obj/structure/barracks/safe_room_panel/New()
	..()
	if (room_id)
		barracks_safe_room_registry().add_panel(src)
	name = "safe room [room_id] panel"

/obj/structure/barracks/safe_room_panel/update_icon()
	var/datum/barracks_safe_room/R = barracks_safe_rooms ? barracks_safe_rooms.room_by_id(room_id) : null
	icon_state = R && R.owner ? "securearea" : "rent"

/obj/structure/barracks/safe_room_panel/examine(mob/user)
	..()
	var/datum/barracks_safe_room/R = barracks_safe_rooms ? barracks_safe_rooms.room_by_id(room_id) : null
	if (user && R)
		to_chat(user, SPAN_NOTICE(R.owner ? "Safe room [room_id] belongs to [R.owner_key] while they are here." : "Safe room [room_id] is free. Click to claim it."))

/obj/structure/barracks/safe_room_panel/attack_hand(mob/user)
	if (!user || !user.client || !ishuman(user))
		return
	var/datum/barracks_safe_rooms/S = barracks_safe_room_registry()
	var/datum/barracks_safe_room/R = S.room_by_id(room_id)
	if (!R.owner)
		var/datum/barracks_safe_room/mine = S.room_of(user.ckey)
		if (mine)
			to_chat(user, SPAN_WARNING("You already have safe room [mine.id]. Unload it with <b>Safe Room</b> first to move."))
			return
		if (WWinput(user, "Claim safe room [room_id]? It stays loaded while you are on this server, and holds what you left in your safe room last time. You can have one room at a time.", "Safe room [room_id]", "Claim it", list("Claim it", "Not now")) == "Claim it")
			S.claim(user, R)
		return
	if (R.owner == user.ckey || user.client.holder)
		barracks_safe_room_menu(user.client, R)
		return
	to_chat(user, SPAN_NOTICE("Safe room [room_id] belongs to [R.owner_key]. [R.admits(user) ? "You are in their party." : "Ask them to invite you into their party."]"))

// -- the door -------------------------------------------------------------------------
// Locked until its room is claimed and loaded, and again once it unloads. A
// loaded room's door opens for the owner, their party and admins, and for
// anyone inside on the way out.

/obj/structure/simple_door/key_door/faction_door/barracks/safe_room
	name = "safe room door"
	faction = null
	var/room_id = 0

/obj/structure/simple_door/key_door/faction_door/barracks/safe_room/New()
	..()
	if (room_id)
		barracks_safe_room_registry().add_door(src)
	name = "safe room [room_id] door"

/// Returns TRUE when the door opens for user.
/obj/structure/simple_door/key_door/faction_door/barracks/safe_room/proc/safe_room_admits(mob/user)
	if (!user || !ismob(user))
		return FALSE
	if (user.client && user.client.holder)
		return TRUE
	var/datum/barracks_safe_room/R = barracks_safe_rooms ? barracks_safe_rooms.room_by_id(room_id) : null
	if (!R || !R.owner || !R.ready)
		return FALSE
	return R.contains(get_turf(user)) || R.admits(user)

/obj/structure/simple_door/key_door/faction_door/barracks/safe_room/door_hand_locked(mob/user)
	return !safe_room_admits(user)

/obj/structure/simple_door/key_door/faction_door/barracks/safe_room/door_locked_against(mob/M)
	return !safe_room_admits(M)

/obj/structure/simple_door/key_door/faction_door/barracks/safe_room/examine(mob/user)
	to_chat(user, "\icon[src] That's \a [src].")
	var/datum/barracks_safe_room/R = barracks_safe_rooms ? barracks_safe_rooms.room_by_id(room_id) : null
	to_chat(user, SPAN_NOTICE(R && R.owner && R.ready ? "It opens for [R.owner_key] and their party." : "It is locked until someone claims the room at the panel and it finishes loading."))

/obj/structure/simple_door/key_door/faction_door/barracks/safe_room/Bumped(atom/user)
	if (!ismob(user))
		return
	if (safe_room_admits(user))
		if (!state && !isSwitchingStates)
			Open()
		return
	var/mob/M = user
	if (!door_noise_ready())
		return
	M.visible_message(SPAN_NOTICE("[M] knocks at the door."), SPAN_NOTICE("You knock at the door. It opens only for the room's owner and their party."))
	playsound(get_turf(src), "doorknock", 75, TRUE)

// -- the owner's menu ---------------------------------------------------------------

/// Verb: the player's safe room, or an admin's list of loaded rooms.
/client/proc/barracks_safe_room()
	set name = "Safe Room"
	set category = "Barracks"
	if (!map || map.ID != MAP_TDM_BARRACKS)
		to_chat(src, SPAN_NOTICE("This server has no safe rooms."))
		return
	var/datum/barracks_safe_rooms/S = barracks_safe_room_registry()
	var/datum/barracks_safe_room/R = S.room_of(ckey)
	if (holder)
		var/list/options = list()
		if (R)
			options["My room ([R.id])"] = R
		for (var/datum/barracks_safe_room/other in S.rooms)
			if (other.owner && other != R)
				options["Room [other.id]: [other.owner_key]"] = other
		if (!options.len)
			to_chat(src, SPAN_NOTICE("No safe room is loaded. Claim one at a panel in the corridor above the annex."))
			return
		var/choice = WWinput(src, "Which safe room?", "Safe rooms", options[1], options + "Cancel")
		if (choice && options[choice])
			barracks_safe_room_menu(src, options[choice])
		return
	if (!R)
		var/list/memberships = list()
		for (var/datum/barracks_safe_room/other in S.rooms)
			if (other.owner && (ckey in other.party()))
				memberships += "[other.owner_key] (room [other.id])"
		to_chat(src, SPAN_NOTICE("You have no safe room loaded. Claim a free one at the panels in the corridor up the stairs from the annex hallway.[memberships.len ? " You are in the party of: [english_list(memberships)]." : ""]"))
		if (memberships.len && WWinput(src, "Leave a safe room party?", "Safe room parties", "Stay", list("Leave one", "Stay")) == "Leave one")
			var/choice = WWinput(src, "Leave which party?", "Safe room parties", memberships[1], memberships + "Cancel")
			for (var/datum/barracks_safe_room/other in S.rooms)
				if (choice == "[other.owner_key] (room [other.id])")
					barracks_safe_room_party_remove(other, ckey, src)
		return
	barracks_safe_room_menu(src, R)

/// Shows the manage menu of room R to client C (its owner or an admin).
/proc/barracks_safe_room_menu(client/C, datum/barracks_safe_room/R)
	if (!C || !R || !R.owner || (C.ckey != R.owner && !C.holder))
		return
	var/mine = C.ckey == R.owner
	var/list/party_names = R.party()
	var/list/options = list()
	if (mine)
		options += "Invite to party"
		if (party_names.len)
			options += "Remove from party"
		options += "Trade with someone here"
	options += "Unload the room"
	options += "Close"
	var/choice = WWinput(C, "Safe room [R.id] of [R.owner_key]: [R.stored_items().len] of [SAFE_ROOM_ITEMS] spaces used. Party: [party_names.len ? english_list(party_names) : "nobody yet"].", "Safe room [R.id]", "Close", options)
	if (!C || !R.owner || (C.ckey != R.owner && !C.holder))
		return
	switch (choice)
		if ("Invite to party")
			barracks_safe_room_invite(C, R)
		if ("Remove from party")
			var/who = WWinput(C, "Remove who from your party? They are walked out if they are inside.", "Safe room party", party_names[1], party_names + "Cancel")
			if (who in R.party())
				barracks_safe_room_party_remove(R, who, C)
		if ("Trade with someone here")
			barracks_safe_room_start_trade(C, R)
		if ("Unload the room")
			if (WWinput(C, "Unload safe room [R.id]? Everything in it is saved and comes back the next time [mine ? "you claim" : "its owner claims"] a room. Everyone must be out of it first.", "Unload safe room", "Keep it", list("Unload", "Keep it")) != "Unload")
				return
			if (!mine && C.holder)
				log_admin("[key_name(C)] unloaded [R.owner_key]'s safe room [R.id].")
				message_admins("[key_name_admin(C)] unloaded [R.owner_key]'s safe room [R.id].")
			if (!barracks_safe_rooms.unload(R, mine ? "unloaded" : "unloaded by an admin"))
				to_chat(C, SPAN_WARNING("The room stays loaded: [barracks_safe_rooms.last_refusal]. A room only unloads with nobody inside."))
			else if (!mine)
				to_chat(C, SPAN_NOTICE("Safe room [R.id] unloaded and saved."))

/// Asks a player chosen by C, the owner of R, to join R's party.
/proc/barracks_safe_room_invite(client/C, datum/barracks_safe_room/R)
	if (R.party().len >= SAFE_ROOM_PARTY)
		to_chat(C, SPAN_WARNING("Your party is full ([SAFE_ROOM_PARTY])."))
		return
	var/list/options = list()
	for (var/client/other in clients)
		if (other != C && other.mob && ishuman(other.mob) && !(other.ckey in R.party()))
			options[other.key] = other
	if (!options.len)
		to_chat(C, SPAN_NOTICE("Nobody else here can be invited."))
		return
	var/name = WWinput(C, "Invite who into your safe room party? Party members may come into your room; only you can take things in it.", "Safe room party", options[1], options + "Cancel")
	var/client/target = options[name]
	if (!target)
		return
	to_chat(C, SPAN_NOTICE("Asked [target.key] to join your party."))
	if (WWinput(target, "[C.key] invites you into their safe room party (room [R.id]). You may come into their room.", "Safe room invitation", "Decline", list("Join", "Decline")) != "Join")
		if (C)
			to_chat(C, SPAN_NOTICE("[target ? target.key : "They"] did not join."))
		return
	if (!C || !target || R.owner != C.ckey || (target.ckey in R.party()) || R.party().len >= SAFE_ROOM_PARTY)
		return
	var/list/record = R.record.Copy()
	var/list/party = record["party"]
	record["party"] = party.Copy() + target.ckey
	var/list/old = R.record
	R.record = record
	if (!barracks_safe_rooms.save(R))
		R.record = old
		to_chat(C, SPAN_WARNING("The party could not be saved: [barracks_safe_rooms.store.last_error]."))
		return
	to_chat(C, SPAN_NOTICE("[target.key] joined your safe room party."))
	to_chat(target, SPAN_NOTICE("You joined [C.key]'s safe room party: room [R.id], in the corridor up the stairs from the annex hallway."))

/// Takes member out of R's party, walking them out of the room. C is who asked.
/proc/barracks_safe_room_party_remove(datum/barracks_safe_room/R, member, client/C)
	if (!R || !R.owner || !(member in R.party()))
		return FALSE
	var/list/record = R.record.Copy()
	var/list/party = record["party"]
	record["party"] = party.Copy() - member
	var/list/old = R.record
	R.record = record
	if (!barracks_safe_rooms.save(R))
		R.record = old
		if (C)
			to_chat(C, SPAN_WARNING("The party could not be saved: [barracks_safe_rooms.store.last_error]."))
		return FALSE
	var/client/M = directory[member]
	if (M && M.mob && R.contains(get_turf(M.mob)) && R.exit_turf())
		M.mob.forceMove(R.exit_turf())
	barracks_safe_room_close_trades(R, member)
	if (M)
		to_chat(M, SPAN_NOTICE("You are no longer in [R.owner_key]'s safe room party."))
	if (C && C != M)
		to_chat(C, SPAN_NOTICE("[member] is no longer in the party."))
	return TRUE

#undef SAFE_ROOM_SCHEMA
#undef SAFE_ROOM_KIND
#undef SAFE_ROOM_ITEMS
#undef SAFE_ROOM_NODES
#undef SAFE_ROOM_PARTY
#undef SAFE_ROOM_LEASE_SECONDS
#undef SAFE_ROOM_WATCH
#undef SAFE_ROOM_AUTOSAVE
#undef SAFE_ROOM_DIR_FILE

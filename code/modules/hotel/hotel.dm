// Hotel Delphine: rooms where people meet, played in the page inside Discord (tools/discord_activity, docs/hotel.md).
//
// A guest is a few numbers, not a mob: where they are, what they wear and what they are doing. The page draws them with
// the game's own limbs, dances and clothes (hotel_looks.dm), and works out every movement by itself. So a room only
// tells what changes, as numbered events that all pages in it read, and a walk is one event however long it is.
// Hotel Delphine's own world opens the hotel while it starts (hotel_delphine.dm). Any other opens it when the page asks,
// which only a world whose host gave it the scope "hotel" answers.

/// Tenths of a second a step takes, straight and across a corner.
#define HOTEL_STEP 5
#define HOTEL_STEP_ACROSS 7
/// And one onto or off a flight of stairs, which are half the flight each.
#define HOTEL_STEP_STAIRS 9
/// Tenths of a second a guest stays after their page was last heard of.
#define HOTEL_GONE 400
#define HOTEL_SAY_LONGEST 120
/// Lines a guest may say in so many tenths of a second.
#define HOTEL_SAY_MOST 4
#define HOTEL_SAY_TIME 60
/// How often a drink is sipped from, and how many sips it holds.
#define HOTEL_SIP 90
#define HOTEL_SIPS 4
#define HOTEL_PRIVATE_KEPT 100
#define HOTEL_DANCE_PROMPT_INTERVAL 450

/// The hotel, or null while it is closed.
var/global/datum/hotel/hotel = null

/datum/hotel
	/// Room id = /datum/hotel_room.
	var/list/rooms = list()
	/// Guest id = /datum/hotel_guest.
	var/list/guests = list()
	var/next_guest = 1
	var/next_room_num = 1
	/// Everything somebody wears as text = the id of that look, look id = its normalized spec, and look id = what the page needs to draw it (hotel_looks.dm).
	var/list/looks = list()
	var/list/look_specs = list()
	var/list/drawn = list()
	var/next_look_id = 1
	var/drawing_looks = FALSE
	/// Look ids waiting to be drawn on the shared model.
	var/list/to_draw = list()
	/// Wears the clothes and holds the poses the page asks for.
	var/mob/living/human/dummy/hotel_model/model = null // owned
	/// Optional override for persistence directory (defaults to data/hotel).
	var/data_dir = null
	/// Persisted guest profiles keyed by Discord player id.
	var/list/profiles = list()
	/// Active mutes and bans keyed by Discord player id, plus audit log.
	var/list/mutes = list()
	var/list/bans = list()
	var/list/mod_log = list()
	/// Private per-player event inboxes (whispers, doorbell notices): player -> list("number", "events").
	var/list/whispers = list()
	/// Next automatic Dance Hall sync callout time.
	var/next_dance_prompt = 0

/// Wears the hotel's clothes. It has no place on the map, never lives a tick and is on no list of people.
/mob/living/human/dummy/hotel_model
	should_save = FALSE
	persistence_restored = TRUE // no starting kit of a people or nomad spawn hook for it

/mob/living/human/dummy/hotel_model/New()
	..()
	unregister_living_mob(src)
	human_mob_list -= src
	mob_list -= src

/mob/living/human/dummy/hotel_model/nomads_spawn(area/birth_area = null)
	return

/datum/hotel_guest
	var/id
	/// Who plays them: a Discord user id.
	var/player
	var/name
	var/datum/hotel_room/room
	/// The tile they stand on, or are stepping onto.
	var/x = 1
	var/y = 1
	/// The storey, 0 on the ground. On a flight of stairs it is half a storey more.
	var/z = 0
	var/dir = SOUTH
	/// The tiles still ahead of them, each list(x, y, storey), and when they reach the one they are stepping onto.
	var/list/path = null
	var/arrives = 0
	/// The thing they are walking to, and the one they are using.
	var/datum/hotel_thing/going_to = null
	/// The dance they start once the step under way is done.
	var/then_dance = null
	var/datum/hotel_thing/using = null
	/// What they are doing: null for standing, or the name of a move (hotel_move()), and since when.
	var/doing = null
	var/since = 0
	/// What they wear: body, face, hair, modular clothes or tailored C13CLOTH designs, and the look made of it.
	var/outfit = 1
	var/hair = "Short Hair"
	var/hair_colour = "#4a3020"
	var/list/hair_design = null
	var/facial_hair = "Shaved"
	var/facial_colour = ""
	var/eye_colour = "#5a4028"
	var/skin = 0
	var/woman = FALSE
	var/custom_under = ""
	var/under_fabric = ""
	var/suit = ""
	var/shoes = ""
	var/head = ""
	var/glasses = ""
	var/neck = ""
	var/neck_colour = "#8b2635"
	var/gloves = ""
	var/belt = ""
	var/look
	var/badge = "guest"
	/// Sips left in the cup in their hand, kind of drink, and when the next one is.
	var/sips = 0
	var/drink = null
	var/want_drink = null
	var/next_sip = 0
	var/heard = 0
	/// When their last lines were said, last report time, and Dance Hall streak.
	var/list/said = list()
	var/last_report = 0
	var/dance_streak = 0

/// Opens the hotel, or returns it when it is open.
/proc/hotel_open()
	if (hotel)
		return hotel
	hotel = new
	hotel.next_look_id = rand(1, 90) * 10000 // pages keep the pictures of a look by its id, also those from before a restart
	hotel.model = new /mob/living/human/dummy/hotel_model(null)
	for (var/id in hotel_plans())
		var/list/plan = hotel_plans()[id]
		var/datum/hotel_room/R = new /datum/hotel_room(id, plan)
		R.is_public = TRUE
		if (isnum(plan["max_guests"]))
			R.max_guests = plan["max_guests"]
		hotel.rooms[id] = R
	hotel.load_data()
	hotel.next_dance_prompt = world.time + HOTEL_DANCE_PROMPT_INTERVAL
	hotel.keep_going()
	return hotel

/// Closes the hotel: everybody is out.
/proc/hotel_close()
	if (!hotel)
		return
	for (var/id in hotel.guests)
		hotel.leave(hotel.guests[id])
	QDEL_NULL(hotel.model)
	hotel = null

/// Moves the guests on for as long as the hotel is open.
/datum/hotel/proc/keep_going()
	set waitfor = FALSE
	while (hotel == src)
		for (var/id in guests)
			var/datum/hotel_guest/G = guests[id]
			if (world.time > G.heard + HOTEL_GONE)
				leave(G)
				continue
			G.go_on()
		if (world.time >= next_dance_prompt)
			next_dance_prompt = world.time + HOTEL_DANCE_PROMPT_INTERVAL
			for (var/id in list("dancehall", "rave"))
				var/datum/hotel_room/DH = rooms[id]
				if (DH && DH.guests.len)
					DH.start_dance_prompt()
		sleep(world.tick_lag)

/// Returns the guest a player is, or null.
/datum/hotel/proc/guest_of(player)
	for (var/id in guests)
		var/datum/hotel_guest/G = guests[id]
		if (G.player == player)
			return G
	return null

/// Lets a player in under a name. Returns their guest, or the reason why not as text.
/datum/hotel/proc/enter(player, name, datum/hotel_room/room, list/accolades = null)
	player = "[player]"
	if (is_banned(player))
		return "You are banned from Hotel Delphine."
	name = trim(hotel_plain_text(name, 20))
	if (length(name) < 2)
		return "Choose a name of 2 to 20 letters."
	for (var/id in guests)
		var/datum/hotel_guest/other = guests[id]
		if (other.player != player && lowertext(other.name) == lowertext(name))
			return "Somebody here is called that already."
	sync_accolades(player, accolades)
	var/datum/hotel_guest/G = guest_of(player)
	if (!G)
		G = new
		G.id = "[next_guest++]"
		G.player = player
		if (!apply_profile(G))
			G.dress_at_random()
		guests[G.id] = G
	G.heard = world.time
	if (G.name != name && G.room)
		G.room.tell("name", G.id, name)
	G.name = name
	G.wear()
	save_guest_profile(G)
	if (G.room != room)
		G.move_to(room)
	return G

/// A guest leaves the hotel.
/datum/hotel/proc/leave(datum/hotel_guest/G)
	G.stop()
	G.room?.tell("out", G.id)
	G.room?.guests -= G
	G.room?.cards_left()
	G.room = null
	guests -= G.id

/// Appends a private event to a single player's inbox (never placed in room events).
/datum/hotel/proc/tell_private(player, what, ...)
	player = "[player]"
	var/list/box = whispers[player]
	if (!islist(box))
		box = list("number" = 0, "events" = list())
		whispers[player] = box
	var/list/event = args.Copy(2)
	box["number"] = box["number"] + 1
	event.Insert(1, box["number"])
	var/list/evlist = box["events"]
	evlist += list(event)
	if (evlist.len > HOTEL_PRIVATE_KEPT)
		evlist.Cut(1, evlist.len - HOTEL_PRIVATE_KEPT + 1)

/// Reads private events for `player` after sequence number `after`.
/datum/hotel/proc/private_news(player, after = 0)
	player = "[player]"
	var/list/box = whispers[player]
	if (!islist(box))
		return list("number" = 0, "events" = list())
	var/num = box["number"]
	var/list/evlist = box["events"]
	if (!isnum(after) || after <= 0 || after < num - evlist.len)
		return list("number" = num, "events" = evlist.Copy())
	if (after >= num)
		return list("number" = num, "events" = list())
	return list("number" = num, "events" = evlist.Copy(evlist.len - (num - after) + 1))

/// Sends a private whisper from one guest to another player/guest. Never broadcast to the room.
/datum/hotel/proc/send_whisper(datum/hotel_guest/from, target, text)
	var/rem = mute_remaining(from.player)
	if (rem > 0)
		return "You are muted for [rem] more seconds."
	text = trim(hotel_plain_text(text, HOTEL_SAY_LONGEST))
	if (!length(text))
		return null
	var/blocked = hotel_filter_text(text)
	if (blocked)
		return blocked
	while (from.said.len && from.said[1] < world.time - HOTEL_SAY_TIME)
		from.said.Cut(1, 2)
	if (from.said.len >= HOTEL_SAY_MOST)
		return "You're talking too fast. Wait a moment."
	var/tplayer = resolve_player_id(target)
	var/datum/hotel_guest/dest = tplayer ? guest_of(tplayer) : null
	if (!dest)
		return "That guest is not online."
	if (dest.player == from.player)
		return "You can't whisper to yourself."
	from.said += world.time
	tell_private(dest.player, "whisper", from.id, from.player, from.name, dest.player, text, world.realtime)
	tell_private(from.player, "whisper", from.id, from.player, from.name, dest.player, text, world.realtime)
	return null

/// Returns text without markup, line breaks or odd spaces, cut to a length.
/proc/hotel_plain_text(text, longest)
	if (!istext(text))
		return ""
	var/static/regex/unwanted = null
	if (!unwanted)
		unwanted = regex(@"[\x00-\x1f\x7f<>]", "g")
	return copytext_char(unwanted.Replace(text, " "), 1, longest + 1)

// ---- What a guest does ----

/// Goes to another room, through its door.
/datum/hotel_guest/proc/move_to(datum/hotel_room/target)
	stop()
	if (room)
		room.tell("out", id)
		room.guests -= src
		room.cards_left()
	room = target
	var/list/at = target.free_door()
	x = at[1]
	y = at[2]
	z = 0
	dir = target.storeys > 1 ? NORTH : SOUTH // the hall's doors are at its south end
	target.guests += src
	target.tell("in", row())

/// Returns what a page needs to know of this guest.
/datum/hotel_guest/proc/row()
	. = list(
		"id" = id,
		"player" = player,
		"name" = name,
		"x" = x,
		"y" = y,
		"z" = z,
		"dir" = dir,
		"look" = look,
		"doing" = doing,
		"since" = since,
		"on" = using?.id,
		"cup" = sips > 0,
		"drink" = sips > 0 ? drink : null,
		"badge" = badge,
		"muted" = hotel.mute_remaining(player) > 0)
	if (path)
		.["path"] = list(list(x, y, z)) + path
		.["at"] = arrives

/// Starts something, or with null just stands.
/datum/hotel_guest/proc/do_this(what)
	if (doing == what && !what)
		return
	doing = what
	since = world.time
	room.tell("do", id, doing, since, x, y, dir, using?.id, z)

/// One movement over whatever they are doing.
/datum/hotel_guest/proc/act(name)
	room.tell("act", id, name, world.time)

/// Lets go of what they use and forgets where they were going.
/datum/hotel_guest/proc/stop()
	going_to = null
	path = null
	then_dance = null
	if (using)
		if (using.user == src)
			using.user = null
		using = null

/// Walks to a tile, or as near as anybody can get. Returns FALSE when there is no way.
/datum/hotel_guest/proc/go_to(to_x, to_y, to_z, datum/hotel_thing/thing = null)
	var/list/way = room.way(x, y, z, to_x, to_y, to_z, thing, src)
	if (!way)
		return FALSE
	var/moving = !!path
	stop()
	going_to = thing
	doing = null
	if (!way.len)
		if (!moving)
			arrive()
			return TRUE
	// Somebody in the middle of a step finishes that first.
	if (!moving || arrives < world.time)
		arrives = world.time
	path = way
	room.tell("walk", id, list(list(x, y, z)) + way, arrives)
	return TRUE

/// Takes the steps that are due.
/datum/hotel_guest/proc/go_on()
	while (path && world.time >= arrives)
		if (!path.len)
			path = null
			arrive()
			break
		var/list/next = path[1]
		path.Cut(1, 2)
		var/dx = next[1] - x
		var/dy = next[2] - y
		var/climbs = next[3] != z
		x = next[1]
		y = next[2]
		z = next[3]
		dir = hotel_way(dx, dy)
		arrives += climbs ? HOTEL_STEP_STAIRS : (dx && dy ? HOTEL_STEP_ACROSS : HOTEL_STEP)
	if (sips > 0 && world.time >= next_sip && !path && (doing == null || doing == "sit"))
		next_sip = world.time + HOTEL_SIP
		act("sip")
		if (!--sips)
			addtimer(CALLBACK(src, PROC_REF(wear)), 12) // the cup is empty

/// Returns the direction of a step.
/proc/hotel_way(dx, dy)
	return (dx > 0 ? EAST : (dx < 0 ? WEST : 0)) | (dy > 0 ? NORTH : (dy < 0 ? SOUTH : 0))

/// The walk is over: uses the thing at its end, or stands.
/datum/hotel_guest/proc/arrive()
	var/datum/hotel_thing/thing = going_to
	going_to = null
	if (then_dance)
		. = then_dance
		then_dance = null
		dance(.)
		return
	if (thing && !QDELETED(thing) && thing.room == room)
		thing.used_by(src)
	else
		do_this(null)

/// Says something to everybody in the room. Returns why not, or null.
/datum/hotel_guest/proc/say(text)
	var/rem = hotel.mute_remaining(player)
	if (rem > 0)
		return "You are muted for [rem] more seconds."
	text = trim(hotel_plain_text(text, HOTEL_SAY_LONGEST))
	if (!length(text))
		return null
	var/blocked = hotel_filter_text(text)
	if (blocked)
		return blocked
	while (said.len && said[1] < world.time - HOTEL_SAY_TIME)
		said.Cut(1, 2)
	if (said.len >= HOTEL_SAY_MOST)
		return "You're talking too fast. Wait a moment."
	said += world.time
	room.tell("say", id, text)
	return null

/// Starts a dance from the list, or stops dancing. Returns why not, or null.
/datum/hotel_guest/proc/dance(name)
	if (name && !(name in hotel_dances()))
		return "Nobody here knows that dance."
	if (path && name)
		// Only the step under way is finished first.
		var/list/keep = (arrives <= world.time && path.len) ? list(path[1]) : list()
		var/list/end = keep.len ? keep[1] : list(x, y, z)
		if (end[3] != round(end[3]) && path.len > keep.len)
			keep += list(path[keep.len + 1]) // nobody dances on the stairs
		stop()
		path = keep
		then_dance = name
		room.tell("walk", id, list(list(x, y, z)) + keep, arrives)
		return null
	if (!name)
		if (findtext(doing, "dance:") == 1)
			do_this(null)
		return null
	if (using)
		stop()
	do_this("dance:[name]")
	return null

#undef HOTEL_STEP
#undef HOTEL_STEP_ACROSS
#undef HOTEL_STEP_STAIRS
#undef HOTEL_GONE
#undef HOTEL_SAY_LONGEST
#undef HOTEL_SAY_MOST
#undef HOTEL_SAY_TIME
#undef HOTEL_SIP
#undef HOTEL_SIPS
#undef HOTEL_PRIVATE_KEPT
#undef HOTEL_DANCE_PROMPT_INTERVAL

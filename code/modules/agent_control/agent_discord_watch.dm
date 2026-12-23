// The play-in-Discord page (tools/discord_activity): the 15x15 view around a character,
// read again and again, up to 20 times a second. Who may see whom is exactly discord_view's rule
// (agent_discord_view.dm), checked on every frame. A watch numbers appearances, icons and things
// once; a frame holds only the tiles, appearances and icons that are new since the last one.
// The HUD, chat and windows are added only while the watcher plays this character from the
// page (agent_discord_play.dm). Reading changes nothing in the world.

#define DISCORD_WATCH_RADIUS 7
#define DISCORD_WATCH_PART 24000
#define DISCORD_WATCH_MAX_BYTES 4000000
#define DISCORD_WATCH_MAX_ICONS 400 // runtime icons (bodies, blended overlays) in one watch
#define DISCORD_WATCH_MAX_APPEARANCES 6000 // then the watch starts numbering again
#define DISCORD_WATCH_MAX_THINGS 20000
#define DISCORD_WATCH_MAX_TRACKS 6000 // movements of limbs
#define DISCORD_WATCH_RECENT 6 // a thing can be used this many frames after it was last shown
#define DISCORD_WATCH_RATE 200 // requests a second the page may make, under its limit in agent_control.dm
#define DISCORD_WATCH_IDLE 300 // deciseconds without a request
#define DISCORD_WATCH_BANS 50 // deciseconds between looks at the bans

/datum/agent_discord_watch
	var/id
	var/device // the page's device id (agent_discord_entry.dm)
	var/last_read = 0
	var/next_bans = 0 // when the bans are looked at again
	var/tmp/mob/living/human/watched_body // whom it shows
	var/told = 0 // how much of their play it was sent (agent_discord_play.dm)
	var/told_state
	var/ended // why their play ended, until it was sent
	var/frame = 0
	var/text // the frame being read in parts
	var/head // what is not a tile, as last sent
	var/list/cells // turf -> the tile as last sent
	var/list/wet // thing number -> how many of its lowest rows are under water
	var/list/wet_told // that, as last sent
	var/tmp/list/rigs // thing number -> the rig of somebody in view whose limbs move (agent_discord_limbs.dm)
	var/list/things // thing ref -> its number
	var/list/thing_refs // number -> thing ref
	var/list/shown_at // number -> the frame that last showed it
	var/screen // the HUD as last sent
	var/list/hud_things // the numbers of the things on it
	var/datum/agent_view_dump/dump
	var/sent_appearances = 0
	var/sent_icons = 0
	var/lobby_shown = FALSE // the setup page was sent (agent_discord_lobby.dm)

/// Starts numbering appearances, icons and things from one again.
/datum/agent_discord_watch/proc/start_over()
	dump = new
	dump.held = list()
	dump.max_runtime_icons = DISCORD_WATCH_MAX_ICONS
	things = list()
	thing_refs = list()
	shown_at = list()
	told = 0
	told_state = null
	sent_appearances = 0
	sent_icons = 0
	head = null
	screen = null
	cells = list()
	wet_told = list()
	limbs_over()

/// Returns the number of thing A, giving it one when new.
/datum/agent_discord_watch/proc/thing_id(atom/movable/A)
	var/key = ref(A)
	. = things[key]
	if (!.)
		thing_refs += key
		shown_at += frame
		. = thing_refs.len
		things[key] = .

/// Returns the thing this watch showed under number in its last frames, or null.
/datum/agent_discord_watch/proc/thing(number)
	if (!isnum(number) || number != round(number) || number < 1 || number > length(thing_refs))
		return null
	if (shown_at[number] < frame - DISCORD_WATCH_RECENT)
		return null
	var/atom/movable/A = locate(thing_refs[number])
	return ismovable(A) && !QDELETED(A) ? A : null

/// Returns the number of a thing shown in a menu, which may lie in a bag no frame shows.
/datum/agent_discord_watch/proc/menu_id(atom/movable/A)
	. = thing_id(A)
	shown_at[.] = frame + 1200

/// Reads the tiles H sees now, as turf -> list(x, y, area, turf, then per thing: appearance, step_x, step_y, number, walk time).
/// The same things agent_view_dump shows, read this way because it runs up to 20 times a second.
/datum/agent_discord_watch/proc/look(mob/living/human/H)
	. = list()
	var/turf/here = get_turf(H)
	if (!here)
		agent_fail("invalid_state", "the character is not on the map")
	var/see = H.see_invisible
	var/here_z = here.z
	var/list/basis = H.storey_sight_basis()
	var/list/hidden = basis ? storey_view_hidden(H, here, basis[1], basis[2], DISCORD_WATCH_RADIUS + 1, see) : null
	var/list/apps = dump.apps
	var/list/numbers = things
	var/list/seen_at = shown_at
	var/list/areas = list()
	var/now = frame
	rigs = list()
	var/list/wading = list()
	for (var/turf/T in view(DISCORD_WATCH_RADIUS, H))
		if (T.z != here_z)
			continue
		var/area/place = T.loc
		var/area_app = areas[place]
		if (!area_app)
			area_app = dump.app_index(place, ref(place.appearance))
			areas[place] = area_app
		var/key = ref(T.appearance)
		var/list/cell = list(T.x, T.y, area_app, apps[key] || dump.app_index(T, key))
		for (var/atom/movable/A as anything in T) // any storey: hidden leaves out what they cannot see
			if (A.invisibility > see || (hidden && hidden[A]))
				continue
			key = ref(A.appearance)
			var/app = apps[key] || dump.app_index(A, key)
			var/id = numbers[ref(A)] || thing_id(A)
			seen_at[id] = now
			// How long a walking body's step takes, for a page that draws the walk itself.
			var/glide = 0
			if (ishuman(A))
				var/mob/living/human/walker = A
				if (!walker.client)
					glide = walker.human_tile_walk_time
				if (walker.dance_rig?.kept_alpha)
					rigs["[id]"] = walker.dance_rig
				if ((walker.water_overlay || walker.drowning) && !walker.lying)
					wading["[id]"] = walker.water_click_line()
			cell += list(app, A.step_x, A.step_y, id, glide)
		.[T] = cell
	wet = wading

/// Returns the rows of the HUD: appearance, screen_loc, number and name.
/datum/agent_discord_watch/proc/hud_rows(list/shown, see)
	. = list()
	hud_things = list()
	for (var/atom/movable/O as anything in shown)
		if (!O?.screen_loc || O.invisibility > see)
			continue
		var/id = thing_id(O)
		shown_at[id] = frame
		hud_things += id
		. += list(list(dump.app_index(O, ref(O.appearance)), "[O.screen_loc]", id, "[O.name]"))

/// Builds what is new around H since the last frame as JSON text, or returns null when nothing is.
/datum/agent_discord_watch/proc/next_frame(mob/living/human/H, datum/agent_character/discord/play = null)
	if (dump.app_rows.len > DISCORD_WATCH_MAX_APPEARANCES || dump.runtime_icons >= DISCORD_WATCH_MAX_ICONS || thing_refs.len > DISCORD_WATCH_MAX_THINGS || limb_held.len > DISCORD_WATCH_MAX_TRACKS)
		start_over()
	var/first = !sent_appearances
	var/list/view = look(H)
	var/turf/here = get_turf(H)
	var/list/masters = list()
	for (var/obj/screen/plane_master/P in agent_view_masters())
		masters += list(list("type" = "[P.type]", "appearance" = dump.app_index(P, ref(P.appearance))))
	var/list/out = list("region" = list(max(1, here.x - DISCORD_WATCH_RADIUS), max(1, here.y - DISCORD_WATCH_RADIUS), min(world.maxx, here.x + DISCORD_WATCH_RADIUS), min(world.maxy, here.y + DISCORD_WATCH_RADIUS), here.z),
		"center" = list(here.x, here.y), "see_invisible" = H.see_invisible, "plane_masters" = masters,
		"me" = thing_id(H), "name" = H.real_name, "in_game" = H.client ? 1 : 0, "asleep" = H.inducedSSD ? 1 : 0, "playing" = play ? 1 : 0)
	var/now = json_encode(out)
	var/changed = first || now != head
	head = now
	var/list/new_cells = list()
	var/list/old_cells = cells
	cells = view
	for (var/turf/T as anything in view)
		if (!(view[T] ~= old_cells[T]))
			new_cells += list(view[T])
	var/list/gone = list()
	for (var/turf/T as anything in old_cells)
		if (!view[T])
			gone += "[T.x],[T.y]"
	if (new_cells.len || gone.len)
		changed = TRUE
	if (play && !first && !play.busy && (frame & 1))
		// Half of the frames keep the last HUD, and the things on it stay usable.
		for (var/number in hud_things)
			shown_at[number] = frame
	else if (play)
		play.busy = FALSE
		var/list/rows = hud_rows(play.screen_objects(), H.see_invisible)
		now = json_encode(rows)
		if (now != screen)
			screen = now
			changed = TRUE
			out["screen"] = rows
	else
		screen = null
	var/list/news = play ? play.news(src) : null
	if (news)
		changed = TRUE
		out["play"] = news
	if (ended && !play)
		changed = TRUE
		out["ended"] = ended
		ended = null
	if (!(wet ~= wet_told))
		changed = TRUE
		out["wet"] = wet
		wet_told = wet
	var/list/limbs = limb_news(rigs)
	rigs = null // a rig that goes must not be held
	if (limbs.len)
		changed = TRUE
		out["limbs"] = limbs
		out["tracks"] = limb_rows
		limb_rows = list()
	if (!changed)
		return null
	out["cells"] = new_cells
	out["gone"] = gone
	out["delta"] = 1
	out["flat"] = 1
	out["icon_size"] = world.icon_size
	out["map_format"] = world.map_format
	out["reset"] = first ? 1 : 0
	out["appearances"] = dump.app_rows.Copy(sent_appearances + 1)
	out["icons"] = dump.icon_rows.Copy(sent_icons + 1)
	// Sent once and never looked at again.
	for (var/i in sent_icons + 1 to dump.icon_rows.len)
		dump.icon_rows[i] = null
	for (var/i in sent_appearances + 1 to dump.app_rows.len)
		dump.app_rows[i] = null
	sent_appearances = dump.app_rows.len
	sent_icons = dump.icon_rows.len
	return json_encode(out)

/datum/agent_control
	var/list/discord_watches // Discord user id -> its watch
	var/discord_watch_id = 0

/// Agent action: the next frame of a watch, or one more part of the frame being read.
/datum/agent_control/proc/act_discord_watch(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	LAZYINITLIST(discord_watches)
	discord_watched()
	for (var/key in discord_watches)
		var/datum/agent_discord_watch/old = discord_watches[key]
		if (world.time - old.last_read > DISCORD_WATCH_IDLE)
			discord_watches -= key
	var/datum/agent_discord_watch/W = discord_watches[id]
	var/datum/agent_discord_watch/before = W
	if (!isnull(req["watch"]) && (!W || text2num("[req["watch"]]") != W.id))
		agent_fail("watch_gone", "That watch has ended.")
	var/part = round(text2num("[req["part"]]") || 1)
	if (part > 1)
		if (isnull(req["watch"]) || !W.text || text2num("[req["frame"]]") != W.frame)
			agent_fail("watch_gone", "That frame was replaced.")
	else
		var/fresh = isnull(req["watch"]) && req["new"] // the player wants to make a character (agent_discord_lobby.dm)
		if (isnull(req["watch"]) && !req["ckey"])
			var/pending = discord_character_settle_for(id) // discord_adoption.dm
			if (pending && (fresh || !agent_discord_view_body(agent_discord_player_accounts(id))))
				agent_fail("refused", pending)
		var/mob/living/human/H = isnull(req["watch"]) ? null : W.watched_body
		if (H?.stat == DEAD)
			agent_fail("died", "[H.real_name] has died.")
		if (fresh)
			H = null
		else if (!isnull(req["watch"]) && W.lobby_shown)
			H = W.watched_body // the character made on this page
			if (H && (QDELETED(H) || H.stat == DEAD || !discord_play_owned(id, H, H.persistence_owner_ckey)))
				agent_fail("absent", "That character is not living in this land.")
		else
			H = agent_discord_view_subject(id, req)
		var/device = isnull(req["watch"]) ? discord_device(req["device"]) : W.device
		if (isnull(req["watch"]) || world.time >= W.next_bans)
			var/list/ban = discord_ban(id, device, watching = TRUE)
			if (ban)
				if (!isnull(req["watch"]))
					discord_watches -= id
				agent_fail("banned", discord_ban_text(ban))
			W?.next_bans = world.time + DISCORD_WATCH_BANS
		if (isnull(req["watch"]))
			W = new
			W.id = ++discord_watch_id
			W.device = device
			W.last_read = world.time
			if (fresh)
				discord_lobby_open(id, W, req["ask"] ? TRUE : FALSE)
				if (discord_watches[id] && discord_watches[id] != before)
					agent_fail("watch_gone", "That watch has ended.") // opened again meanwhile
			W.start_over()
			discord_watches[id] = W
			audit_read(A, "discord_watch", H ? "[id] is watching [H.real_name] ([H.persistence_owner_ckey || H.ckey])" : "[id] is making a character")
		W.last_read = world.time
		var/datum/agent_character/discord/lobby/L = H ? null : discord_lobby_of(id)
		if (!H && (!L || !L.still_playing()))
			agent_fail("closed", W.ended || "Character setup was closed.")
		if (H && W.watched_body != H)
			SET_WEAK_ON(W, watched_body, H)
		var/datum/agent_character/discord/play = discord_play_session(H)
		if (play && play.discord != id)
			play = null
		if (play)
			play.page_seen = world.time
			if (!play.still_playing())
				play = null
		L?.page_seen = world.time
		W.frame++
		W.text = L ? W.lobby_frame(L) : W.next_frame(H, play)
		if (!W.text)
			return list("watch" = W.id, "same" = TRUE)
		if (length(W.text) > DISCORD_WATCH_MAX_BYTES)
			discord_watches -= id
			agent_fail("too_large", "That view is too large to send.")
	W.last_read = world.time
	// Parts are cut by characters, so a name in any script is never split inside a character.
	var/parts = max(1, -round(-length_char(W.text) / DISCORD_WATCH_PART))
	if (part < 1 || part > parts)
		agent_fail("bad_request", "part must be from 1 to [parts]")
	var/start = (part - 1) * DISCORD_WATCH_PART + 1
	. = list("watch" = W.id, "frame" = W.frame, "rate" = DISCORD_WATCH_RATE, "part" = part, "parts" = parts, "text" = copytext_char(W.text, start, start + DISCORD_WATCH_PART))
	if (part == parts)
		W.text = null

#undef DISCORD_WATCH_RADIUS
#undef DISCORD_WATCH_PART
#undef DISCORD_WATCH_MAX_BYTES
#undef DISCORD_WATCH_MAX_ICONS
#undef DISCORD_WATCH_MAX_APPEARANCES
#undef DISCORD_WATCH_MAX_THINGS
#undef DISCORD_WATCH_MAX_TRACKS
#undef DISCORD_WATCH_RECENT
#undef DISCORD_WATCH_RATE
#undef DISCORD_WATCH_IDLE
#undef DISCORD_WATCH_BANS

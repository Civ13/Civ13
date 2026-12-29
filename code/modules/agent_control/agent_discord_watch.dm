// The play-in-Discord page (tools/discord_activity): the 15x15 or 21x15 view around a character,
// read again and again, up to 20 times a second. Session registry, frame chunking, thing
// numbering, appearance deduplication, and idle reaping live on the shared core's
// /datum/discord_activity and /datum/discord_watch (core/core/modules/discord/discord_activity.dm);
// this subtype supplies Civ13's visibility, authorization, multi-storey occlusion, tilted walls,
// wading, moving limbs, and lobby framing.

#define DISCORD_WATCH_RADIUS 7
#define DISCORD_WATCH_MAX_ICONS 400 // runtime icons (bodies, blended overlays) in one watch
#define DISCORD_WATCH_MAX_TRACKS 6000 // movements of limbs
#define DISCORD_WATCH_RATE 400 // requests a second the page may make, under its limit in agent_control.dm
#define DISCORD_WATCH_RATE_BUSY 200 // and while the land has little time to spare
#define DISCORD_WATCH_IDLE 300 // deciseconds without a request
#define DISCORD_WATCH_WHOLE 1.2 // deciseconds between looks at every tile while only people move
#define DISCORD_WATCH_SWEEP 50 // deciseconds between looks for pages that stopped reading
#define DISCORD_WATCH_BANS 50 // deciseconds between looks at the bans

/datum/discord_watch/civ13
	var/tmp/mob/living/human/watched_body // whom it shows
	var/tmp/atom/last_eye // active viewport eye (watched_body, TV camera, or overwatch feed)
	var/list/wet // thing number -> how many of its lowest rows are under water
	var/list/wet_told // that, as last sent
	var/tmp/list/rigs // thing number -> the rig of somebody in view whose limbs move (agent_discord_limbs.dm)
	var/lobby_shown = FALSE // the setup page was sent (agent_discord_lobby.dm)
	var/stride_health = 0 // how well they were when a typed walk began, or at its last step
	var/tmp/list/stride_beasts // hostile animals that were near then
	var/masks_due = FALSE // the page shows dances before anybody dances, so it needs what a body is cut along (agent_discord_page.dm)

/datum/discord_watch/civ13/set_target(mob/M)
	..()
	SET_WEAK(watched_body, ishuman(M) ? M : null)

/datum/discord_watch/civ13/start_over()
	..()
	dump.max_runtime_icons = DISCORD_WATCH_MAX_ICONS
	SET_WEAK(last_eye, null)
	wet_told = list()
	limbs_over()
	new_kinds = list()
	walls_told = list()
	masks_due = !isnull(panel)

/datum/discord_watch/civ13/needs_reset()
	return ..() || (limb_held && limb_held.len > DISCORD_WATCH_MAX_TRACKS)

/datum/discord_watch/civ13/register_thing(atom/A)
	var/had = atom_to_id?[REF(A)]
	. = ..()
	if (!had && . && tilted)
		var/kind = discord_tilt_kind(A)
		if (kind)
			new_kinds["[.]"] = kind

/// Returns the tiles with somebody on them now or in the last look, when only those need reading, or null when all do.
/datum/discord_watch/civ13/lively_tiles(mob/M, turf/center, see, radius = DISCORD_WATCH_RADIUS)
	if (!center || world.time >= next_whole || center != stood || see != saw || !cells.len)
		return null
	. = mob_tiles.Copy()
	for (var/mob/OM in view(sight_from(M), M))
		if (isturf(OM.loc) && cells[OM.loc])
			.[OM.loc] = TRUE
	follow_things(.)

/// Returns the atom H is currently viewing through for Discord Activity (a live TV or overwatch camera eye, else H).
/proc/discord_watch_eye(mob/living/human/H)
	if (!ishuman(H))
		return H
	if (istype(H.using_object, /obj/structure/telecom/tv))
		var/obj/structure/telecom/tv/TV = H.using_object
		if (TV.feed_ok(H) && TV.receiver_eye && !QDELETED(TV.receiver_eye))
			return TV.receiver_eye
		TV.stop_watching(H)
	else if (istype(H.using_object, /obj/item/overwatch_laptop))
		var/obj/item/overwatch_laptop/OL = H.using_object
		if (OL.watcher == H && OL.feed_ok() && OL.watching && !QDELETED(OL.watching))
			return OL.watching
		if (OL.watcher == H)
			OL.stop_watching()
	return H

/// Reads the tiles H sees now, or of them only those with people (lively_tiles), as turf -> list(x, y, area, turf, then per thing: appearance, step_x, step_y, number, walk time).
/datum/discord_watch/civ13/proc/look(mob/living/human/H, atom/eye = null)
	. = list()
	if (!eye)
		eye = H
	var/turf/here = get_turf(eye)
	if (!here)
		agent_fail("invalid_state", "the character is not on the map")
	var/atom/view_source = (eye == H || isturf(eye.loc)) ? eye : here
	var/see = H.see_invisible
	var/here_z = here.z
	if (names_z != here_z || length(turf_names_told) > 2000)
		turf_names_told = list()
		new_turf_names = list()
		names_z = here_z
	var/list/basis = null
	var/list/hidden = null
	if (ishuman(eye))
		var/mob/living/human/EH = eye
		basis = EH.storey_sight_basis()
		level = basis ? basis[1] : 0
		hidden = basis ? storey_view_hidden(EH, here, basis[1], basis[2], max(rows, across) + 1, see) : null
	else
		level = ismovable(eye) ? storey_of(eye) : 0
		if (level)
			hidden = storey_view_hidden(null, here, level, storey_eye_earth_bound(eye), max(rows, across) + 1, see)
	var/list/apps = dump.app_by_appearance
	var/list/numbers = near || list()
	var/list/tiles = (basis || level || eye != H) ? null : lively_tiles(H, here, see, sight)
	whole = !tiles
	var/list/next = whole ? list() : numbers
	mob_tiles = list()
	var/list/seen_at = shown_at
	var/list/areas = list()
	var/now = frame_seq
	rigs = list()
	var/list/wading = list()
	var/peg_key = build_marker_key(H)
	for (var/turf/T in tiles || view(sight_from(view_source), view_source))
		if (T.z != here_z || abs(T.x - here.x) > across || abs(T.y - here.y) > rows)
			continue
		var/area/place = T.loc
		var/area_app = areas[place]
		if (!area_app)
			area_app = dump.app_index(place, place.appearance)
			areas[place] = area_app
		var/key = T.appearance
		var/tkey = "[T.x],[T.y]"
		var/tname = "[T.name]"
		var/list/cell = list(T.x, T.y, area_app, apps[key] || dump.app_index(T, key))
		for (var/atom/movable/A as anything in T) // any storey: hidden leaves out what they cannot see
			if (A.invisibility > see || (hidden && hidden[A]))
				// A builder's peg is seen by its tag, an image a game client is sent (build_markers.dm).
				var/obj/effect/build_marker/peg = A
				if (istype(peg) && peg.tag_image && build_marker_shown_to(peg, H, peg_key))
					var/peg_look = peg.tag_image.appearance
					var/peg_id = numbers[peg] || register_thing(peg)
					next[peg] = peg_id
					seen_at[peg_id] = now
					cell += list(apps[peg_look] || dump.app_index(peg.tag_image, peg_look), 0, 0, peg_id, 0)
					var/marked = build_marker_label(H, T)
					if (marked)
						tname = "[T.name] - [marked]"
				continue
			key = A.appearance
			var/mob/living/human/walker = ishuman(A) ? A : null
			// The page glides people and animals between the tiles it is sent. The body's Dream Seeker
			// step slide (pixel_w/pixel_z) would move it a second time, a tile ahead first.
			var/mob/living/stepper = isliving(A) ? A : null
			var/step_slide = stepper && stepper.step_slide_pending()
			var/app = step_slide ? dump.app_index(A, key, TRUE) : (apps[key] || dump.app_index(A, key))
			var/id = numbers[A] || register_thing(A)
			next[A] = id
			seen_at[id] = now
			var/id_key = "[id]"
			var/aname = "[A.name]"
			if (names_told[id_key] != aname)
				names_told[id_key] = aname
				new_names[id_key] = aname
			// How long a walking body's step takes, for a page that draws the walk itself.
			var/glide = 0
			if (ismob(A))
				mob_tiles[T] = TRUE
			if (stepper?.limb_rig?.kept_alpha)
				rigs["[id]"] = stepper.limb_rig
			if (walker)
				if (!walker.client)
					glide = walker.human_tile_walk_time
				if ((walker.water_overlay || walker.drowning) && !walker.lying)
					wading["[id]"] = walker.water_click_line()
			cell += list(app, A.step_x, A.step_y, id, glide)
		if (turf_names_told[tkey] != tname)
			turf_names_told[tkey] = tname
			new_turf_names[tkey] = tname
		.[T] = cell
	wet = wading
	near = next
	if (whole)
		next_whole = world.time + DISCORD_WATCH_WHOLE
		stood = here
		saw = see

/// Returns the rows of the HUD: appearance, screen_loc, number and name.
/datum/discord_watch/civ13/proc/hud_rows(list/shown, see)
	. = list()
	var/list/numbers = near_hud || list()
	var/list/next = list()
	hud_things = list()
	for (var/atom/movable/O as anything in shown)
		if (!O?.screen_loc || O.invisibility > see)
			continue
		var/id = numbers[O] || register_thing(O)
		next[O] = id
		shown_at[id] = frame_seq
		hud_things += id
		. += list(list(dump.app_index(O, O.appearance), "[O.screen_loc]", id, "[O.name]"))
	near_hud = next

// ---------------------------------------------------------------------------
// Civ13 Discord Activity coordinator

/datum/discord_activity/civ13
	idle_timeout = DISCORD_WATCH_IDLE
	sweep_interval = DISCORD_WATCH_SWEEP
	whole_interval = DISCORD_WATCH_WHOLE
	rate_normal = DISCORD_WATCH_RATE
	rate_busy = DISCORD_WATCH_RATE_BUSY
	var/tmp/sweeping = FALSE

/datum/discord_activity/civ13/fail(code, detail = "")
	agent_fail(code, detail)

/datum/discord_activity/civ13/extract_discord_id(list/req)
	return agent_discord_request_id(req)

/datum/discord_activity/civ13/resolve_discord_ckey(discord_id)
	return discord_linked_ckey(discord_id)

/datum/discord_activity/civ13/new_appearance_table()
	var/datum/discord_appearance_table/T = ..()
	T.max_runtime_icons = DISCORD_WATCH_MAX_ICONS
	return T

/datum/discord_activity/civ13/new_watch()
	var/datum/discord_watch/civ13/W = new
	W.dump = new_appearance_table()
	return W

/datum/discord_activity/civ13/proc/schedule_sweep()
	if (!sweeping && length(watches))
		sweeping = TRUE
		addtimer(CALLBACK(src, PROC_REF(sweep_tick)), DISCORD_WATCH_SWEEP)

/datum/discord_activity/civ13/proc/sweep_tick()
	reap_idle_watches()
	sweeping = length(watches) ? TRUE : FALSE
	if (sweeping)
		addtimer(CALLBACK(src, PROC_REF(sweep_tick)), DISCORD_WATCH_SWEEP)

/datum/discord_activity/civ13/check_watch_access(datum/A, discord_id, list/req, datum/discord_watch/civ13/W)
	if (!W && !req["ckey"])
		var/pending = discord_character_settle_for(discord_id) // discord_adoption.dm
		if (pending && (req["new"] || !agent_discord_view_body(agent_discord_player_accounts(discord_id))))
			fail("refused", pending)
	var/device = W ? W.device : discord_device(req["device"])
	if (!W || world.time >= W.next_bans)
		var/list/ban = discord_ban(discord_id, device, watching = TRUE)
		if (ban)
			if (W)
				on_watch_reaped(W)
				watches -= discord_id
			fail("banned", discord_ban_text(ban))
		W?.next_bans = world.time + DISCORD_WATCH_BANS
	return null

/datum/discord_activity/civ13/validate_watch_target(datum/discord_watch/civ13/W, list/req)
	var/mob/living/human/H = W.watched_body
	if (H?.stat == DEAD)
		fail("died", "[H.real_name] has died.")
	if (W.lobby_shown)
		if (H && (QDELETED(H) || H.stat == DEAD || !agent_control.discord_play_owned(W.discord_id, H, H.persistence_owner_ckey)))
			fail("absent", "That character is not living in this land.")
		if (!H)
			var/datum/agent_character/discord/lobby/L = discord_lobby_of(W.discord_id)
			if (!L || !L.still_playing())
				fail("closed", W.ended || "Character setup was closed.")
		return TRUE
	H = agent_discord_view_subject(W.discord_id, req)
	if (H?.stat == DEAD)
		fail("died", "[H.real_name] has died.")
	if (W.watched_body != H)
		W.set_target(H)
	return TRUE

/datum/discord_activity/civ13/resolve_watch_mob(datum/A, discord_id, list/req)
	if (req["new"])
		return null
	var/mob/living/human/H = agent_discord_view_subject(discord_id, req)
	if (H?.stat == DEAD)
		fail("died", "[H.real_name] has died.")
	return H

/// Keeps W.playing and the active Civ13 play or lobby session bound to the same watch.
/datum/discord_activity/civ13/proc/sync_play_watch(datum/discord_watch/civ13/W, mob/M)
	if (!W)
		return null
	var/datum/agent_character/discord/play = M ? discord_play_session(M) : null
	if (play && play.discord != W.discord_id)
		play = null
	if (play)
		play.page_seen = world.time
		if (!play.still_playing())
			play = null
	if (!play && !ishuman(M))
		var/datum/agent_character/discord/lobby/L = discord_lobby_of(W.discord_id)
		if (L)
			L.page_seen = world.time
			if (L.still_playing())
				play = L
	if (play)
		var/rebound = play.watch != W
		if (rebound)
			play.watch = W
			W.told = 0
			W.told_state = null
			W.last_screen = null
			W.busy = TRUE
			play.busy = TRUE
		W.playing = TRUE
		if (rebound && ishuman(M))
			play.hear_area(get_area(M))
		return play
	W.playing = FALSE
	return null

/datum/discord_activity/civ13/on_watch_created(datum/discord_watch/civ13/W, mob/M, list/req)
	W.device = discord_device(req["device"])
	W.next_bans = world.time + DISCORD_WATCH_BANS
	if (req["new"])
		agent_control.discord_lobby_open(W.discord_id, W, req["ask"] ? TRUE : FALSE)
		if (watches[W.discord_id] != W)
			fail("watch_gone", "That watch has ended.")
		var/datum/agent_character/discord/lobby/L = discord_lobby_of(W.discord_id)
		if (!L || !L.still_playing())
			fail("closed", W.ended || "Character setup was closed.")
	else
		W.set_target(M)
		sync_play_watch(W, M)
	schedule_sweep()

/datum/discord_activity/civ13/on_before_frame(datum/discord_watch/civ13/W, mob/M, list/req)
	sync_play_watch(W, M)
	var/tilt = req["tilt"] // null while they have not chosen: then the map decides, as in a game client
	W.tilt(isnull(tilt) ? !!map?.tilted_view : !!tilt)

/datum/discord_activity/civ13/build_lobby_frame(datum/discord_watch/civ13/W)
	var/datum/agent_character/discord/lobby/L = discord_lobby_of(W.discord_id)
	if (!L || !L.still_playing())
		fail("closed", W.ended || "Character setup was closed.")
	L.page_seen = world.time
	return W.lobby_frame(L)

/datum/discord_activity/civ13/build_watch_frame(datum/discord_watch/civ13/W)
	if (!W)
		return null
	if (W.needs_reset())
		W.start_over()
	var/mob/living/human/H = W.watched_body
	if (!ishuman(H))
		return build_lobby_frame(W)
	var/datum/discord_appearance_table/D = W.dump
	var/first = !D.sent_appearances
	var/datum/agent_character/discord/play = discord_play_session(H)
	if (play && play.discord != W.discord_id)
		play = null
	if (play && !play.still_playing())
		play = null
	if (play)
		sync_play_watch(W, H)
	else
		W.playing = FALSE
	if (play?.busy || W.busy)
		W.next_whole = 0 // what they did shows at once
	var/atom/eye = discord_watch_eye(H)
	if (eye != W.last_eye)
		SET_WEAK_ON(W, last_eye, eye)
		W.next_whole = 0
	var/list/view = W.look(H, eye)
	var/turf/here = get_turf(eye)
	var/list/planes = list()
	for (var/obj/screen/plane_master/P in agent_view_masters_for(H))
		planes += list(list("type" = "[P.type]", "appearance" = D.app_index(P, P.appearance)))
	var/new_light = !(planes ~= W.masters) // the time of day is on the plane of the light
	W.masters = planes
	var/list/out = list(
		"region" = list(max(1, here.x - W.across), max(1, here.y - W.rows), min(world.maxx, here.x + W.across), min(world.maxy, here.y + W.rows), here.z),
		"center" = list(here.x, here.y),
		"see_invisible" = H.see_invisible,
		"me" = W.register_thing(H),
		"name" = H.real_name,
		"in_game" = H.client ? 1 : 0,
		"asleep" = H.inducedSSD ? 1 : 0,
		"playing" = play ? 1 : 0,
	)
	if (W.wide)
		out["cols"] = W.across * 2 + 1
	var/now = json_encode(out)
	var/changed = first || new_light || now != W.last_head
	W.last_head = now
	var/list/new_cells = list()
	var/list/old_cells = W.cells
	for (var/turf/T as anything in view)
		if (!(view[T] ~= old_cells[T]))
			new_cells += list(view[T])
			if (W.whole && !W.mob_tiles[T])
				W.next_whole = 0 // more than people is moving: read every tile while it does
	var/list/gone = list()
	if (W.whole)
		W.cells = view
		for (var/turf/T as anything in old_cells)
			if (!view[T])
				gone += "[T.x],[T.y]"
	else
		for (var/turf/T as anything in view)
			old_cells[T] = view[T]
	if (new_cells.len || gone.len)
		changed = TRUE
	if (play && !first && !play.busy && !W.busy && !W.whole)
		// These frames keep the last HUD, and the things on it stay usable.
		for (var/number in W.hud_things)
			if (number <= W.shown_at.len)
				W.shown_at[number] = W.frame_seq
	else if (play)
		play.busy = FALSE
		W.busy = FALSE
		var/list/rows = W.hud_rows(play.screen_objects(), H.see_invisible)
		now = json_encode(rows)
		if (now != W.last_screen)
			W.last_screen = now
			changed = TRUE
			out["screen"] = rows
	else
		W.last_screen = null
		W.near_hud = null
		W.busy = FALSE
	var/list/news = play ? play.news(W) : null
	if (news)
		changed = TRUE
		out["play"] = news
	if (W.ended && !play)
		changed = TRUE
		out["ended"] = W.ended
		W.ended = null
	if (!(W.wet ~= W.wet_told))
		changed = TRUE
		out["wet"] = W.wet
		W.wet_told = W.wet
	var/list/limbs = W.limb_news(W.rigs)
	W.rigs = null // a rig that goes must not be held
	if (limbs.len || W.masks_due)
		W.masks_due = FALSE
		changed = TRUE
		out["limbs"] = limbs
		out["tracks"] = W.limb_rows
		W.limb_rows = list()
	if (W.new_names.len)
		changed = TRUE
		out["names"] = W.new_names
		W.new_names = list()
	if (W.new_turf_names.len)
		changed = TRUE
		out["turf_names"] = W.new_turf_names
		W.new_turf_names = list()
	if (!changed)
		return null
	out["plane_masters"] = W.masters
	if (W.tilted)
		W.tilt_news(out, new_cells)
	out["cells"] = new_cells
	out["gone"] = gone
	out["delta"] = 1
	out["flat"] = 1
	out["light"] = 1 // plane_masters has the time of day in it
	out["icon_size"] = world.icon_size
	out["map_format"] = world.map_format
	out["reset"] = first ? 1 : 0
	out["appearances"] = D.unsent_appearances()
	out["icons"] = D.unsent_icons()
	D.mark_sent()
	return json_encode(out)

/// Agent action: the next frame of a watch, or one more part of the frame being read.
/datum/agent_control/proc/act_discord_watch(datum/agent_identity/A, list/req)
	discord_watched()
	var/had_watch = !isnull(req["watch"])
	. = discord_activity().handle_watch(A, req)
	if (!had_watch)
		var/id = req["discord"]
		var/datum/discord_watch/civ13/W = discord_activity().watches?[id]
		var/mob/living/human/H = W?.watched_body
		audit_read(A, "discord_watch", H ? "[id] is watching [H.real_name] ([H.persistence_owner_ckey || H.ckey])" : "[id] is making a character")

#undef DISCORD_WATCH_RADIUS
#undef DISCORD_WATCH_MAX_ICONS
#undef DISCORD_WATCH_MAX_TRACKS
#undef DISCORD_WATCH_RATE
#undef DISCORD_WATCH_RATE_BUSY
#undef DISCORD_WATCH_IDLE
#undef DISCORD_WATCH_WHOLE
#undef DISCORD_WATCH_SWEEP
#undef DISCORD_WATCH_BANS
// The phone operator page's picture: the tiles around any mob, object or tile, for the
// launcher to draw (its ViewRender service). The same appearance dump character_view
// builds (agent_view.dm), without the HUD, read in parts because a Topic reply holds at
// most 64 KB. A read in the observe scope: it changes nothing in the world.
#define PANEL_VIEW_PART 24000
#define PANEL_VIEW_MAX_BYTES 4000000

/datum/agent_control
	var/list/panel_views // agent name -> list(view id, dump text)
	var/panel_view_id = 0

/// What a view of target is centred on: a mob sees for itself, a held thing shows its holder's view, anything else its tile.
/proc/agent_panel_view_center(datum/target)
	if (isturf(target))
		return target
	if (!isatom(target) || isarea(target))
		agent_fail("bad_target", "a view needs a mob, an object or a tile")
	var/atom/movable/M = target
	for (var/atom/at = M; at && !isturf(at); at = at.loc)
		if (ismob(at))
			return at
	var/turf/T = get_turf(M)
	if (!T)
		agent_fail("invalid_state", "that is not on the map")
	return T

/// Agent action: one part of the view around target (a ref), radius 1 to 7.
/datum/agent_control/proc/act_panel_view(datum/agent_identity/A, list/req)
	var/part = round(text2num("[req["part"]]") || 1)
	LAZYINITLIST(panel_views)
	var/list/held = panel_views[A.name]
	var/name = null
	if (part > 1)
		if (!held || text2num("[req["view"]]") != held[1])
			agent_fail("view_gone", "That view was replaced; start again with part 1.")
	else
		var/datum/target = agent_resolve_target(req["target"])
		if (target == "global")
			agent_fail("bad_target", "a view needs a mob, an object or a tile")
		var/radius = clamp(round(text2num("[req["radius"]]") || 7), 1, 7)
		var/atom/center = agent_panel_view_center(target)
		// The HUD stays private to the player: none of it is collected.
		var/list/dump = agent_view_dump(center, radius, null, TRUE)
		dump["provenance"] = list("truthLayer" = "live-operator-view")
		var/text = json_encode(dump)
		if (length(text) > PANEL_VIEW_MAX_BYTES)
			agent_fail("too_large", "That view is too large; use a smaller radius.")
		held = list(++panel_view_id, text)
		panel_views[A.name] = held
		name = isturf(center) ? "[center.x], [center.y], [center.z]" : "[center]"
		audit_read(A, "panel_view", "[center] ([agent_ref(center)]) radius [radius]")
	var/text = held[2]
	// Parts are cut by characters, so a name in any script is never split inside a character.
	var/parts = max(1, -round(-length_char(text) / PANEL_VIEW_PART))
	if (part < 1 || part > parts)
		agent_fail("bad_request", "part must be from 1 to [parts]")
	var/start = (part - 1) * PANEL_VIEW_PART + 1
	var/list/out = list("view" = held[1], "part" = part, "parts" = parts, "chars" = length_char(text), "text" = copytext_char(text, start, start + PANEL_VIEW_PART))
	if (name)
		out["name"] = name
	if (part == parts)
		panel_views -= A.name
	return out

#undef PANEL_VIEW_PART
#undef PANEL_VIEW_MAX_BYTES

// Live operator map view: incremental appearance/tile deltas around any mob, object or turf
// (observe scope, no HUD), for the launcher's WebPanel WebGL 2 map viewer. Reuses the same
// delta wire format as agent_discord_watch.dm, without player HUD or play controls.
#define PANEL_WATCH_PART 24000
#define PANEL_WATCH_MAX_BYTES 4000000
#define PANEL_WATCH_MAX_ICONS 400
#define PANEL_WATCH_MAX_APPEARANCES 6000
#define PANEL_WATCH_MAX_THINGS 20000
#define PANEL_WATCH_IDLE 300
#define PANEL_WATCH_MAX_SESSIONS 8

/datum/agent_panel_watch
	var/id
	var/agent_name
	var/last_read = 0
	var/frame = 0
	var/text
	var/head
	var/list/cells
	var/list/things
	var/list/thing_refs
	var/datum/agent_view_dump/dump
	var/sent_appearances = 0
	var/sent_icons = 0
	var/last_audited

/// Starts numbering appearances, icons and things from one again.
/datum/agent_panel_watch/proc/start_over()
	dump = new
	dump.held = list()
	dump.max_runtime_icons = PANEL_WATCH_MAX_ICONS
	things = list()
	thing_refs = list()
	sent_appearances = 0
	sent_icons = 0
	head = null
	cells = list()

/// Returns the numeric id of movable A within this watch, assigning one if new.
/datum/agent_panel_watch/proc/thing_id(atom/movable/A)
	var/key = ref(A)
	. = things[key]
	if (!.)
		thing_refs += key
		. = thing_refs.len
		things[key] = .

/// Reads the tiles around center within radius as turf -> list(x, y, area_app, turf_app, then per movable: app, step_x, step_y, id, glide).
/datum/agent_panel_watch/proc/look(atom/center, radius)
	. = list()
	var/turf/here = get_turf(center)
	if (!here)
		agent_fail("invalid_state", "that is not on the map")
	var/mob/M = ismob(center) ? center : null
	var/see = M ? M.see_invisible : SEE_INVISIBLE_LIVING
	var/x1 = max(1, here.x - radius)
	var/y1 = max(1, here.y - radius)
	var/x2 = min(world.maxx, here.x + radius)
	var/y2 = min(world.maxy, here.y + radius)
	var/list/apps = dump.apps
	var/list/numbers = things
	var/list/areas = list()
	for (var/turf/T in block(locate(x1, y1, here.z), locate(x2, y2, here.z)))
		var/area/place = T.loc
		var/area_app = areas[place]
		if (!area_app)
			area_app = dump.app_index(place, ref(place.appearance))
			areas[place] = area_app
		var/key = ref(T.appearance)
		var/list/cell = list(T.x, T.y, area_app, apps[key] || dump.app_index(T, key))
		for (var/atom/movable/A as anything in T)
			if (A.loc != T || A.invisibility > see)
				continue
			var/look_app = agent_view_look(A)
			key = ref(look_app)
			var/app = apps[key] || dump.app_index(look_app, key)
			var/tid = numbers[ref(A)] || thing_id(A)
			var/glide = 0
			if (ishuman(A))
				var/mob/living/human/walker = A
				if (!walker.client)
					glide = walker.human_tile_walk_time
			cell += list(app, A.step_x, A.step_y, tid, glide)
		.[T] = cell

/// Builds the incremental JSON frame around center within radius, or returns null when nothing changed.
/datum/agent_panel_watch/proc/next_frame(atom/center, radius)
	if (dump.app_rows.len > PANEL_WATCH_MAX_APPEARANCES || dump.runtime_icons >= PANEL_WATCH_MAX_ICONS || thing_refs.len > PANEL_WATCH_MAX_THINGS)
		start_over()
	var/first = !sent_appearances
	var/list/view = look(center, radius)
	var/turf/here = get_turf(center)
	var/mob/M = ismob(center) ? center : null
	var/see = M ? M.see_invisible : SEE_INVISIBLE_LIVING
	var/list/masters = list()
	for (var/obj/screen/plane_master/P in agent_view_masters_for(M))
		masters += list(list("type" = "[P.type]", "appearance" = dump.app_index(P, ref(P.appearance))))
	var/label = isturf(center) ? "[here.x], [here.y], [here.z]" : "[center]"
	var/list/out = list(
		"region" = list(max(1, here.x - radius), max(1, here.y - radius), min(world.maxx, here.x + radius), min(world.maxy, here.y + radius), here.z),
		"center" = list(here.x, here.y),
		"world_size" = list(world.maxx, world.maxy, world.maxz),
		"radius" = radius,
		"see_invisible" = see,
		"plane_masters" = masters,
		"name" = label,
		"me" = M ? thing_id(M) : 0,
	)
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
	for (var/i in sent_icons + 1 to dump.icon_rows.len)
		dump.icon_rows[i] = null
	for (var/i in sent_appearances + 1 to dump.app_rows.len)
		dump.app_rows[i] = null
	sent_appearances = dump.app_rows.len
	sent_icons = dump.icon_rows.len
	return json_encode(out)

/datum/agent_control
	var/list/panel_watches // "[watch_id]" -> /datum/agent_panel_watch
	var/panel_watch_id = 0

/// Agent action: one incremental live-view frame (or part of it) around any mob, object or tile.
/datum/agent_control/proc/act_panel_watch(datum/agent_identity/A, list/req)
	LAZYINITLIST(panel_watches)
	for (var/key in panel_watches)
		var/datum/agent_panel_watch/old = panel_watches[key]
		if (world.time - old.last_read > PANEL_WATCH_IDLE)
			panel_watches -= key
	var/req_watch = isnull(req["watch"]) ? 0 : round(text2num("[req["watch"]]") || 0)
	var/datum/agent_panel_watch/W = req_watch > 0 ? panel_watches["[req_watch]"] : null
	if (req_watch > 0 && (!W || W.agent_name != A.name))
		agent_fail("watch_gone", "That watch has ended.")
	var/part = round(text2num("[req["part"]]") || 1)
	if (part > 1)
		if (!W || !W.text || text2num("[req["frame"]]") != W.frame)
			agent_fail("watch_gone", "That frame was replaced.")
	else
		var/datum/target = agent_resolve_target(req["target"])
		if (target == "global")
			agent_fail("bad_target", "a live view needs a mob, an object or a tile")
		var/radius = clamp(round(text2num("[req["radius"]]") || 7), 1, 7)
		var/atom/center = agent_panel_view_center(target)
		if (!W)
			if (panel_watches.len >= PANEL_WATCH_MAX_SESSIONS)
				agent_fail("busy", "Too many live watches are open.")
			W = new
			W.id = ++panel_watch_id
			W.agent_name = A.name
			W.start_over()
			panel_watches["[W.id]"] = W
			audit_read(A, "panel_watch", "started [center] ([agent_ref(center)]) radius [radius]")
			W.last_audited = isturf(center) ? "turf" : agent_ref(center)
		else if (!isturf(center) && W.last_audited != agent_ref(center))
			audit_read(A, "panel_watch", "jumped to [center] ([agent_ref(center)]) radius [radius]")
			W.last_audited = agent_ref(center)
		W.last_read = world.time
		W.frame++
		W.text = W.next_frame(center, radius)
		if (!W.text)
			return list("watch" = W.id, "same" = TRUE)
		if (length(W.text) > PANEL_WATCH_MAX_BYTES)
			panel_watches -= "[W.id]"
			agent_fail("too_large", "That view is too large to send.")
	W.last_read = world.time
	var/parts = max(1, -round(-length_char(W.text) / PANEL_WATCH_PART))
	if (part < 1 || part > parts)
		agent_fail("bad_request", "part must be from 1 to [parts]")
	var/start = (part - 1) * PANEL_WATCH_PART + 1
	. = list("watch" = W.id, "frame" = W.frame, "part" = part, "parts" = parts, "text" = copytext_char(W.text, start, start + PANEL_WATCH_PART))
	if (part == parts)
		W.text = null

#undef PANEL_WATCH_PART
#undef PANEL_WATCH_MAX_BYTES
#undef PANEL_WATCH_MAX_ICONS
#undef PANEL_WATCH_MAX_APPEARANCES
#undef PANEL_WATCH_MAX_THINGS
#undef PANEL_WATCH_IDLE
#undef PANEL_WATCH_MAX_SESSIONS

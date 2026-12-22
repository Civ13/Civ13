// The play-in-Discord page (tools/discord_activity): the 15x15 view around a character,
// read again and again. Who may see whom is exactly discord_view's rule (agent_discord_view.dm),
// checked on every frame. A watch numbers appearances and icons once and sends each only in
// the first frame that shows it, so a frame of a scene already seen is little more than its
// tiles. Reading changes nothing in the world, and the HUD and type paths are left out.

#define DISCORD_WATCH_RADIUS 7
#define DISCORD_WATCH_PART 24000
#define DISCORD_WATCH_MAX_BYTES 4000000
#define DISCORD_WATCH_MAX_ICONS 400 // runtime icons (bodies, blended overlays) in one watch
#define DISCORD_WATCH_MAX_APPEARANCES 6000 // then the watch starts numbering again
#define DISCORD_WATCH_IDLE 300 // deciseconds without a request

/datum/agent_discord_watch
	var/id
	var/last_read = 0
	var/frame = 0
	var/text // the frame being read in parts
	var/scene // the tiles last sent, to answer "nothing changed"
	var/datum/agent_view_dump/dump
	var/sent_appearances = 0
	var/sent_icons = 0

/// Starts numbering appearances and icons from one again.
/datum/agent_discord_watch/proc/start_over()
	dump = new
	dump.held = list()
	dump.max_runtime_icons = DISCORD_WATCH_MAX_ICONS
	sent_appearances = 0
	sent_icons = 0
	scene = null

/// Builds the next frame around H as JSON text, or returns null when nothing in view changed.
/datum/agent_discord_watch/proc/next_frame(mob/living/human/H)
	if (dump.app_rows.len > DISCORD_WATCH_MAX_APPEARANCES || dump.runtime_icons >= DISCORD_WATCH_MAX_ICONS)
		start_over()
	var/first = !sent_appearances
	var/list/view = agent_view_dump(H, DISCORD_WATCH_RADIUS, null, TRUE, dump)
	var/list/cells = view["cells"]
	for (var/list/cell in cells)
		cell.len = 5 // without the turf's type path
		for (var/list/row in cell[5])
			row.len = 3 // and each thing's
	var/list/out = list("region" = view["region"], "center" = view["center"], "see_invisible" = view["see_invisible"], "plane_masters" = view["plane_masters"], "cells" = cells)
	var/now = json_encode(out)
	if (now == scene)
		return null
	scene = now
	out["name"] = H.real_name
	out["icon_size"] = view["icon_size"]
	out["map_format"] = view["map_format"]
	out["reset"] = first ? 1 : 0
	out["appearances"] = dump.app_rows.Copy(sent_appearances + 1)
	out["icons"] = dump.icon_rows.Copy(sent_icons + 1)
	sent_appearances = dump.app_rows.len
	sent_icons = dump.icon_rows.len
	// Sent once and never looked at again.
	for (var/i in 1 to dump.icon_rows.len)
		dump.icon_rows[i] = null
	for (var/i in 1 to dump.app_rows.len)
		dump.app_rows[i] = null
	return json_encode(out)

/datum/agent_control
	var/list/discord_watches // Discord user id -> its watch
	var/discord_watch_id = 0

/// Agent action: the next frame of a watch, or one more part of the frame being read.
/datum/agent_control/proc/act_discord_watch(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	LAZYINITLIST(discord_watches)
	for (var/key in discord_watches)
		var/datum/agent_discord_watch/old = discord_watches[key]
		if (world.time - old.last_read > DISCORD_WATCH_IDLE)
			discord_watches -= key
	var/datum/agent_discord_watch/W = discord_watches[id]
	if (!isnull(req["watch"]) && (!W || text2num("[req["watch"]]") != W.id))
		agent_fail("watch_gone", "That watch has ended.")
	var/part = round(text2num("[req["part"]]") || 1)
	if (part > 1)
		if (isnull(req["watch"]) || !W.text || text2num("[req["frame"]]") != W.frame)
			agent_fail("watch_gone", "That frame was replaced.")
	else
		var/mob/living/human/H = agent_discord_view_subject(id, req)
		if (isnull(req["watch"]))
			W = new
			W.id = ++discord_watch_id
			W.start_over()
			discord_watches[id] = W
			audit_read(A, "discord_watch", "[id] is watching [H.real_name] ([H.persistence_owner_ckey || H.ckey])")
		W.last_read = world.time
		W.text = W.next_frame(H)
		if (!W.text)
			return list("watch" = W.id, "same" = TRUE)
		W.frame++
		if (length(W.text) > DISCORD_WATCH_MAX_BYTES)
			discord_watches -= id
			agent_fail("too_large", "That view is too large to send.")
	W.last_read = world.time
	// Parts are cut by characters, so a name in any script is never split inside a character.
	var/parts = max(1, -round(-length_char(W.text) / DISCORD_WATCH_PART))
	if (part < 1 || part > parts)
		agent_fail("bad_request", "part must be from 1 to [parts]")
	var/start = (part - 1) * DISCORD_WATCH_PART + 1
	. = list("watch" = W.id, "frame" = W.frame, "part" = part, "parts" = parts, "text" = copytext_char(W.text, start, start + DISCORD_WATCH_PART))
	if (part == parts)
		W.text = null

#undef DISCORD_WATCH_RADIUS
#undef DISCORD_WATCH_PART
#undef DISCORD_WATCH_MAX_BYTES
#undef DISCORD_WATCH_MAX_ICONS
#undef DISCORD_WATCH_MAX_APPEARANCES
#undef DISCORD_WATCH_IDLE

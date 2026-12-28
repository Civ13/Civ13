// character_view: what a controlled character sees, as an appearance dump in the
// byond-devtools ingame format (appearance trees with overlays and underlays, colour
// matrices, planes and the plane masters a player's HUD builds). byond-devtools renders
// it (dump_render, or `cli.js ingame --dump`); civ13_agent.py does that for the MCP tool.
// Icons from the source tree are named by path; icons made at runtime (human bodies,
// blended overlays) are sent as base64 DMI bytes. With a player in the body the dump also
// carries the HUD (client.screen by screen_loc). The dump is built once and read in parts,
// because a Topic reply holds at most 64 KB.

#define AGENT_VIEW_PART 30000 // characters of dump text per reply
#define AGENT_VIEW_MAX_BYTES 4000000
#define AGENT_VIEW_MAX_RUNTIME_ICONS 48
#define AGENT_VIEW_MAX_ICON_BYTES 120000
#define AGENT_VIEW_MAX_SCREEN 300 // HUD objects

var/global/list/agent_view_plane_masters // built once: plane masters as a player's HUD makes them

/datum/agent_character
	var/view_text // the last dump, read in parts
	var/view_id = 0

/datum/agent_view_dump
	// Appearance -> index. In a dump used frame after frame (agent_discord_watch.dm) holding the appearances also
	// keeps their icons' refs from being given to something else.
	var/list/apps = list()
	var/list/slide_free_apps = list() // the same without the Dream Seeker walk slide
	var/list/app_rows = list()
	var/list/icons = list() // icon key -> index
	var/list/icon_rows = list()
	var/runtime_icons = 0
	var/skipped_icons = 0
	var/max_runtime_icons = AGENT_VIEW_MAX_RUNTIME_ICONS

/// Returns the index of icon in the dump's icon table, adding it when new.
/datum/agent_view_dump/proc/icon_index(icon)
	if (!icon)
		return null
	var/named = isfile(icon) && length("[icon]")
	var/key = named ? "file:[icon]" : "ref:\ref[icon]"
	if (icons[key])
		return icons[key]
	var/list/row = list("source" = named ? "[icon]" : null)
	if (!named)
		var/data = runtime_icons < max_runtime_icons ? agent_icon_base64(icon) : null
		if (data && length(data) <= AGENT_VIEW_MAX_ICON_BYTES)
			runtime_icons++
			row["base64"] = data
		else
			skipped_icons++
	icon_rows += list(row)
	icons[key] = icon_rows.len
	return icon_rows.len

/// Returns v for the dump, copying it when it is a list.
/datum/agent_view_dump/proc/value(v)
	if (islist(v))
		var/list/L = v
		return L.Copy()
	if (isnull(v) || isnum(v) || istext(v))
		return v
	return "[v]"

// Index of one appearance (an atom's, or an overlay/underlay entry), recorded once.
/// Returns the index of the appearance of source in the dump, adding it under key, that appearance, when new.
/// With no_step_slide, pixel_w/pixel_z are left out for a page that draws a walk itself.
/datum/agent_view_dump/proc/app_index(source, key, no_step_slide = FALSE)
	var/list/cache = no_step_slide ? slide_free_apps : apps
	if (cache[key])
		return cache[key]
	var/mutable_appearance/M = new(source)
	app_rows += list(null)
	var/n = app_rows.len
	cache[key] = n
	var/list/row = list(
		"icon" = icon_index(M.icon), "icon_state" = "[M.icon_state]", "dir" = M.dir,
		"layer" = M.layer, "plane" = M.plane, "pixel_x" = M.pixel_x, "pixel_y" = M.pixel_y,
		"pixel_w" = no_step_slide ? 0 : M.pixel_w, "pixel_z" = no_step_slide ? 0 : M.pixel_z, "color" = value(M.color), "alpha" = M.alpha,
		"blend_mode" = M.blend_mode, "appearance_flags" = M.appearance_flags, "invisibility" = M.invisibility,
		"filters" = length(M.filters), "maptext" = length(M.maptext) ? 1 : 0, "mouse_opacity" = M.mouse_opacity)
	// Maptext, when there is any: the markup and its box (the renderer writes it approximately).
	if (length(M.maptext))
		row["maptext_text"] = "[M.maptext]"
		row["maptext_x"] = M.maptext_x
		row["maptext_y"] = M.maptext_y
		row["maptext_width"] = M.maptext_width
		row["maptext_height"] = M.maptext_height
	var/matrix/T = M.transform
	if (T && (T.a != 1 || T.b != 0 || T.c != 0 || T.d != 0 || T.e != 1 || T.f != 0))
		row["transform"] = list(T.a, T.b, T.c, T.d, T.e, T.f)
	var/list/over = list()
	for (var/o in M.overlays)
		over += app_index(o, o)
	var/list/under = list()
	for (var/u in M.underlays)
		under += app_index(u, u)
	row["overlays"] = over
	row["underlays"] = under
	app_rows[n] = row
	return n

// A runtime icon's DMI bytes as base64: a savefile's text export carries them.
/// Returns icon I encoded as base64 text.
/proc/agent_icon_base64(icon/I)
	var/savefile/S = new
	S["i"] << I
	var/text = S.ExportText("i")
	var/open = findtext(text, "{\"")
	var/close = findlasttext(text, "\"}")
	if (!open || close <= open)
		return null
	return replacetext(replacetext(copytext(text, open + 2, close), "\n", ""), ascii2text(13), "")

/// Returns the cached list of plane master types used when dumping a view, building it on first use.
/proc/agent_view_masters()
	if (!agent_view_plane_masters)
		agent_view_plane_masters = list()
		for (var/t in subtypesof(/obj/screen/plane_master))
			if (t == /obj/screen/plane_master/light_mask && !LIGHTING_COMPOSITION_V2)
				continue
			var/obj/screen/plane_master/P = new t()
			// A plane drawn only for a filter to use ("*name", the roof mask) never shows on
			// screen. Its things are almost clear by themselves; its master makes them solid.
			if (findtext(P.render_target, "*") == 1)
				qdel(P)
				continue
			P.backdrop(null)
			agent_view_plane_masters += P
	return agent_view_plane_masters

/// Returns the plane masters as M's screen has them now: the light mask takes the time of day, and their eyes in the dark.
/proc/agent_view_masters_for(mob/M)
	. = agent_view_masters()
	for (var/obj/screen/plane_master/light_mask/P in .)
		P.backdrop(M)

/// Returns the appearance A is seen with. A mob whose limbs move is see-through behind the moving pieces
/// (limb_rig.dm), which a still picture lacks, so it is shown as it stands.
/proc/agent_view_look(atom/movable/A)
	var/mob/M = ismob(A) ? A : null
	if (!M?.limb_rig || M.alpha == M.limb_rig.kept_alpha)
		return A.appearance
	var/mutable_appearance/look = new(A.appearance)
	look.alpha = M.limb_rig.kept_alpha
	return look.appearance

// The dump for the turfs the character can see within radius; unseen tiles are left out
// (the renderer draws them black, as a player's screen would).
// extra_screen: screen objects to draw for a body nobody is playing, which has no client to
// hold them (fixtures showing a HUD part headless). no_hud: leave the player's HUD out entirely, so none of its
// appearances, icons or text reach the dump (views shown to someone else). D: a dump to go on
// numbering in, for a view read frame after frame.
/// Builds a dump of everything M can see within radius, for agent clients to render.
/proc/agent_view_dump(atom/center, radius, list/extra_screen, no_hud = FALSE, datum/agent_view_dump/D = null)
	// A mob sees with its own sight; a tile (the phone operator page) is seen as a living eye there would.
	var/mob/M = ismob(center) ? center : null
	var/see = M ? M.see_invisible : SEE_INVISIBLE_LIVING
	var/turf/here = get_turf(center)
	if (!here)
		agent_fail("invalid_state", "the character is not on the map")
	var/x1 = max(1, here.x - radius), y1 = max(1, here.y - radius)
	var/x2 = min(world.maxx, here.x + radius), y2 = min(world.maxy, here.y + radius)
	if (!D)
		D = new
	var/list/cells = list()
	var/vis = 0
	// What the storey filter keeps out of their sight (multiz/storey_sight_filter.dm). A
	// player's client holds it as blank override images; a body with no client has none,
	// so it is worked out here, and a client's own blanks are honoured too.
	var/list/basis = M ? M.storey_sight_basis() : null
	var/list/hidden = basis ? storey_view_hidden(M, here, basis[1], basis[2], radius + 1, see) : list()
	if (M && M.client)
		for (var/image/I in M.client.images)
			if (I.override && !I.icon && I.loc)
				hidden[I.loc] = TRUE
	// view() around a mob standing between tiles is a tile off to one side: read one more and keep the region.
	for (var/turf/T in view(radius + 1, M || here))
		if (T.z != here.z || T.x < x1 || T.x > x2 || T.y < y1 || T.y > y2)
			continue
		var/list/movables = list()
		for (var/atom/movable/A in T) // any storey: what this viewer sees decides
			if (A.loc != T || A.invisibility > see || hidden[A])
				continue
			var/look = agent_view_look(A)
			movables += list(list(D.app_index(look, look), A.step_x, A.step_y, "[A.type]"))
			if (length(A.vis_contents))
				vis++
		if (length(T.vis_contents))
			vis++
		cells += list(list(T.x, T.y, D.app_index(T.loc, T.loc.appearance), D.app_index(T, T.appearance), movables, "[T.type]"))
	var/list/masters = list()
	for (var/obj/screen/plane_master/P in agent_view_masters_for(M))
		masters += list(list("type" = "[P.type]", "appearance" = D.app_index(P, P.appearance)))
	// The HUD, when a player is in the body: client.screen objects with their screen_loc. A body
	// driven only through agent control has no client and so no HUD.
	var/list/screen = list()
	var/view_size = null
	var/hud = !no_hud && M && M.client
	var/list/shown = no_hud ? null : (hud ? M.client.screen : extra_screen)
	if (hud)
		view_size = M.client.view
	if (shown)
		for (var/atom/movable/O in shown)
			if (istype(O, /obj/screen/plane_master) || istype(O, /obj/screen/void_backdrop) || !O.screen_loc || O.invisibility > see)
				continue
			if (screen.len >= AGENT_VIEW_MAX_SCREEN)
				break
			screen += list(list(D.app_index(O, O.appearance), "[O.screen_loc]"))
	return list(
		"byond" = "[world.byond_version].[world.byond_build]", "icon_size" = world.icon_size, "map_format" = world.map_format,
		"maxx" = world.maxx, "maxy" = world.maxy, "maxz" = world.maxz, "region" = list(x1, y1, x2, y2, here.z),
		"center" = list(here.x, here.y), "see_invisible" = see, "time_of_day" = time_of_day, "profile" = "civ13",
		"world_time" = world.time, "vis_contents" = vis, "plane_masters" = masters, "appearances" = D.app_rows,
		"icons" = D.icon_rows, "cells" = cells, "skipped_icons" = D.skipped_icons, "screen" = screen, "view" = view_size, "hud" = hud ? 1 : 0,
		"provenance" = list("truthLayer" = "live-character-view", "character" = M ? agent_ref(M) : null))

/// Agent action: returns one part of the character's view dump.
/datum/agent_control/proc/act_character_view(datum/agent_identity/A, list/req)
	var/datum/agent_character/C = character_arg(A, req)
	var/part = round(text2num("[req["part"]]") || 1)
	if (part > 1)
		if (text2num("[req["view"]]") != C.view_id || !C.view_text)
			agent_fail("view_gone", "that view was replaced; start again with part 1")
	else
		var/radius = clamp(round(text2num("[req["radius"]]") || 7), 1, 7)
		audit_read(A, "character_view", "[C.body] ([agent_ref(C.body)])")
		C.view_text = json_encode(agent_view_dump(C.body, radius))
		C.view_id++
		if (length(C.view_text) > AGENT_VIEW_MAX_BYTES)
			C.view_text = null
			agent_fail("too_large", "the view is too large; use a smaller radius")
	var/parts = max(1, -round(-length(C.view_text) / AGENT_VIEW_PART))
	if (part < 1 || part > parts)
		agent_fail("bad_request", "part must be from 1 to [parts]")
	var/start = (part - 1) * AGENT_VIEW_PART + 1
	return list("view" = C.view_id, "part" = part, "parts" = parts, "bytes" = length(C.view_text), "text" = copytext(C.view_text, start, start + AGENT_VIEW_PART))

#undef AGENT_VIEW_PART
#undef AGENT_VIEW_MAX_BYTES
#undef AGENT_VIEW_MAX_RUNTIME_ICONS
#undef AGENT_VIEW_MAX_ICON_BYTES
#undef AGENT_VIEW_MAX_SCREEN

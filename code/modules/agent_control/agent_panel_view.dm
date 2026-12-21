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
		var/list/dump = agent_view_dump(center, radius)
		// The HUD stays private to the player.
		dump["screen"] = list()
		dump["hud"] = 0
		dump["view"] = null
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

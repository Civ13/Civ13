// Design sheet editor sessions (ship, vehicle, rail, house, harbor, train and
// the others) are kept in per-kind lazy static registries keyed by the drawing
// body. The window's close callback is the only thing that used to end one, so
// a player who disconnected, changed bodies or left the region kept their old
// body and sheet alive. These hooks retire every session when the body loses
// its player or the sheet is destroyed.

/// Returns the registries of open design sheet editors, each keyed by drawing body.
/proc/designer_session_registries()
	return list(
		ship_designers(),
		sub_designers(),
		vehicle_designers(),
		air_designers(),
		train_designers(),
		harbor_designers(),
		rail_designers(),
		house_designers(),
		contraption_designers(),
		waterworks_editors(),
		rocket_designers(),
		spacecraft_designers(),
		station_designers(),
		seabase_designers(),
		design_planner_sessions(),
	)

/// Ends one registry entry; a session datum is deleted, a sheet only forgets its upload.
/proc/designer_session_end(list/open, key)
	var/value = open[key]
	open -= key
	if (istype(value, /obj/item/ship_draught))
		var/obj/item/ship_draught/S = value
		S.upload_parts = null
	else if (istype(value, /datum) && !isatom(value))
		var/datum/D = value
		if (!QDELETED(D))
			qdel(D)

/// Ends every design sheet editor this body has open.
/mob/living/human/proc/retire_designer_sessions()
	for (var/list/open in designer_session_registries())
		if (open[src])
			designer_session_end(open, src)

/// Returns TRUE when any open design sheet editor is currently editing sheet S.
/proc/designer_session_open_for_sheet(obj/item/ship_draught/S)
	for (var/list/open in designer_session_registries())
		for (var/key in open)
			var/value = open[key]
			if (value == S)
				return TRUE
			var/datum/D = value
			if (istype(D) && !isatom(D) && ("sheet" in D.vars) && D.vars["sheet"] == S)
				return TRUE
	return FALSE

/// Ends every design sheet editor drawing on sheet S.
/proc/retire_designer_sessions_for_sheet(obj/item/ship_draught/S)
	for (var/list/open in designer_session_registries())
		for (var/key in open.Copy())
			var/value = open[key]
			if (value == S)
				open -= key
				continue
			var/datum/D = value
			if (istype(D) && !isatom(D) && ("sheet" in D.vars) && D.vars["sheet"] == S)
				designer_session_end(open, key)

/obj/item/ship_draught/Destroy()
	retire_designer_sessions_for_sheet(src)
	return ..()

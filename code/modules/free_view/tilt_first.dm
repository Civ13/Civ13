// Who starts in the Tilted View (tilt.dm). On maps meant to be seen in it everybody does, and whoever turns it off there keeps
// looking straight down for the rest of the round, also after leaving and coming back. Elsewhere it is a setting, saved with the
// player's others, so it goes with them from region to region.

/obj/map_metadata/var/tilted_view = FALSE // Whether players see this map in the Tilted View until they turn it off.
/obj/map_metadata/var/tilted_bearing = 0 // What such a map starts them with at the top of the screen: 45 is north-east, with streets and walls running to the corners.

/client/var/tmp/tilt_given = FALSE // whether this connection has had it from the map

var/global/list/tilt_declined = null // lazy: the ckeys of those who turned it off on such a map

/datum/client_preference/tilted_view
	description = "Tilted view of the world"
	key = "TILTED_VIEW"
	enabled_by_default = FALSE

/datum/client_preference/tilted_view/toggled(mob/preference_mob, enabled)
	var/client/C = preference_mob?.client
	if (!C || C.tilt_on() == !!enabled)
		return
	C.tilt_tip(enabled ? 1 : 0)
	C.tilt_chosen(enabled)

/// Whether this client's view is tilted, or on its way there.
/client/proc/tilt_on()
	return view_squash != 1 && !(free_view && !free_view.tip_to)

/// Whether this player's view should be tilted when they arrive.
/client/proc/tilt_wanted()
	if (map?.tilted_view)
		return !(ckey in tilt_declined)
	return is_preference_enabled(/datum/client_preference/tilted_view)

/mob/living/human/Login()
	. = ..()
	if (client && !client.tilt_given && client.tilt_wanted())
		addtimer(CALLBACK(client, TYPE_PROC_REF(/client, tilt_first)), 1 SECOND)

/// Gives this player the Tilted View when they arrive, if tilt_wanted(). Tries again while the view can't be turned.
/client/proc/tilt_first(tries = 20)
	if (tilt_given || !tilt_wanted() || !ishuman(mob))
		return
	tilt_view(TRUE)
	if (view_squash != 1)
		tilt_given = TRUE
		if (map?.tilted_view)
			tilt_face(TRUE)
			to_chat(src, SPAN_NOTICE("[view_turn_keys()] To look straight down instead, use <b>OOC > Tilted View</b>."))
	else if (tries > 1)
		addtimer(CALLBACK(src, PROC_REF(tilt_first), tries - 1), 3 SECONDS)

/// Turns the view to the map's own bearing with the Tilted View, and back to north without it. One the player has turned elsewhere stays.
/client/proc/tilt_face(on)
	var/bearing = map ? map.tilted_bearing : 0
	if (!bearing || !free_view || free_view.follow)
		return
	if (abs(map_turn_fold(free_view.bearing_now() - (on ? 0 : bearing))) < 1)
		free_view.turn_to(on ? bearing : 0, abs(bearing) / (TIP_TIME / 2)) // done before the tip is, which ends a turn

/// Remembers whether this player wants the Tilted View: for the round on a map that gives it to everybody, else as their setting.
/client/proc/tilt_chosen(on)
	tilt_given = TRUE
	if (!map?.tilted_view)
		set_preference(/datum/client_preference/tilted_view, on)
		return
	tilt_face(on)
	if (on)
		LAZYREMOVE(tilt_declined, ckey)
	else
		LAZYDISTINCTADD(tilt_declined, ckey)

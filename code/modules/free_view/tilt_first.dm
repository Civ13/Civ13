// Maps that are meant to be seen in the Tilted View (tilt.dm). Everybody there starts in it, and whoever turns it off keeps looking
// straight down for the rest of the round, also after leaving and coming back.

/obj/map_metadata/var/tilted_view = FALSE // Whether players see this map in the Tilted View until they turn it off.

/client/var/tmp/tilt_given = FALSE // whether this connection has had it from the map

var/global/list/tilt_declined = null // lazy: the ckeys of those who turned it off on such a map

/mob/living/human/Login()
	. = ..()
	if (map?.tilted_view && client && !client.tilt_given)
		addtimer(CALLBACK(client, TYPE_PROC_REF(/client, tilt_first)), 1 SECOND)

/// Gives this player the Tilted View when the map wants it and they haven't turned it off. Tries again while the view can't be turned.
/client/proc/tilt_first(tries = 20)
	if (tilt_given || !map?.tilted_view || (ckey in tilt_declined) || !ishuman(mob))
		return
	tilt_view(TRUE)
	if (view_squash != 1)
		tilt_given = TRUE
		to_chat(src, SPAN_NOTICE("To look straight down instead, use <b>OOC > Tilted View</b>."))
	else if (tries > 1)
		addtimer(CALLBACK(src, PROC_REF(tilt_first), tries - 1), 3 SECONDS)

/// Remembers whether this player wants the Tilted View on a map that gives it to everybody.
/client/proc/tilt_chosen(on)
	if (!map?.tilted_view)
		return
	tilt_given = TRUE
	if (on)
		LAZYREMOVE(tilt_declined, ckey)
	else
		LAZYDISTINCTADD(tilt_declined, ckey)

// The Sea Events admin verb (Fun): starts the events of naval/sea_events.dm.

/// Startup hook that adds the sea events verb to the admin fun verbs.
/hook/startup/proc/sea_events_admin_verbs()
	admin_verbs_fun |= /client/proc/sea_events
	return TRUE

/// Fun verb that starts a chosen sea event.
/client/proc/sea_events()
	set category = "Fun"
	set name = "Sea Events"
	if (!check_rights(R_FUN))
		return
	var/choice = input(src, "Which sea event?", "Sea Events") as null|anything in list("Treasure race", "Stock a strongroom", "Rogue whale", "Ghost ship", "Call off a ghost ship", "Word to every ship")
	if (!choice)
		return
	switch (choice)
		if ("Treasure race")
			var/given = sea_treasure_race()
			to_chat(src, given ? SPAN_NOTICE("Race maps went to [given] ship\s.") : SPAN_WARNING("No crewed ship is afloat here, or this world has no islet or sea mark."))
			if (given)
				message_admins("[key_name_admin(src)] started a treasure race ([given] ships).")
		if ("Stock a strongroom")
			var/turf/T = get_turf(mob)
			if (!T)
				return
			var/lots = input(src, "How many lots of treasure (1 to 5)?", "Stock a strongroom", 2) as null|num
			if (!lots)
				return
			var/obj/structure/closet/box = sea_stock_strongroom(T, clamp(round(lots), 1, 5))
			to_chat(src, SPAN_NOTICE("\The [box] at [T.x],[T.y],[T.z] is stocked."))
			message_admins("[key_name_admin(src)] stocked a strongroom at [T.x],[T.y],[T.z].")
		if ("Rogue whale")
			var/list/ships = sea_event_ships()
			var/pick = input(src, "Which ship does it come for?", "Rogue whale") as null|anything in ships
			if (!pick)
				return
			var/datum/craft/C = ships[pick]
			if (!sea_rogue_whale(C))
				to_chat(src, SPAN_WARNING("There is no open deep salt water around the [C.name] for it to rise in."))
				return
			message_admins("[key_name_admin(src)] sent a rogue whale at the [C.name].")
		if ("Ghost ship")
			var/list/ships = sea_event_ships()
			var/pick = input(src, "Which ship sails herself?", "Ghost ship") as null|anything in ships
			if (!pick)
				return
			var/datum/craft/G = ships[pick]
			var/quarry = input(src, "Which ship is she set on?", "Ghost ship") as null|anything in ships
			if (!quarry)
				return
			var/why = G.ghost_set(ships[quarry])
			if (why)
				to_chat(src, SPAN_WARNING("She cannot: [why]."))
				return
			if (G.max_speed() <= 0)
				to_chat(src, SPAN_WARNING("She has no way on her: [G.drives_text()]"))
			message_admins("[key_name_admin(src)] set the [G.name] sailing herself at the [quarry].")
		if ("Call off a ghost ship")
			var/list/ghosts = list()
			for (var/datum/craft/C in crafts)
				if (C.ghost_quarry)
					ghosts["[C.name], set on the [C.ghost_quarry.name]"] = C
			if (!ghosts.len)
				to_chat(src, SPAN_NOTICE("No ghost ship is out."))
				return
			var/pick = input(src, "Which ghost ship?", "Ghost ship") as null|anything in ghosts
			if (!pick)
				return
			var/datum/craft/C = ghosts[pick]
			C.ghost_set(null)
			message_admins("[key_name_admin(src)] called off the ghost ship [C.name].")
		if ("Word to every ship")
			var/text = sanitize(input(src, "What word goes out to every ship?", "Word to every ship") as null|message)
			if (!text)
				return
			var/list/ships = sea_event_ships()
			for (var/label in ships)
				var/datum/craft/C = ships[label]
				C.crew_message(SPAN_NOTICE("<b>Word comes over the water:</b> [text]"))
			message_admins("[key_name_admin(src)] sent word to every ship: [text]")

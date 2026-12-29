// ============================================================
// The safehouse display (docs/vehicle-mfd.md "Safehouse")
// ------------------------------------------------------------
// Where a character lives on streamed ground (docs/streamed-ground.md), on the
// shared multi-function display frame (mfd.dm), kind "home", page HOME: the
// building they stand in and whether it can be claimed, their safehouse and who
// lives in it, people beside them to ask in, and what they were asked to join.
// It opens from the IC tab and from the ROOM page of the context display.
//
// A safehouse stays loaded while someone who lives there is online, and its
// containers do not fill again. It opens no door and keeps nobody out: locks
// do. Outsiders read only that a building is someone's.
//
// One person claims a building and is its keeper: they ask people in, take them
// off the list and give the place up. Nobody lives in two. The source is one
// /datum/home_survey per open display, kept out of the world.
// ============================================================

#define HOME_ASK_RANGE 3   // tiles within which someone can be asked in
#define HOME_LOOK_EVERY 30 // deciseconds a look at the building is kept while its viewer stands still

/datum/home_survey
	var/tmp/mob/living/human/owner = null
	// The building around the owner, as building() last found it.
	var/list/rect = null
	var/turf/taken_on = null
	var/taken_at = -1000

/datum/home_survey/New(mob/living/human/H)
	..()
	SET_WEAK(owner, H)

/datum/home_survey/Destroy()
	SET_WEAK(owner, null)
	taken_on = null
	return ..()

/// Player verb, given only where the ground is streamed: opens the safehouse display.
/mob/living/human/proc/safehouse_display()
	set name = "Safehouse"
	set category = "IC"
	set desc = "Open a display of the building you are in, your safehouse and who lives there."
	if (usr != src)
		return
	safehouse_open(src)

/// Opens the safehouse display for H. Returns null when it opened, or a refusal text (also told to H).
/proc/safehouse_open(mob/living/human/H)
	if (!istype(H))
		return "There is nothing to show."
	var/why = streamed_ground ? null : "There are no safehouses here."
	if (!why)
		var/datum/mfd_frame/F = mfd_frame()
		var/datum/home_survey/survey = null
		var/free_slot = 0
		if (!F.viewer_ok(H))
			why = "There is nothing to show."
		else
			for (var/i in 1 to F.slots)
				var/datum/mfd/V = vehicle_mfd_of(H, i)
				if (!V)
					if (!free_slot)
						free_slot = i
				else if (istype(V.source, /datum/home_survey))
					survey = V.source
			if (!free_slot)
				why = "Every display is open already."
		if (!why)
			var/made = !survey
			if (made)
				survey = new /datum/home_survey(H)
			why = vehicle_mfd_open(H, survey, free_slot)
			if (why && made)
				qdel(survey)
	if (why)
		to_chat(H, SPAN_WARNING(why))
	return why

/datum/home_survey/mfd_closed(mob/user, datum/mfd/view)
	if (!mfd_source_still_open(src, view))
		qdel(src)

/datum/home_survey/mfd_kind()
	return "home"

/datum/home_survey/mfd_pages(mob/user)
	return streamed_ground && user && user == owner ? list("HOME") : null

/datum/home_survey/mfd_usable(mob/user)
	return streamed_ground && user && user == owner && owner.stat != DEAD

/datum/home_survey/mfd_title(mob/user)
	return "SAFEHOUSE"

/// The mode's own rule on claiming the building from x1, y1 to x2, y2. Returns why H may not, or null.
/obj/map_metadata/proc/home_refusal(mob/living/human/H, x1, y1, x2, y2)
	return null

/// Returns TRUE when T is under a roof.
/proc/ground_roofed(turf/T)
	if (!isturf(T))
		return FALSE
	if (locate(/obj/roof) in T)
		return TRUE
	for (var/obj/covers/C in T) // any storey
		if (!QDELETED(C) && C.building_roof())
			return TRUE
	return FALSE

/// Returns the corners of the building over T as list(x1, y1, x2, y2), its outer walls included, or null when T is under no roof.
/// Shut doors do not stop it. It stops looking once the building is too large to claim.
/proc/ground_building(turf/T)
	if (!T || !ground_roofed(T))
		return null
	. = list(T.x, T.y, T.x, T.y)
	var/list/found = list(T)
	found[T] = TRUE
	for (var/i = 1, i <= found.len, i++)
		var/turf/at = found[i]
		for (var/turf/next in list(get_step(at, NORTH), get_step(at, SOUTH), get_step(at, EAST), get_step(at, WEST)))
			if (!isturf(next))
				continue
			var/roofed = ground_roofed(next)
			// A wall belongs to the building; the ground outside a door or window does not.
			if (found[next] || !(roofed || next.density || (locate(/obj/covers) in next)))
				continue
			.[1] = min(.[1], next.x)
			.[2] = min(.[2], next.y)
			.[3] = max(.[3], next.x)
			.[4] = max(.[4], next.y)
			if (roofed)
				found[next] = TRUE
		if (.[3] - .[1] >= GROUND_HOME_CLAIM || .[4] - .[2] >= GROUND_HOME_CLAIM)
			break
	if (streamed_ground && T.z == streamed_ground.z)
		var/off_x = T.x - streamed_ground.world_x(T)
		var/off_y = T.y - streamed_ground.world_y(T)
		if (off_x || off_y)
			.[1] -= off_x
			.[2] -= off_y
			.[3] -= off_x
			.[4] -= off_y

/// Returns the building the owner stands in, as ground_building() does.
/datum/home_survey/proc/building()
	var/turf/T = get_turf(owner)
	if (T != taken_on || world.time > taken_at + HOME_LOOK_EVERY)
		taken_on = T
		taken_at = world.time
		rect = ground_building(T)
	return rect

/// Returns why the owner cannot claim the building they stand in, or null.
/datum/home_survey/proc/refusal()
	var/list/B = building()
	if (!B)
		return "Stand inside a building to claim it."
	if (streamed_ground.home_of(owner.ckey))
		return "You already have a safehouse."
	if (B[3] - B[1] >= GROUND_HOME_CLAIM || B[4] - B[2] >= GROUND_HOME_CLAIM)
		return "This building is too large to claim."
	if (streamed_ground.home_over(B))
		return "Someone already lives here."
	return map.home_refusal(owner, B[1], B[2], B[3], B[4])

/// Returns the name of a home that overlaps list(x1, y1, x2, y2), or null.
/datum/streamed_ground/proc/home_over(list/B)
	for (var/name in homes)
		var/datum/ground_home/H = homes[name]
		if (B[1] <= H.x2 && B[3] >= H.x1 && B[2] <= H.y2 && B[4] >= H.y1)
			return name

/// Returns the people beside the owner who can be asked in.
/datum/home_survey/proc/people_near()
	. = list()
	for (var/mob/living/human/M in view(HOME_ASK_RANGE, owner))
		if (M != owner && (M.client || streamed_ground.extra_online[M.ckey]) && M.stat != DEAD && !M.invisibility && same_storey(M, owner))
			. += M

/// What stands for a ckey in the window, which must not learn it.
/proc/home_row_id(person)
	return copytext(md5("[streamed_ground.seed] [person]"), 1, 13)

/// What stands for the offer of home H, called name, in the window: another keeper's offer of the same building is another one.
/proc/home_offer_id(name, datum/ground_home/H)
	return "[name] [home_row_id(H.keeper)]"

/// Returns the way from the owner to home H and about how far it is.
/datum/home_survey/proc/way(datum/ground_home/H)
	var/turf/T = get_turf(owner)
	var/tx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/ty = streamed_ground ? streamed_ground.world_y(T) : T.y
	var/dx = tx < H.x1 ? H.x1 - tx : tx > H.x2 ? H.x2 - tx : 0
	var/dy = ty < H.y1 ? H.y1 - ty : ty > H.y2 ? H.y2 - ty : 0
	if (!dx && !dy)
		return list("here", "here")
	var/d = 0
	if (dx > 0 && abs(dx) * 2 >= abs(dy))
		d |= EAST
	else if (dx < 0 && abs(dx) * 2 >= abs(dy))
		d |= WEST
	if (dy > 0 && abs(dy) * 2 >= abs(dx))
		d |= NORTH
	else if (dy < 0 && abs(dy) * 2 >= abs(dx))
		d |= SOUTH
	if (!d)
		d = abs(dx) >= abs(dy) ? (dx > 0 ? EAST : WEST) : (dy > 0 ? NORTH : SOUTH)
	return list(dir2text(d), context_travel_rough(max(abs(dx), abs(dy))))

/datum/home_survey/mfd_reading(page, mob/user, datum/mfd/view)
	if (page != "HOME" || user != owner || !streamed_ground)
		return list()
	var/list/B = building()
	var/mine = streamed_ground.home_of(owner.ckey)
	var/here = B ? streamed_ground.home_over(B) : null
	. = list(
		"inside" = !!B,
		"size" = B ? list(B[3] - B[1] + 1, B[4] - B[2] + 1) : null,
		"here" = !here ? "free" : here == mine ? "yours" : "taken",
		"why" = refusal(),
		"fight" = map.home_fight(owner, here, mine))
	if (mine)
		var/datum/ground_home/H = streamed_ground.homes[mine]
		var/list/way = way(H)
		var/list/people = list()
		for (var/person in H.people)
			people += list(list(
				"id" = home_row_id(person),
				"name" = H.names[person] || "someone",
				"you" = person == owner.ckey,
				"keeper" = person == H.keeper))
		.["home"] = list("dir" = way[1], "rough" = way[2], "keeper" = H.keeper == owner.ckey, "people" = people, "days" = H.keeper ? map.streamed_home_days : 0)
		if (H.keeper == owner.ckey)
			var/list/near = list()
			for (var/mob/living/human/M in people_near())
				if (!(M.ckey in H.people))
					near += list(list("id" = home_row_id(M.ckey), "name" = owner.known_name_of(M, FALSE), "asked" = !!H.asked[M.ckey]))
			.["near"] = near
	var/list/asks = list()
	for (var/name in streamed_ground.homes)
		var/datum/ground_home/H = streamed_ground.homes[name]
		if (H.asked[owner.ckey])
			var/list/way = way(H)
			asks += list(list("id" = home_offer_id(name, H), "by" = H.asked[owner.ckey], "dir" = way[1], "rough" = way[2]))
	.["asks"] = asks

/// Tells everyone of people (ckeys) who is online, except the owner of this display.
/datum/home_survey/proc/tell(list/people, text)
	for (var/client/C in clients)
		if ((C.ckey in people) && C.mob != owner)
			to_chat(C.mob, SPAN_NOTICE(text))

/// Returns the ckey among people whose row in the window is id, or null.
/proc/home_row_person(list/people, id)
	for (var/person in people)
		if (home_row_id(person) == id)
			return person

/datum/home_survey/mfd_order(page, order, value, mob/user, datum/mfd/view)
	if (page != "HOME" || user != owner || !streamed_ground || !owner.ckey)
		return "Nothing answers."
	if (owner.incapacitated() || owner.restrained())
		return "You cannot do that like this."
	var/me = owner.ckey
	var/mine = streamed_ground.home_of(me)
	var/datum/ground_home/H = mine ? streamed_ground.homes[mine] : null
	switch (order)
		if ("claim")
			taken_on = null
			var/why = refusal()
			if (why)
				return why
			var/list/B = building()
			var/name = "[B[1]],[B[2]]"
			H = new
			H.keeper = me
			H.names[me] = owner.real_name
			streamed_ground.homes[name] = H
			streamed_ground.set_home(name, B[1], B[2], B[3], B[4], list(me))
			return mfd_done(view, "This is your safehouse now.")
		if ("ask", "remove", "giveup")
			if (!H || H.keeper != me)
				return "Only the keeper of a safehouse does that."
	switch (order)
		if ("fight")
			var/list/B = building()
			return map.home_fight_order(owner, B ? streamed_ground.home_over(B) : null, view)
		if ("ask")
			for (var/mob/living/human/M in people_near())
				if (home_row_id(M.ckey) != value || (M.ckey in H.people))
					continue
				if (streamed_ground.home_of(M.ckey))
					return "They already have a safehouse."
				if (H.asked[M.ckey])
					return "You have asked them already."
				H.asked[M.ckey] = M.known_name_of(owner)
				to_chat(M, SPAN_NOTICE("[capitalize(M.known_name_of(owner))] asks you to share their safehouse. Answer on the <b>Safehouse</b> display (IC tab)."))
				return mfd_done(view, "Asked.")
			return "They are not beside you any more."
		if ("remove")
			var/person = home_row_person(H.people, value)
			if (!person || person == me)
				return "They do not live here."
			H.people -= person
			tell(list(person), "You no longer live in [H.names[me]]'s safehouse.")
			H.names -= person
			streamed_ground.write_homes()
			return mfd_done(view, "They no longer live here.")
		if ("giveup")
			tell(H.people, "[H.names[me]] has given up the safehouse you lived in.")
			streamed_ground.drop_home(mine)
			return mfd_done(view, "You have given up your safehouse.")
		if ("leave")
			if (!H || H.keeper == me)
				return H ? "You keep this safehouse: give it up instead." : "You have no safehouse."
			H.people -= me
			tell(H.people, "[H.names[me] || "Someone"] has left your safehouse.")
			H.names -= me
			if (H.people.len)
				streamed_ground.write_homes()
			else
				streamed_ground.drop_home(mine)
			return mfd_done(view, "You have left the safehouse.")
		if ("accept", "decline")
			var/datum/ground_home/A = null
			for (var/name in streamed_ground.homes)
				if (home_offer_id(name, streamed_ground.homes[name]) == value)
					A = streamed_ground.homes[name]
			if (!A || !A.asked[me])
				return "That offer is gone."
			if (order == "accept" && mine)
				return "You already have a safehouse. Leave it first."
			A.asked -= me
			if (order == "decline")
				tell(list(A.keeper), "Your offer to share your safehouse was declined.")
				return mfd_done(view, "Declined.")
			A.people += me
			A.names[me] = owner.real_name
			tell(A.people, "[owner.real_name] now lives in your safehouse.")
			streamed_ground.write_homes()
			return mfd_done(view, "You live there now.")
	return "Nothing answers."

#undef HOME_ASK_RANGE
#undef HOME_LOOK_EVERY

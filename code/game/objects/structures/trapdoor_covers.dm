// Hidden trapdoors (Val, 2026-12-13). A shut trapdoor, iron hatch or castle
// drop trapdoor with a rug over it is hidden; a shut trapdoor or hatch under a
// bed, table, wardrobe, chest, crate or bookcase is hidden too. Hidden, it is
// not drawn, it can't be clicked or picked from a right-click list, and Look
// Around doesn't list it as a way out. Walking across it never gives it away.
//
// Whoever sees it being covered knows it is there and still sees a faint
// outline of it. Anyone else finds it with Search the Floor: knocking on the
// floor sounds hollow over it at once, and a few seconds of searching finds it.
// Lifting the cover off shows it to everyone again.
//
// From above it can't be opened while covered: take the rug up or move the
// furniture first. From below a rug slides off it and drops through when it is
// pushed open, but heavy furniture holds it shut. A trap lever drops a castle
// trapdoor through its rug.

#define TRAPDOOR_SEARCH_TIME 40	// ds to search the floor around you
#define TRAPDOOR_KNOWER_ALPHA 90	// how strongly someone who knows it sees its outline

/obj/structure
	/// TRUE while a rug or heavy furniture hides this trapdoor (trapdoor_covers.dm).
	var/tmp/cover_hidden = FALSE
	/// Real names of the characters who know a trapdoor is hidden here.
	var/list/cover_knowers = null
	/// The faint outline shown to those who know it is here.
	var/tmp/image/cover_knower_image = null
	/// Clients currently shown that outline.
	var/tmp/list/cover_image_clients = null

/// Returns TRUE when O is a trapdoor a cover can hide: a trapdoor or hatch, or a castle drop trapdoor.
/proc/trapdoor_coverable(obj/O)
	if (istype(O, /obj/structure/castle_trapdoor))
		return TRUE
	if (istype(O, /obj/structure/simple_door))
		var/obj/structure/simple_door/D = O
		return D.is_trapdoor()
	return FALSE

/// Returns TRUE when trapdoor D is shut, so a cover over it hides it.
/proc/trapdoor_cover_shut(obj/structure/D)
	if (QDELETED(D) || !isturf(D.loc))
		return FALSE
	if (istype(D, /obj/structure/castle_trapdoor))
		var/obj/structure/castle_trapdoor/C = D
		return !C.open
	if (istype(D, /obj/structure/simple_door))
		var/obj/structure/simple_door/S = D
		return S.is_trapdoor() && !S.state && !S.isSwitchingStates
	return FALSE

/// Returns TRUE when O is heavy furniture that hides a trapdoor under it and holds it shut.
/proc/trapdoor_heavy_cover_type(obj/O)
	if (istype(O, /obj/structure/bed))
		return !istype(O, /obj/structure/bed/chair) && !istype(O, /obj/structure/bed/bedroll) && !istype(O, /obj/structure/bed/hammock) && !istype(O, /obj/structure/bed/roller)
	return istype(O, /obj/structure/table) || istype(O, /obj/structure/closet) || istype(O, /obj/structure/bookcase)

/// Returns the heavy furniture standing on trapdoor D, or null. A castle drop trapdoor takes none. leaving is ignored.
/proc/trapdoor_heavy_cover(obj/structure/D, atom/leaving = null)
	if (QDELETED(D) || !isturf(D.loc) || istype(D, /obj/structure/castle_trapdoor))
		return null
	for (var/obj/structure/S in D.loc) // any storey: the storey is checked below
		if (S != D && S != leaving && !QDELETED(S) && S.storey_fitting == D.storey_fitting && trapdoor_heavy_cover_type(S))
			return S
	return null

/// Returns the rug lying over trapdoor D, a pelt rug or a woven rug reaching its tile, or null. leaving is ignored.
/proc/trapdoor_rug_cover(obj/structure/D, atom/leaving = null)
	if (QDELETED(D) || !isturf(D.loc))
		return null
	var/turf/T = D.loc
	for (var/obj/structure/pelt_rug/P in T) // any storey: the storey is checked below
		if (P != leaving && !QDELETED(P) && P.storey_fitting == D.storey_fitting)
			return P
	// A wide woven rug reaches east of where it was laid, a large one north too.
	for (var/dx = 0, dx <= 1, dx++)
		for (var/dy = 0, dy <= 1, dy++)
			var/turf/from = locate(T.x - dx, T.y - dy, T.z)
			if (!from)
				continue
			for (var/obj/structure/woven_rug/R in from) // any storey: the storey is checked below
				if (R == leaving || QDELETED(R) || R.storey_fitting != D.storey_fitting)
					continue
				var/obj/item/canvas/woven/C = R.held_canvas()
				if (C && dx < C.footprint_w && dy < C.footprint_h)
					return R
	return null

/// Returns what hides trapdoor D now, a rug or heavy furniture, or null when nothing does or it is open.
/proc/trapdoor_cover_of(obj/structure/D, atom/leaving = null)
	if (!trapdoor_cover_shut(D))
		return null
	. = trapdoor_rug_cover(D, leaving)
	if (!.)
		. = trapdoor_heavy_cover(D, leaving)

/// Hides or shows trapdoor D by what covers it now. Those who see it being covered learn it is there.
/proc/trapdoor_cover_refresh(obj/structure/D, atom/leaving = null)
	if (QDELETED(D) || !trapdoor_coverable(D))
		return
	var/hide = trapdoor_cover_of(D, leaving) ? TRUE : FALSE
	var/was = D.cover_hidden
	D.cover_hidden = hide
	if (hide)
		D.alpha = 0
		D.mouse_opacity = 0
		if (!was && isturf(D.loc))
			for (var/mob/living/human/H in viewers(7, D.loc))
				if (H.stat != DEAD)
					trapdoor_cover_learn(D, H)
		return
	D.alpha = initial(D.alpha)
	D.mouse_opacity = initial(D.mouse_opacity)
	trapdoor_cover_clear_images(D)

/// Refreshes every trapdoor on T and the tiles a woven rug laid on T reaches. leaving is ignored.
/proc/trapdoor_cover_refresh_near(turf/T, atom/leaving = null)
	if (!isturf(T))
		return
	for (var/dx = 0, dx <= 1, dx++)
		for (var/dy = 0, dy <= 1, dy++)
			var/turf/spot = locate(T.x + dx, T.y + dy, T.z)
			if (!spot)
				continue
			for (var/obj/structure/S in spot) // any storey: each trapdoor works out its own cover
				if (trapdoor_coverable(S))
					trapdoor_cover_refresh(S, leaving)

/// Something moved onto or off trapdoor D's tile: hide or show it, and show its outline to someone who knows it is there.
/proc/trapdoor_cover_crossed(obj/structure/D, atom/movable/AM)
	trapdoor_cover_refresh(D)
	if (D.cover_hidden && ishuman(AM) && trapdoor_cover_knows(D, AM))
		trapdoor_cover_show(D, AM)

/// Returns TRUE when M knows hidden trapdoor D is there.
/proc/trapdoor_cover_knows(obj/structure/D, mob/M)
	return ismob(M) && M.real_name && islist(D.cover_knowers) && (M.real_name in D.cover_knowers)

/// Returns TRUE when A is a hidden trapdoor that M doesn't know about.
/proc/trapdoor_cover_hidden_from(atom/A, mob/M)
	if (!istype(A, /obj/structure))
		return FALSE
	var/obj/structure/S = A
	return S.cover_hidden && !trapdoor_cover_knows(S, M)

/// H learns that trapdoor D is hidden here and is shown its outline.
/proc/trapdoor_cover_learn(obj/structure/D, mob/living/human/H)
	if (!ishuman(H) || !H.real_name)
		return
	if (!islist(D.cover_knowers))
		D.cover_knowers = list()
	D.cover_knowers |= H.real_name
	trapdoor_cover_show(D, H)

/// Shows M, who knows it is there, a faint outline of hidden trapdoor D.
/proc/trapdoor_cover_show(obj/structure/D, mob/M)
	if (!D.cover_hidden || !M || !M.client)
		return
	if (!D.cover_knower_image)
		var/image/I = image(D.icon, D, D.icon_state)
		I.appearance_flags = RESET_ALPHA
		I.alpha = TRAPDOOR_KNOWER_ALPHA
		D.cover_knower_image = I
	if (!islist(D.cover_image_clients))
		D.cover_image_clients = list()
	D.cover_image_clients |= M.client
	// Again for a client whose images were emptied since (a login).
	M.client.images |= D.cover_knower_image

/// Takes the outline of trapdoor D away from everyone it was shown to.
/proc/trapdoor_cover_clear_images(obj/structure/D)
	if (D.cover_knower_image)
		for (var/client/C in D.cover_image_clients)
			C.images -= D.cover_knower_image
	D.cover_image_clients = null
	D.cover_knower_image = null

/// The rug over trapdoor D slides off and lies loose on its tile, to drop through as it opens. Returns the rug's name, or null.
/proc/trapdoor_cover_shed_rug(obj/structure/D)
	var/obj/structure/R = trapdoor_rug_cover(D)
	if (!R)
		return null
	var/turf/T = D.loc
	var/rug_name = "[R]"
	if (istype(R, /obj/structure/woven_rug))
		var/obj/structure/woven_rug/W = R
		var/obj/item/canvas/C = W.held_canvas()
		if (C)
			C.forceMove(T)
	else if (istype(R, /obj/structure/pelt_rug))
		var/obj/structure/pelt_rug/P = R
		new P.pelt(T, P.pelts)
	qdel(R)
	D.visible_message(SPAN_WARNING("\The [rug_name] slides off \the [D]."))
	return rug_name

/// Why user can't open trapdoor D because of what covers it, or null. Heavy furniture holds it from either side; from above, a rug must come off first.
/proc/trapdoor_cover_open_refusal(obj/structure/simple_door/D, mob/user)
	var/obj/structure/heavy = trapdoor_heavy_cover(D)
	var/below = user && D.door_side_of(user) == DOWN
	if (heavy)
		return below ? "Something heavy on top holds \the [D] shut." : "\The [heavy] stands on \the [D]. Move it off first."
	if (!below)
		var/obj/structure/R = trapdoor_rug_cover(D)
		if (R)
			return "\The [R] lies over \the [D]. Take it up first."
	return null

/// Returns the hidden trapdoors on and beside H's tile, on H's storey.
/proc/trapdoor_cover_hidden_around(mob/living/human/H)
	. = list()
	var/turf/here = get_turf(H)
	if (!here)
		return
	var/storey = storey_of(H)
	for (var/turf/T in range(1, here))
		for (var/obj/structure/S in T) // any storey: the storey is checked below
			if (S.cover_hidden && S.storey_fitting == storey && trapdoor_coverable(S))
				. += S

/mob/living/human/verb/search_the_floor()
	set name = "Search the Floor"
	set category = "IC"
	set desc = "Knock on the floor and feel around it for anything hidden under a rug or furniture."
	if (incapacitated() || !isturf(loc))
		return
	visible_message(SPAN_NOTICE("[src] knocks on the floor and feels around it."), SPAN_NOTICE("You knock on the floor around you."))
	var/list/hidden = trapdoor_cover_hidden_around(src)
	if (!hidden.len)
		to_chat(src, SPAN_NOTICE("The floor sounds solid all around."))
		return
	var/turf/here = get_turf(src)
	for (var/obj/structure/D in hidden)
		var/where = (D.loc == here) ? "right under you" : "to the [dir2text(get_dir(here, D.loc))]"
		to_chat(src, SPAN_NOTICE("The floor sounds hollow [where]."))
	limb_work_as("low")
	if (!do_after(src, TRAPDOOR_SEARCH_TIME, src))
		return
	for (var/obj/structure/D in hidden)
		if (QDELETED(D) || !D.cover_hidden || get_dist(src, D) > 1)
			continue
		var/obj/structure/cover = trapdoor_cover_of(D)
		trapdoor_cover_learn(D, src)
		to_chat(src, SPAN_NOTICE(cover ? "You find \a [D] hidden under \the [cover]." : "You find \a [D] hidden here."))

#undef TRAPDOOR_SEARCH_TIME
#undef TRAPDOOR_KNOWER_ALPHA

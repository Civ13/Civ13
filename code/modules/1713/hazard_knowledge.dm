// Who knows where a trap lies: pressure plates, tripwires and covered pit
// traps (Val 2026-12-20; skill civ13-real-life-parity). On a round map a
// trap still spares its setter's side. On a persistent world a trap spares
// nobody for their name or faction: a character who knows where it is steps
// around it, and knowing is something that happened to them in play. They
// set it, watched it being set, looked it over up close, or someone who knew
// pointed it out to them (Point To). Everyone else walks into it.

/obj/structure
	/// Real names of the characters who know where this trap is.
	var/list/hazard_known_by = null

/// Returns TRUE when M knows where this trap is.
/obj/structure/proc/hazard_known(mob/M)
	return ishuman(M) && M.real_name && islist(hazard_known_by) && (M.real_name in hazard_known_by)

/// H learns where this trap is. Returns TRUE when it was new to them.
/obj/structure/proc/hazard_learn(mob/living/human/H)
	if (!istype(H) || !H.real_name || H.stat == DEAD)
		return FALSE
	if (!islist(hazard_known_by))
		hazard_known_by = list()
	if (H.real_name in hazard_known_by)
		return FALSE
	hazard_known_by += H.real_name
	return TRUE

/// The trap was just set by H: they, and everyone awake who could see it, know where it is.
/obj/structure/proc/hazard_set_by(mob/living/human/H)
	hazard_learn(H)
	var/turf/T = get_turf(src)
	if (!T)
		return
	for (var/mob/living/human/W in viewers(7, T))
		if (W != H && W.stat == CONSCIOUS)
			hazard_learn(W)

// Looking a trap over from beside it shows where it is.
/// Teaches user where this trap is when they examine it from beside it.
/obj/structure/proc/hazard_examined(mob/user)
	if (!ishuman(user) || get_dist(user, src) > 1 || hazard_known(user))
		return
	if (hazard_learn(user))
		to_chat(user, SPAN_NOTICE("You note exactly where it is, so you can step around it."))

/// Returns the traps on turf T that are taught by pointing.
/proc/hazards_on(turf/T, atom/who = null)
	. = list()
	if (!T)
		return
	for (var/obj/structure/S in storey_contents(T, who))
		if (istype(S, /obj/structure/mechanism/pressure_plate) || istype(S, /obj/structure/tripwire_alarm) || istype(S, /obj/structure/stone_age_trap/pit))
			. += S

// Pointing at a trap you know shows it to everyone awake who sees you point.
// Pointing at a hidden trapdoor you know does the same (trapdoor_covers.dm).
/// The pointer shows the traps and hidden trapdoors they know on A's tile to the people watching.
/mob/living/proc/point_out_hazards(atom/A)
	var/turf/T = get_turf(A)
	if (!T || !ishuman(src))
		return
	var/list/watchers = list()
	for (var/mob/living/human/W in viewers(7, src))
		if (W != src && W.stat == CONSCIOUS)
			watchers += W
	if (!watchers.len)
		return
	for (var/obj/structure/S in hazards_on(T, isturf(A) ? src : A))
		if (S.hazard_known(src))
			for (var/mob/living/human/W in watchers)
				if (S.hazard_learn(W))
					to_chat(W, SPAN_NOTICE("[src] shows you where \the [S] is."))
	for (var/obj/structure/D in storey_contents(T, src))
		if (D.cover_hidden && trapdoor_coverable(D) && trapdoor_cover_knows(D, src))
			for (var/mob/living/human/W in watchers)
				if (!trapdoor_cover_knows(D, W))
					trapdoor_cover_learn(D, W)
					to_chat(W, SPAN_NOTICE("[src] shows you \a [D] hidden there."))

// A trap set before this change knows nobody yet; its setter does.
/obj/structure/mechanism/pressure_plate/after_load()
	..()
	if (!islist(hazard_known_by) && owner_name)
		hazard_known_by = list(owner_name)

/obj/structure/tripwire_alarm/after_load()
	..()
	if (!islist(hazard_known_by) && owner_name)
		hazard_known_by = list(owner_name)

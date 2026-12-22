// Trapdoors over the stairs and ladders between storeys (trapdoors.dm has
// the ones between levels). A trapdoor kit laid from the storey above, beside
// the top of loft stairs or a ladder, goes in over them as a fitting of that
// storey. Shut, nobody climbs the stairs up or down; open, they work as before.
// It takes the same locks, bars and bolts as a trapdoor between levels: the
// storey above is UP, the storey the stairs start from is DOWN, and whoever
// stands on the stairs under it can reach it.

/// Returns the trapdoor laid over loft stairs S, or null.
/proc/storey_trapdoor_of(obj/structure/loft_stairs/S)
	if (!S || S.storey <= 0)
		return null
	var/turf/T = get_turf(S)
	if (!T)
		return null
	for (var/obj/structure/simple_door/D in T) // any storey: the storey is checked below
		if (D.storey_fitting == S.storey && !QDELETED(D) && D.is_trapdoor())
			return D
	return null

/// Returns why loft stairs S cannot be taken up (up TRUE) or down: a shut trapdoor over them. Null when there is none or it is open.
/proc/storey_trapdoor_lid_refusal(obj/structure/loft_stairs/S, up)
	var/obj/structure/simple_door/D = storey_trapdoor_of(S)
	if (D && !D.state)
		return up ? "A shut trapdoor is in the way above." : "\The [D] over the stairs is shut."
	return null

/// Returns TRUE when trapdoor A, laid over stairs between storeys, is in reach of B standing on those stairs under it.
/proc/storey_trapdoor_reach(atom/A, atom/B)
	if (!istype(A, /obj/structure/simple_door) || !ismob(B))
		return FALSE
	var/obj/structure/simple_door/D = A
	if (D.storey_fitting <= 0 || D.loc != B.loc || !D.is_trapdoor())
		return FALSE
	for (var/obj/structure/loft_stairs/S in D.loc) // any storey: the storey is checked below
		if (S.storey == D.storey_fitting && S.from_storey == storey_of(B))
			return TRUE
	return FALSE

/// Returns UP when A is on trapdoor D's storey, DOWN on the stairs under it, else 0.
/proc/storey_trapdoor_side(obj/structure/simple_door/D, atom/A)
	var/s = storey_of(A)
	if (s == D.storey_fitting)
		return UP
	if (get_turf(A) != D.loc)
		return 0
	for (var/obj/structure/loft_stairs/S in D.loc) // any storey: the storey is checked below
		if (S.storey == D.storey_fitting && S.from_storey == s)
			return DOWN
	return 0

/// Returns the loft stairs on T that climb to storey, or null.
/proc/storey_stairs_to(turf/T, storey)
	if (!T)
		return null
	for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
		if (S.storey == storey && !QDELETED(S))
			return S
	return null

/// Returns why a trapdoor cannot be laid over the stairs on T by user up on a storey, or null.
/proc/storey_trapdoor_fit_refusal(turf/T, mob/user)
	var/turf/here = get_turf(user)
	var/up = storey_of(user)
	if (!T || !here || T.z != here.z || get_dist(here, T) > 1)
		return "Stand beside the top of the stairs and use it there."
	if (up <= 0)
		return "Lay it from the storey above the stairs."
	var/obj/structure/loft_stairs/S = storey_stairs_to(T, up)
	if (!S)
		return "A trapdoor up here goes over the top of loft stairs or a ladder."
	if (storey_trapdoor_of(S))
		return "There already is a trapdoor there."
	if (persistence_save_in_progress)
		return "You can't build while the world is saving."
	for (var/mob/living/M in T) // any storey: the storey is checked below
		if (storey_of(M) == up)
			return "Someone is in the way."
	return null

/// Lays trapdoor kit K over the stairs on T for user up on a storey. Returns TRUE when it took over the click.
/proc/storey_trapdoor_fit(obj/item/trapdoor_kit/K, turf/T, mob/user)
	if (!K || !T || !ishuman(user) || storey_of(user) <= 0)
		return FALSE
	var/refusal = storey_trapdoor_fit_refusal(T, user)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts laying \the [K] over the stairs."), SPAN_NOTICE("You start laying \the [K] over the stairs."))
	if (!do_after(user, 40, T))
		return TRUE
	if (QDELETED(K) || user.get_active_hand() != K)
		return TRUE
	refusal = storey_trapdoor_fit_refusal(T, user)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return TRUE
	var/obj/structure/simple_door/key_door/anyone/trapdoor/TD = storey_trapdoor_lay(T, K.trapdoor_type, storey_of(user))
	user.drop_from_inventory(K)
	qdel(K)
	TD.add_fingerprint(user)
	playsound(T, 'sound/machines/door_close.ogg', 50, TRUE)
	user.visible_message(SPAN_NOTICE("[user] lays \a [TD] over the stairs."), SPAN_NOTICE("You lay \the [TD] over the stairs. Shut, nobody climbs them."))
	trapdoor_ask_inside(TD, user)
	return TRUE

/// Lays a trapdoor of trapdoor_type over the stairs on T that climb to storey. Returns it.
/proc/storey_trapdoor_lay(turf/T, trapdoor_type, storey)
	var/obj/structure/simple_door/key_door/anyone/trapdoor/TD = new trapdoor_type(T)
	TD.storey_fitting_put(storey)
	return TD

// Hidden cable and pipe runs (Val, 2026-12-13): cables lying along the ground
// look wrong, so any cable, pipe or covered drain can be hidden where it runs.
// Plan: https://claude.ai/artifact/L5AyMsJV1QeD5KhvoYdXd8 (phase 2)
//
// Use the tool on the run itself, not on harm intent:
// - a crowbar tucks it under a built floor (floorboards, tiles, a loft floor);
// - a shovel buries it in natural ground (dirt, grass, sand, snow), for street
//   lamps, yards and roads;
// - a hammer fixes a cable up along the ceiling, under a roof or indoors.
// Walls already take a cable and a pipe in a cut chase (building_services.dm).
// A hidden run is not drawn and cannot be clicked, so nobody trips over it or
// cuts it by accident. It still joins the grid or the pipe network exactly as
// before, and a power point standing over a hidden cable still serves the
// machines around it. The same tool used on the floor, ground or tile opens
// the runs hidden there again.
// "Trace hidden runs" on wirecutters or a cable coil shows the hidden runs
// around you, to you only, for half a minute.
//
// State is one text var on /obj/structure (hidden_run), which the map saver
// keeps; /obj/structure/after_load (demonstrations.dm) calls hidden_run_loaded().

#define HIDDEN_RUN_FLOOR "floor"
#define HIDDEN_RUN_GROUND "ground"
#define HIDDEN_RUN_CEILING "ceiling"
#define HIDDEN_RUN_TRACE_RANGE 7
#define HIDDEN_RUN_TRACE_TIME (30 SECONDS)

/obj/structure
	/// Where this cable or pipe is hidden: "floor", "ground", "ceiling", or "" while it shows.
	var/hidden_run = ""

/// TRUE when O is a cable, pipe or covered drain that can be hidden.
/proc/hidden_run_piece(obj/O)
	if (!istype(O, /obj/structure) || !isturf(O.loc))
		return FALSE
	if (istype(O, /obj/structure/cable))
		return TRUE
	return building_service_pipe(O) // pipes and covered drains

/// TRUE when turf T is natural ground a run can be buried in.
/proc/hidden_run_natural_ground(turf/T)
	return istype(T, /turf/floor/dirt) || istype(T, /turf/floor/grass) || istype(T, /turf/floor/beach/sand) || istype(T, /turf/floor/winter)

/// TRUE when a run on turf T at storey can go under a built floor.
/proc/hidden_run_built_floor(turf/T, storey)
	if (!istype(T, /turf/floor))
		return FALSE
	if (storey > 0)
		return TRUE // under the boards of a loft or storey
	for (var/obj/covers/C in T)
		if (!C.wall && !QDELETED(C))
			return TRUE
	return !hidden_run_natural_ground(T) && !istype(T, /turf/floor/beach/water) && !istype(T, /turf/floor/trench)

/// The kind of hiding tool W does, or null.
/proc/hidden_run_tool_kind(obj/item/W)
	if (is_tool(W, TOOL_CROWBAR))
		return HIDDEN_RUN_FLOOR
	if (is_tool(W, TOOL_SHOVEL))
		return HIDDEN_RUN_GROUND
	if (is_tool(W, TOOL_HAMMER))
		return HIDDEN_RUN_CEILING
	return null

/// Why piece P cannot be hidden as kind, or null when it can.
/proc/hidden_run_refusal(obj/structure/P, kind)
	var/turf/T = get_turf(P)
	var/storey = storey_of(P)
	switch (kind)
		if (HIDDEN_RUN_FLOOR)
			if (!hidden_run_built_floor(T, storey))
				return "There is no built floor here to lay it under. Bury it with a shovel in open ground."
		if (HIDDEN_RUN_GROUND)
			if (storey > 0 || !hidden_run_natural_ground(T))
				return "Only open ground can be dug for a buried run."
			for (var/obj/covers/C in T)
				if (!C.wall && !QDELETED(C))
					return "Lift the floor with a crowbar instead of digging through it."
		if (HIDDEN_RUN_CEILING)
			if (!istype(P, /obj/structure/cable))
				return "Only cables are fixed along a ceiling."
			if (!light_fixture_ceiling_over(T))
				return "There is no roof or ceiling over it to fix it to."
		else
			return "That tool does not hide runs."
	return null

/// Hides piece P as kind. Returns TRUE.
/obj/structure/proc/hide_run(kind)
	hidden_run = kind
	hidden_run_loaded()
	hidden_run_changed()
	return TRUE

/// Shows piece P again.
/obj/structure/proc/reveal_run()
	hidden_run = ""
	alpha = initial(alpha)
	mouse_opacity = initial(mouse_opacity)
	hidden_run_changed()

/// Hook: called after this run is hidden or shown again.
/obj/structure/proc/hidden_run_changed()
	return

/// Applies the hidden look after a load or a change.
/obj/structure/proc/hidden_run_loaded()
	if (!hidden_run)
		return
	alpha = 0
	mouse_opacity = 0

/// The hidden runs of kind on turf T at storey.
/proc/hidden_runs_on(turf/T, kind, storey)
	. = list()
	if (!T)
		return
	for (var/obj/structure/S in T) // any storey: the storey is checked below
		if (S.hidden_run == kind && !QDELETED(S) && storey_of(S) == storey)
			. += S

// Called from /obj/item/resolve_attackby (item_attack.dm) before other tool
// work. Takes the click only when it hides or opens a run.
/// Hides the run A with tool W, or opens the runs hidden in the floor or ground A. TRUE when it took the click.
/proc/hidden_runs_attackby(obj/item/W, atom/A, mob/living/user)
	if (!W || !A || !ishuman(user) || user.a_intent == I_HARM)
		return FALSE
	var/kind = hidden_run_tool_kind(W)
	if (!kind)
		return FALSE
	// Hiding: the tool on a visible run.
	if (hidden_run_piece(A))
		var/obj/structure/P = A
		if (P.hidden_run)
			return FALSE
		// A shovel on a choked drain digs out the silt (sewers.dm).
		if (kind == HIDDEN_RUN_GROUND && istype(P, /obj/structure/sewer_piece/drain))
			var/obj/structure/sewer_piece/drain/D = P
			if (D.clogged)
				return FALSE
		var/refusal = hidden_run_refusal(P, kind)
		if (refusal)
			// Pipes and drains keep their own uses for these tools; only a
			// cable, which has none, explains why it cannot be hidden here.
			if (!istype(P, /obj/structure/cable))
				return FALSE
			to_chat(user, SPAN_WARNING(refusal))
			return TRUE
		if (!within_reach(user, P))
			return TRUE
		user.visible_message(SPAN_NOTICE("[user] starts hiding \the [P]."), SPAN_NOTICE("You start [hidden_run_doing(kind)] \the [P]."))
		if (!do_after(user, hidden_run_time(kind), P) || QDELETED(P) || P.hidden_run || hidden_run_refusal(P, kind))
			return TRUE
		P.hide_run(kind)
		user.visible_message(SPAN_NOTICE("[user] hides \the [P] [hidden_run_where(kind)]."), SPAN_NOTICE("You hide \the [P] [hidden_run_where(kind)]. Use the same tool on the spot to open it again."))
		return TRUE
	// Opening: the tool on the floor, ground or floor cover over hidden runs.
	var/turf/T = null
	if (isturf(A))
		T = A
	else if (istype(A, /obj/covers))
		var/obj/covers/C = A
		if (C.wall)
			return FALSE
		T = get_turf(C)
	if (!T)
		return FALSE
	var/list/hidden = hidden_runs_on(T, kind, storey_of(user))
	if (!hidden.len)
		return FALSE
	if (!within_reach(user, T))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts opening up the runs hidden here."), SPAN_NOTICE("You start opening up what runs [hidden_run_where(kind)] here."))
	if (!do_after(user, hidden_run_time(kind), T))
		return TRUE
	for (var/obj/structure/S in hidden)
		if (!QDELETED(S) && S.hidden_run == kind)
			S.reveal_run()
	to_chat(user, SPAN_NOTICE("You open up the [hidden.len > 1 ? "runs" : "run"] [hidden_run_where(kind)]."))
	return TRUE

/// Deciseconds to hide or open a run of kind.
/proc/hidden_run_time(kind)
	switch (kind)
		if (HIDDEN_RUN_GROUND)
			return 50
		if (HIDDEN_RUN_CEILING)
			return 20
	return 30

/// Words for where a run of kind is hidden.
/proc/hidden_run_where(kind)
	switch (kind)
		if (HIDDEN_RUN_GROUND)
			return "in the ground"
		if (HIDDEN_RUN_CEILING)
			return "along the ceiling"
	return "under the floor"

/// Words for hiding a run of kind.
/proc/hidden_run_doing(kind)
	switch (kind)
		if (HIDDEN_RUN_GROUND)
			return "burying"
		if (HIDDEN_RUN_CEILING)
			return "fixing up along the ceiling"
	return "laying under the floor"

/// Shows user the hidden runs around them, to them only, for a while.
/proc/hidden_runs_trace(mob/user)
	if (!user || !user.client)
		return
	var/list/images = list()
	var/storey = storey_of(user)
	for (var/obj/structure/S in range(HIDDEN_RUN_TRACE_RANGE, user))
		if (!S.hidden_run || QDELETED(S) || storey_of(S) != storey)
			continue
		var/image/I = image(S.icon, S, S.icon_state, S.layer)
		I.appearance_flags = RESET_ALPHA | RESET_COLOR
		I.color = S.color
		I.alpha = 150
		I.dir = S.dir
		I.pixel_x = S.pixel_x
		I.pixel_y = S.pixel_y
		images += I
	if (!images.len)
		to_chat(user, SPAN_NOTICE("You find no hidden runs within [HIDDEN_RUN_TRACE_RANGE] tiles."))
		return
	user.client.images += images
	to_chat(user, SPAN_NOTICE("You trace [images.len] hidden run piece\s around you. They show faintly for half a minute."))
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(hidden_runs_untrace), user.client, images), HIDDEN_RUN_TRACE_TIME)

/// Takes the traced images back off client C.
/proc/hidden_runs_untrace(client/C, list/images)
	if (C)
		C.images -= images

/obj/item/weapon/wirecutters/verb/trace_hidden_runs()
	set name = "Trace hidden runs"
	set category = null
	set src in usr
	hidden_runs_trace(usr)

/obj/item/stack/cable_coil/verb/trace_hidden_runs()
	set name = "Trace hidden runs"
	set category = null
	set src in usr
	hidden_runs_trace(usr)

#undef HIDDEN_RUN_FLOOR
#undef HIDDEN_RUN_GROUND
#undef HIDDEN_RUN_CEILING
#undef HIDDEN_RUN_TRACE_RANGE
#undef HIDDEN_RUN_TRACE_TIME

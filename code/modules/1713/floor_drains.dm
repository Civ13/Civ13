// Floor drains: a grated drain set in a floor (sewers.dm, docs/hygiene.md).
//
// A floor drain is a drain piece: it joins drains, sewers, cesspits and floor
// sleeves beside or under it like any other, and in a hollow it takes the
// rainwater away. What it adds is the floor around it:
// - Water spilt on it or beside it (a puddle) runs away, and washes any
//   blood, vomit, urine or oil on that tile down with it.
// - Blood, vomit, urine, mucus or oil that lands on the drain itself goes
//   straight down.
// Anything foul it takes is carried like a toilet's waste: it fouls the
// outfall's water downstream or fills a cesspit, and now and then a drain on
// the way silts up. A floor drain chokes on hair and scum now and then;
// pull it clear by hand.
// It only works while its drain runs somewhere: to an outfall that is not
// backed up, or a cesspit with room. Off settlement maps it always drains.

/obj/structure/sewer_piece/drain/floor
	name = "floor drain"
	desc = "A stone drain set in the floor, with holes for water to run away. Spilt water, blood and slops go down it to the drain it joins: lay a drain from it to a river, a lake or a cesspit, or use matching floor sleeves and a drain directly below to make a vertical stack."
	icon = 'icons/obj/floor_drains.dmi'
	icon_state = "floor_drain"
	junction_prefix = "floor_drain"
	layer = 2.04
	not_disassemblable = FALSE
	inlet_rate = 1
	clog_chance = 1

/obj/structure/sewer_piece/drain/floor/sewer_update_icon()
	icon_state = clogged ? "floor_drain_clogged" : "floor_drain"
	overlays.Cut()

/obj/structure/sewer_piece/drain/floor/attack_hand(mob/living/user)
	if (!clogged || !ishuman(user))
		return ..()
	user.visible_message(SPAN_NOTICE("[user] starts pulling the muck out of \the [src]."), SPAN_NOTICE("You start pulling the hair and scum out of \the [src]."))
	if (!do_after(user, 30, src) || !clogged)
		return
	set_clogged(FALSE)
	if (floor_drain_route(src))
		to_chat(user, SPAN_NOTICE("You clear \the [src]. Water runs down it again."))
	else
		to_chat(user, SPAN_WARNING("You clear \the [src], but water still cannot drain. Check where the drain leads."))

/obj/structure/sewer_piece/drain/floor/examine(mob/user, distance = -1)
	. = ..()
	if (!. || !within_reach(src, user, 2))
		return
	if (clogged)
		to_chat(user, SPAN_WARNING("It is choked with hair and scum. Pull it clear by hand."))
	else if (!floor_drain_route(src))
		to_chat(user, SPAN_WARNING("Nothing runs from it, or what it runs to is full or backed up. Lay a drain to an outlet or cesspit; use matching floor sleeves and a drain directly beneath to go down a storey."))
	else if (floor_sleeve_storey_partner(floor_sleeve_at(get_turf(src), storey_of(src)), FALSE))
		to_chat(user, SPAN_NOTICE("It has an open drainage route and a matching sleeve on the storey directly below."))

// ---- where it goes ----------------------------------------------------------

/datum/floor_drain_route
	var/found = FALSE

/// Checks a sewer piece along the route, noting when a cesspit with room is found. Returns TRUE to stop.
/datum/floor_drain_route/proc/visit(obj/structure/sewer_piece/P)
	if (istype(P, /obj/structure/sewer_piece/cesspit))
		var/obj/structure/sewer_piece/cesspit/C = P
		if (!C.is_full())
			found = TRUE
			return TRUE
		return FALSE
	var/obj/structure/sewer_piece/drain/D = P
	if (istype(D) && !D.clogged && D.outfall_dir() && !D.backflowing() && world.time >= D.full_until)
		found = TRUE
		return TRUE
	return FALSE

// Whether water put down drain D gets away.
/// Returns TRUE when floor drain D is unclogged and leads to a cesspit with room.
/proc/floor_drain_route(obj/structure/sewer_piece/drain/floor/D)
	if (!D || QDELETED(D) || D.clogged)
		return FALSE
	if (!sewers_apply())
		return TRUE
	var/datum/floor_drain_route/R = new
	sewer_walk(list(D), CALLBACK(R, /datum/floor_drain_route/proc/visit))
	return R.found

// A working floor drain on T or right beside it, or null.
/// Returns a working floor drain on or next to T, on the specified storey.
/proc/floor_drain_near(turf/T, storey = 0)
	if (!T)
		return null
	for (var/turf/N in list(T) + floor_drain_cardinals(T))
		for (var/obj/structure/sewer_piece/drain/floor/D in N) // any storey: the storey is checked below
			if (storey_of(D) == storey && floor_drain_route(D))
				return D
	return null

/// Returns the four turfs next to T in the cardinal directions.
/proc/floor_drain_cardinals(turf/T)
	. = list()
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (N)
			. += N

// ---- what it takes ------------------------------------------------------------

// Whether a stain is a liquid that runs down a drain.
/// Returns TRUE when cleanable C is a liquid stain that a drain can wash away.
/proc/floor_drain_liquid(obj/effect/decal/cleanable/C)
	if (istype(C, /obj/effect/decal/cleanable/blood))
		return !istype(C, /obj/effect/decal/cleanable/blood/gibs) && !istype(C, /obj/effect/decal/cleanable/blood/writing)
	return istype(C, /obj/effect/decal/cleanable/vomit) || istype(C, /obj/effect/decal/cleanable/urine) || istype(C, /obj/effect/decal/cleanable/mucus)

// Washes the liquid stains on T down drain D. Returns how many went.
/// Washes liquid stains on the specified storey of T down drain D. Returns how many were cleared.
/proc/floor_drain_wash_tile(turf/T, obj/structure/sewer_piece/drain/floor/D, storey = 0)
	. = 0
	if (!T || !D)
		return
	for (var/obj/effect/decal/cleanable/C in T) // any storey: the storey is checked below
		if (QDELETED(C) || C.storey_fitting != storey || !floor_drain_liquid(C))
			continue
		qdel(C)
		.++
	if (. && sewers_apply())
		sewer_carry_waste(D)

// A stain that lands on a floor drain goes down it.
/// Washes stain C away down a floor drain on its turf, if there is one.
/proc/floor_drain_take_stain(obj/effect/decal/cleanable/C)
	if (QDELETED(C) || !isturf(C.loc))
		return
	for (var/obj/structure/sewer_piece/drain/floor/D in C.loc)
		if (storey_of(D) == C.storey_fitting && floor_drain_route(D))
			floor_drain_wash_tile(C.loc, D, C.storey_fitting)
			return

/obj/effect/decal/cleanable/New()
	..()
	if (isturf(loc) && floor_drain_liquid(src) && (locate(/obj/structure/sewer_piece/drain/floor) in loc))
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(floor_drain_take_stain), src), 1)

// A puddle on or beside a working floor drain runs away, and washes the stains
// on its tile down with it. Returns TRUE when it went.
/// Drains the puddle F through a nearby floor drain. Returns TRUE when it ran away.
/proc/floor_drain_take_puddle(obj/effect/flooding/F)
	var/turf/T = get_turf(F)
	var/obj/structure/sewer_piece/drain/floor/D = floor_drain_near(T, F.storey_fitting)
	if (!D)
		return FALSE
	floor_drain_wash_tile(T, D, F.storey_fitting)
	F.visible_message(SPAN_NOTICE("The water runs away down \the [D]."))
	qdel(F)
	return TRUE

// ---- bath water ---------------------------------------------------------------
//
// On settlement maps a bath's water has to go somewhere:
// - A running shower wets the floor under it each minute, unless a floor drain
//   is on or beside it, or a closed curtain hangs round it.
// - A tub turned off empties onto the floor beside it, unless a floor drain is
//   on or beside it.
// - Someone stepping out of a shower or tub that ran lately drips a little
//   puddle where they step, unless a bath mat lies there.
// The puddles run away down a floor drain like any other.

#define BATH_SPILL_GAP 600
#define BATH_DRIP_TIME 300

/obj/structure/shower/var/tmp/next_bath_spill = 0
/obj/structure/shower/var/tmp/drips_until = 0

/obj/structure/shower/persistence_runtime_var(key)
	return key == "next_bath_spill" || key == "drips_until" || ..()

/// Returns TRUE when bath water rules apply, which depends on sewers.
/proc/bath_water_applies()
	return sewers_apply()

// Whether the bath water at S's spot has somewhere to go, or is kept in.
/// Returns TRUE when bath water is caught by a floor drain or a curtain.
/obj/structure/shower/proc/bath_water_contained()
	var/turf/T = get_turf(src)
	if (floor_drain_near(T, storey_of(src)))
		return TRUE
	if (!istype(src, /obj/structure/shower/bathtub))
		for (var/obj/structure/curtain/C in T) // any storey: the storey is checked below
			if (C.opacity && storey_same_actual_floor(src, C))
				return TRUE
	return FALSE

/// Creates a bath puddle with the given depth on T on the specified storey.
/proc/bath_water_puddle(turf/T, level, storey = 0)
	if (!istype(T, /turf/floor) || T.density)
		return null
	if (storey == AIRCRAFT_SKY_STOREY || storey == SEA_DIVED_STOREY || (storey && !loft_at(T, storey)))
		return null
	var/obj/effect/flooding/F = new /obj/effect/flooding(T)
	if (storey)
		F.storey_fitting_put(storey)
	F.flood_level = level
	F.update_icon()
	return F

// A free floor tile beside a tub for its water to run onto.
/// Returns a free floor turf beside the bath where spilled water can go, or null.
/obj/structure/shower/proc/bath_spill_turf()
	var/turf/T = get_turf(src)
	for (var/d in list(dir, turn(dir, 90), turn(dir, -90), turn(dir, 180)))
		var/turf/N = get_step(T, d)
		if (!istype(N, /turf/floor) || N.density || (storey_of(src) && !loft_at(N, storey_of(src))))
			continue
		var/blocked = FALSE
		for (var/obj/O in N) // any storey: the storey is checked below
			if (O.density && storey_of(O) == storey_of(src))
				blocked = TRUE
				break
		if (!blocked)
			return N
	return null

/// Called while the water runs, puddling the floor from a shower that is not contained.
/obj/structure/shower/proc/bath_water_running()
	drips_until = world.time + BATH_DRIP_TIME
	if (!bath_water_applies() || istype(src, /obj/structure/shower/bathtub) || world.time < next_bath_spill)
		return
	next_bath_spill = world.time + BATH_SPILL_GAP
	if (bath_water_contained())
		return
	bath_water_puddle(get_turf(src), 1, storey_of(src))

/// Called when the bath is turned off, spilling the bathwater when not contained.
/obj/structure/shower/proc/bath_water_turned_off()
	drips_until = world.time + BATH_DRIP_TIME
	if (!bath_water_applies() || !istype(src, /obj/structure/shower/bathtub))
		return
	if (bath_water_contained())
		// The tubful goes down the sewer (mains_fixtures.dm).
		mains_discharge(water_per_use, FALSE)
		return
	var/turf/T = bath_spill_turf()
	if (T && bath_water_puddle(T, 2, storey_of(src)))
		visible_message(SPAN_WARNING("The bathwater slops out of \the [src] across the floor. A floor drain beside it would take it away."))

/obj/structure/shower/process()
	. = ..()
	if (on)
		bath_water_running()

/obj/structure/shower/attack_hand(mob/M)
	var/was_on = on
	. = ..()
	if (was_on && !on)
		bath_water_turned_off()

// Stepping out wet drips on the floor, unless onto a bath mat.
/obj/structure/shower/Uncrossed(atom/movable/AM)
	..()
	if (!ishuman(AM) || world.time >= drips_until || !bath_water_applies())
		return
	addtimer(CALLBACK(src, PROC_REF(bath_drip), AM), 1)

/// Makes H leave a puddle where they drip after bathing, unless a mat is there.
/obj/structure/shower/proc/bath_drip(mob/living/human/H)
	if (QDELETED(H) || QDELETED(src))
		return
	var/turf/T = H.loc
	if (!isturf(T) || T == loc || get_dist(T, src) > 1 || !storey_same_actual_floor(src, H) || bath_mat_on(T, storey_of(H)))
		return
	bath_water_puddle(T, 1, storey_of(H))

/// Returns the bath mat on turf T on the given storey, or null.
/proc/bath_mat_on(turf/T, storey = 0)
	for (var/obj/item/bath_mat/M in T) // any storey: the storey is checked below
		if (!QDELETED(M) && storey_of(M) == storey)
			return M
	return null

/obj/item/bath_mat
	name = "bath mat"
	desc = "A thick cloth mat. Lay it beside a bath or shower and step out onto it, and the drips soak into it instead of puddling on the floor."
	icon = 'icons/obj/bath_mat.dmi'
	icon_state = "bath_mat"
	w_class = ITEM_SIZE_NORMAL
	flammable = TRUE

#undef BATH_SPILL_GAP
#undef BATH_DRIP_TIME

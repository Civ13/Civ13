// ============================================================
// Loose water and lava (docs/loose-liquids.md)
// ------------------------------------------------------------
// Rivers, lakes, canals and the lava of a crater are turfs: they never run dry
// and never rise. What is let out of them is loose: 1 to LIQUID_FULL units
// deep on a tile, on the ground or on one storey of it.
//
// - It falls first: down cellar and rock steps, unless a trapdoor is shut.
// - Then it evens out with the tiles beside it. On the ground the terrain
//   counts, so it runs downhill and into trenches.
// - Walls, shut doors and windows, shut sluice gates, flood walls and rock
//   hold it back.
// - Water soaks into soil and dries up on stone once it is only a film.
//   Lava leaves a skin behind as it runs, cools and hardens into rock.
// - Water and lava that meet harden the lava and boil the water away.
//
// The liquids process (code/processes/liquids.dm) moves only what is stirred.
// What has come to rest is looked at again every LIQUID_ROUND turns, so a wall
// taken down or a door opened needs no hook of its own.
//
// Wading, choking, drowned crops and doused fires ask flood_depth_at() and
// storey_water_share(), which count loose water.
// ============================================================

// No more tiles than this are ever covered at once.
#define LIQUID_MAX_TILES 1200
// Lava moves on one turn in this many. A turn is half a second.
#define LIQUID_LAVA_PACE 8
// Steps lava runs from where it came out before it is too stiff to go on.
#define LIQUID_LAVA_RUN 40
// Tiles one push looks through for room.
#define LIQUID_PUSH_REACH 400
// Seconds the table of ways down is kept.
#define LIQUID_WAYS_KEPT (5 SECONDS)
// Chances each round (10 seconds), in percent.
#define LIQUID_SOAK_CHANCE 50
#define LIQUID_FILM_CHANCE 30
#define LIQUID_COOL_CHANCE 10
#define LIQUID_CATCH_CHANCE 20
#define LIQUID_GLASS_CHANCE 10
#define LIQUID_QUENCH_GLASS_CHANCE 5
// Units of water in a container that harden one unit of lava.
#define LIQUID_DOUSE_UNITS 20

// Every loose liquid, and what moves now, each as thing = TRUE. Runtime only; made on first use.
var/global/list/loose_liquids
var/global/list/liquids_active
// "x,y,z,storey" of the head of a way down = list(turf at its foot, storey there, the stairs).
var/global/list/liquid_ways
var/global/liquid_ways_until = 0

// ---------------------------------------------------------------- what a tile is to a liquid

/// Returns the loose liquid on storey of T, or null.
/proc/liquid_at(turf/T, storey = 0)
	if (!T || !length(loose_liquids))
		return null
	for (var/obj/structure/loose_liquid/L in T) // any storey: the storey is checked below
		if (L.storey_fitting == storey && !QDELETED(L))
			return L
	return null

/// Returns how deep loose water stands on the ground at T, in terrain height levels.
/proc/liquid_water_levels(turf/T)
	var/obj/structure/loose_liquid/L = liquid_at(T, 0)
	return L && L.kind == LIQUID_WATER ? L.depth / LIQUID_PER_LEVEL : 0

/// Returns the share (0 dry to 1 full) of storey at T that loose water fills.
/proc/liquid_water_share(turf/T, storey)
	var/obj/structure/loose_liquid/L = liquid_at(T, storey)
	return L && L.kind == LIQUID_WATER ? L.depth / LIQUID_FULL : 0

/// Returns TRUE when loose lava covers storey of T.
/proc/liquid_lava_at(turf/T, storey = 0)
	var/obj/structure/loose_liquid/L = liquid_at(T, storey)
	return L ? L.kind == LIQUID_LAVA : FALSE

/// Returns TRUE when nobody would step onto storey of T on purpose: lava, or loose water over their head.
/proc/liquid_hazard_at(turf/T, storey = 0)
	var/obj/structure/loose_liquid/L = liquid_at(T, storey)
	return L ? (L.kind == LIQUID_LAVA || L.depth > LIQUID_PER_LEVEL) : FALSE

/// Returns the kind of water or lava that T itself is made of, or null for dry ground and other storeys.
/proc/liquid_source_at(turf/T, storey = 0)
	if (storey)
		return null
	if (is_open_water(T))
		return LIQUID_WATER
	return istype(T, /turf/floor/lava) ? LIQUID_LAVA : null

/// Returns TRUE when this object keeps water and lava off its tile.
/obj/proc/holds_back_liquid()
	return FALSE

/obj/covers/holds_back_liquid()
	return density

/obj/structure/simple_door/holds_back_liquid()
	return density

/obj/structure/window/holds_back_liquid()
	return density

/obj/structure/sluice_gate/holds_back_liquid()
	return !open

/obj/structure/flood_wall/holds_back_liquid()
	return crest() > 0

/// Returns TRUE when a liquid can be on storey of T at all.
/proc/liquid_open(turf/T, storey = 0)
	if (!T)
		return FALSE
	if (!storey)
		if (T.density || !istype(T, /turf/floor) || building_open_turf(T))
			return FALSE
	else
		var/floored = FALSE
		for (var/obj/structure/loft/P in T)
			if (QDELETED(P) || P.storey != storey)
				continue
			if (P.blocks)
				return FALSE
			floored = TRUE
		if (!floored)
			return FALSE
	for (var/obj/O in T) // any storey: the storey is checked below
		if (O.holds_back_liquid() && storey_of(O) == storey)
			return FALSE
	return TRUE

/// Returns the height of the bed of T on storey in units: the terrain on the ground, a trench a full tile lower, 0 elsewhere.
/proc/liquid_ground(turf/T, storey = 0)
	if (storey)
		return 0
	var/turf/floor/trench/cut = T
	if (istype(cut))
		return cut.trench_bed_level() * LIQUID_PER_LEVEL - LIQUID_FULL
	return terrain_height_at(T) * LIQUID_PER_LEVEL

/// Returns the table of open ways down, made again every few seconds while something runs.
/proc/liquid_ways_down()
	if (liquid_ways && world.time < liquid_ways_until)
		return liquid_ways
	liquid_ways = list()
	liquid_ways_until = world.time + LIQUID_WAYS_KEPT
	for (var/obj/structure/loft_stairs/S in loft_stairs_all)
		var/list/ends = storey_way_down_ends(S)
		if (!ends)
			continue
		var/turf/head = ends[3]
		liquid_ways["[head.x],[head.y],[head.z],[ends[4]]"] = list(ends[1], ends[2], S)
	return liquid_ways

/// Returns list(turf, storey) that a liquid on storey of T falls to, or null where the floor holds it.
/proc/liquid_fall(turf/T, storey = 0)
	if (!T || !length(loft_stairs_all))
		return null
	var/list/way = liquid_ways_down()["[T.x],[T.y],[T.z],[storey]"]
	if (!way)
		return null
	var/obj/structure/loft_stairs/S = way[3]
	if (QDELETED(S) || storey_trapdoor_lid_refusal(S, FALSE))
		return null
	return way

// ---------------------------------------------------------------- moving it

/// Puts up to amount units of kind on storey of T; lava comes with run steps left in it. Returns the units that left where they came from.
/proc/liquid_give(turf/T, storey, kind, amount, run = LIQUID_LAVA_RUN)
	var/lake = liquid_source_at(T, storey)
	if (lake)
		if (lake != kind)
			liquid_meet(T, storey, amount)
		return amount
	var/obj/structure/loose_liquid/L = liquid_at(T, storey)
	if (L && L.kind != kind)
		. = min(amount, L.depth)
		var/hot = L.kind == LIQUID_LAVA
		if (hot && . >= L.depth)
			L.harden(TRUE)
		else
			L.set_depth(L.depth - .)
			liquid_meet(T, storey, .)
		return
	if (!L)
		if (length(loose_liquids) >= LIQUID_MAX_TILES)
			return 0
		L = new(T)
		L.kind = kind
		L.liquid_register()
		if (storey)
			L.storey_fitting_put(storey)
	. = min(amount, LIQUID_FULL - L.depth)
	L.run = max(L.run, run)
	L.set_depth(L.depth + .)

/// Water and lava came together on storey of T: steam, and now and then a lump of volcanic glass.
/proc/liquid_meet(turf/T, storey, amount)
	playsound(T, 'sound/effects/extinguish.ogg', 40, TRUE)
	if (!storey)
		var/obj/effect/effect/steam/puff = new(T)
		QDEL_IN(puff, 2 SECONDS)
	if (prob(amount * LIQUID_QUENCH_GLASS_CHANCE))
		liquid_leave_glass(T, storey)

/// Leaves a nodule of volcanic glass on storey of T.
/proc/liquid_leave_glass(turf/T, storey)
	var/obj/item/weapon/obsidian_nodule/glass = new(T)
	if (storey)
		glass.loft_item_put_up(storey)

/// Presses amount units of kind into storey at T, through what is already there to the nearest room, nowhere higher than surface. Returns the units that found room.
/proc/liquid_push(kind, turf/T, storey, amount, surface, run = LIQUID_LAVA_RUN)
	. = 0
	if (!liquid_open(T, storey))
		return
	var/list/queue = list(T)
	var/list/seen = list()
	seen[T] = run
	for (var/i = 1, i <= queue.len && i <= LIQUID_PUSH_REACH, i++)
		var/turf/here = queue[i]
		var/left = seen[here]
		if (liquid_source_at(here, storey))
			continue
		var/ground = liquid_ground(here, storey)
		var/room = min(LIQUID_FULL, surface - ground)
		var/obj/structure/loose_liquid/L = liquid_at(here, storey)
		if (L && L.kind == kind)
			room -= L.depth
		if (room >= 1)
			. += liquid_give(here, storey, kind, min(round(room), amount - .), left)
			if (. >= amount)
				return
		L = liquid_at(here, storey)
		// Only through what is wet already, and lava only as far as it still runs.
		if (!L || L.kind != kind || (kind == LIQUID_LAVA && left <= 0))
			continue
		for (var/d in cardinal)
			var/turf/next = get_step(here, d)
			if (!next || !isnull(seen[next]) || liquid_ground(next, storey) >= surface || !liquid_open(next, storey))
				continue
			seen[next] = left - 1
			queue += next

/// Has thing take its turn when the liquids process next runs.
/proc/liquid_wake(atom/movable/thing)
	LAZYINITLIST(liquids_active)
	liquids_active[thing] = TRUE

/// Lets thing rest until it is stirred again.
/proc/liquid_rest(atom/movable/thing)
	if (liquids_active)
		liquids_active -= thing

/// Stirs the liquids on storey of T and beside it.
/proc/liquid_stir(turf/T, storey = 0)
	if (!T || !length(loose_liquids))
		return
	for (var/turf/near in list(T, get_step(T, NORTH), get_step(T, SOUTH), get_step(T, EAST), get_step(T, WEST)))
		var/obj/structure/loose_liquid/L = liquid_at(near, storey)
		if (L)
			liquid_wake(L)

/// Tells the liquids that storey of T was dug out, opened or filled: what lies beside it may run in.
/proc/liquid_ground_changed(turf/T, storey = 0)
	if (!T)
		return
	liquid_stir(T, storey)
	for (var/turf/near in list(T, get_step(T, NORTH), get_step(T, SOUTH), get_step(T, EAST), get_step(T, WEST)))
		if (storey)
			for (var/obj/structure/S in near) // any storey: the storey is checked below
				if (S.storey_fitting == storey && S.lets_out_liquid())
					liquid_wake(S)
		else
			liquid_feed_check(near)

/// Returns TRUE when this structure holds water or lava that runs into rock dug open beside it.
/obj/structure/proc/lets_out_liquid()
	return FALSE

/// One turn of a structure that waits in the liquids process.
/obj/structure/proc/liquid_turn(turn)
	liquid_rest(src)

// ---------------------------------------------------------------- the liquid itself

/obj/structure/loose_liquid
	name = "water"
	desc = "Water standing where it doesn't belong. It runs on wherever it can."
	icon = 'icons/effects/loose_liquid.dmi'
	icon_state = "water-1-0"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	layer = 2.15
	mouse_opacity = 1
	var/kind = LIQUID_WATER
	// Units on this tile, 1 to LIQUID_FULL.
	var/depth = 0
	// Steps this lava still runs.
	var/run = 0

/obj/structure/loose_liquid/New()
	..()
	if (depth)
		liquid_register()

/obj/structure/loose_liquid/after_load()
	..()
	depth = Clamp(round(depth), 0, LIQUID_FULL)
	if (!depth || !isturf(loc))
		qdel(src)
		return
	liquid_register()
	update_icon()
	liquid_wake(src)

/// Adds this liquid to the list of them all.
/obj/structure/loose_liquid/proc/liquid_register()
	LAZYINITLIST(loose_liquids)
	loose_liquids[src] = TRUE

/obj/structure/loose_liquid/Destroy()
	var/turf/T = loc
	if (loose_liquids)
		loose_liquids -= src
	liquid_rest(src)
	depth = 0
	set_light(0)
	. = ..()
	if (isturf(T))
		show_around(T)
		liquid_stir(T, storey_fitting)

/obj/structure/loose_liquid/ex_act(severity)
	return

/// Sets how deep this liquid is; none left takes it away.
/obj/structure/loose_liquid/proc/set_depth(new_depth)
	new_depth = Clamp(new_depth, 0, LIQUID_FULL)
	if (new_depth == depth)
		return
	if (!new_depth)
		qdel(src)
		return
	var/first = !depth
	depth = new_depth
	update_icon()
	liquid_wake(src)
	liquid_stir(loc, storey_fitting)
	if (first)
		show_around(loc)
		if (kind == LIQUID_LAVA)
			touch_things()

/obj/structure/loose_liquid/liquid_turn(turn)
	if (kind == LIQUID_LAVA && turn % LIQUID_LAVA_PACE)
		return
	var/turf/T = loc
	if (!isturf(T))
		liquid_rest(src)
		return
	var/storey = storey_fitting
	// A river or a canal has taken the tile since.
	var/lake = liquid_source_at(T, storey)
	if (lake)
		if (lake != kind)
			liquid_meet(T, storey, depth)
		qdel(src)
		return
	// A wall was put up here.
	if (!liquid_open(T, storey))
		qdel(src)
		return
	var/list/fall = liquid_fall(T, storey)
	if (fall && liquid_open(fall[1], fall[2]))
		var/fallen = liquid_give(fall[1], fall[2], kind, depth, run)
		if (fallen)
			if (fallen > 2 && kind == LIQUID_WATER)
				playsound(fall[1], 'sound/effects/watersplash.ogg', 25, TRUE)
			set_depth(depth - fallen)
			return
	if (!run_sideways(T, storey))
		liquid_rest(src)

/// Evens this liquid out with the tiles beside T. Returns TRUE when some of it moved.
/obj/structure/loose_liquid/proc/run_sideways(turf/T, storey)
	. = FALSE
	// Lava leaves a skin of itself behind and stiffens as it goes.
	var/skin = kind == LIQUID_LAVA ? 1 : 0
	if (depth <= skin || (skin && run <= 0))
		return
	var/ground = liquid_ground(T, storey)
	for (var/d in shuffle(cardinal))
		var/turf/N = get_step(T, d)
		if (!liquid_open(N, storey))
			continue
		var/spare = depth - skin
		var/amount = 0
		var/lake = liquid_source_at(N, storey)
		var/there = liquid_ground(N, storey)
		if (lake)
			// A crater keeps its own lava; a lake lower than this takes all it is given.
			if (lake == LIQUID_WATER && ground + depth > there)
				amount = spare
		else
			var/obj/structure/loose_liquid/other = liquid_at(N, storey)
			if (other && other.kind != kind)
				if (ground + depth > there)
					amount = min(spare, other.depth)
			else
				var/gap = ground + depth - there - (other ? other.depth : 0)
				if (gap >= 2)
					amount = min(spare, max(1, round(gap / 2)))
		if (amount < 1)
			continue
		amount = liquid_give(N, storey, kind, amount, run - 1)
		if (!amount)
			continue
		. = TRUE
		set_depth(depth - amount)
		if (QDELETED(src) || depth <= skin)
			return

/// One round of soaking away, drying up or cooling, every 10 seconds.
/obj/structure/loose_liquid/proc/liquid_round()
	if (kind == LIQUID_LAVA)
		if (prob(LIQUID_COOL_CHANCE))
			if (depth > 1)
				set_depth(depth - 1)
			else
				harden()
				return
	else if (soaks_away() ? prob(LIQUID_SOAK_CHANCE) : (depth == 1 && prob(LIQUID_FILM_CHANCE)))
		set_depth(depth - 1)
		if (QDELETED(src))
			return
	liquid_wake(src)

/// Returns TRUE when the ground under this water drinks it.
/obj/structure/loose_liquid/proc/soaks_away()
	var/turf/T = loc
	return !storey_fitting && T.is_diggable && !T.iscovered()

/// Turns this lava to rock: open ground and trenches become cooled lava. quenched: water did it.
/obj/structure/loose_liquid/proc/harden(quenched = FALSE)
	var/turf/T = loc
	var/storey = storey_fitting
	qdel(src)
	if (!isturf(T))
		return
	if (quenched)
		liquid_meet(T, storey, 1)
	if (storey || T.iscovered() || !(T.is_diggable || istype(T, /turf/floor/trench)))
		return
	T.ChangeTurf(/turf/floor/dirt/dry_lava)
	if (prob(quenched ? LIQUID_GLASS_CHANCE * 3 : LIQUID_GLASS_CHANCE))
		liquid_leave_glass(T, storey)

// ---------------------------------------------------------------- what it does

/obj/structure/loose_liquid/Crossed(atom/movable/A)
	..()
	if (kind == LIQUID_LAVA && depth && isliving(A) && storey_of(A) == storey_fitting)
		burn_body(A)

/// Every two seconds: burns, soaks or puts out who and what is in it.
/obj/structure/loose_liquid/proc/touch_things()
	var/turf/T = loc
	if (!isturf(T))
		return
	if (kind == LIQUID_WATER)
		if (depth < 2)
			return
		for (var/obj/effect/fire/F in T) // any storey: the storey is checked below
			if (F.storey_fitting == storey_fitting)
				qdel(F)
		if (depth >= 4)
			for (var/mob/living/L in T) // any storey: the storey is checked below
				if (L.on_fire && storey_of(L) == storey_fitting)
					L.ExtinguishMob()
		return
	// Whoever crosses a trench on a bridge stands over what runs in it.
	var/bridged = !storey_fitting && istype(T, /turf/floor/trench) && T.iscovered()
	for (var/atom/movable/A in T.contents.Copy()) // any storey: the storey is checked below
		if (QDELETED(src))
			return
		if (A == src || QDELETED(A) || storey_of(A) != storey_fitting)
			continue
		if (isliving(A))
			if (!bridged)
				burn_body(A)
		else if (isobj(A))
			burn_thing(A)
	// What holds it back catches fire too if it can.
	for (var/d in cardinal)
		for (var/obj/O in get_step(T, d)) // any storey: the storey is checked below
			if (O.flammable && O.holds_back_liquid() && storey_of(O) == storey_fitting && prob(LIQUID_CATCH_CHANCE))
				burn_thing(O)

/// Burns L, who stands in this lava.
/obj/structure/loose_liquid/proc/burn_body(mob/living/L)
	if (L.aloft_in || (L.status_flags & GODMODE))
		return
	var/turf/T = loc
	if (!storey_fitting && istype(T, /turf/floor/trench) && T.iscovered())
		return
	var/heat = 12 + depth * 2
	if (ishuman(L))
		var/mob/living/human/H = L
		H.apply_damage(heat, BURN, pick("l_foot", "r_foot", "l_leg", "r_leg"))
	else
		L.adjustBurnLoss(heat)
	if (QDELETED(L))
		return
	to_chat(L, SPAN_DANGER("The lava burns you!"))
	L.adjust_fire_stacks(1)
	L.IgniteMob()

/// Burns up O if it can burn.
/obj/structure/loose_liquid/proc/burn_thing(obj/O)
	if (!O.flammable || istype(O, /obj/effect) || istype(O, /obj/structure/loft) || istype(O, /obj/roof))
		return
	var/turf/T = get_turf(O)
	O.visible_message(SPAN_WARNING("\The [O] burns up in the lava."))
	qdel(O)
	// The fire that is left spreads by the rules for any fire.
	var/lit = FALSE
	for (var/obj/effect/fire/F in T) // any storey: the storey is checked below
		if (F.storey_fitting == storey_fitting)
			lit = TRUE
	if (!lit)
		new /obj/effect/fire(T, storey_fitting)

/obj/structure/loose_liquid/examine(mob/user, distance = -1)
	. = ..()
	if (!.)
		return
	if (kind == LIQUID_LAVA)
		to_chat(user, SPAN_WARNING(run > 0 && depth > 1 ? "It is still creeping on. Water hardens it, and so does time." : "It has stopped moving and is starting to harden."))
		return
	switch (depth)
		if (1)
			to_chat(user, SPAN_NOTICE("It is only a film."))
		if (2 to 3)
			to_chat(user, SPAN_NOTICE("It is knee-deep."))
		if (4 to 5)
			to_chat(user, SPAN_NOTICE("It is chest-deep."))
		else
			to_chat(user, SPAN_WARNING("It is over your head."))

/obj/structure/loose_liquid/attack_hand(mob/user)
	if (kind == LIQUID_LAVA)
		to_chat(user, SPAN_WARNING("The heat drives you back."))
		return
	return ..()

/obj/structure/loose_liquid/attackby(obj/item/O, mob/user)
	var/obj/item/weapon/reagent_containers/RG = O
	if (!istype(RG) || !RG.is_open_container() || !RG.reagents)
		return kind == LIQUID_LAVA ? TRUE : ..()
	if (kind == LIQUID_LAVA)
		var/water = RG.reagents.get_reagent_amount("water")
		var/units = min(depth, round(water / LIQUID_DOUSE_UNITS))
		if (units < 1)
			to_chat(user, SPAN_WARNING("You need at least [LIQUID_DOUSE_UNITS] units of water to harden any of it."))
			return TRUE
		RG.reagents.remove_reagent("water", units * LIQUID_DOUSE_UNITS)
		user.visible_message(SPAN_NOTICE("[user] pours water on the lava, and it hisses and darkens."), SPAN_NOTICE("You pour water on the lava, and it hisses and darkens."))
		user.setClickCooldown(5)
		if (units >= depth)
			harden(TRUE)
		else
			liquid_meet(loc, storey_fitting, units)
			set_depth(depth - units)
		return TRUE
	var/room = RG.reagents.get_free_space()
	if (room <= 0)
		to_chat(user, SPAN_WARNING("\The [RG] is full."))
		return TRUE
	if (!do_after(user, 15, src, check_for_repeats = FALSE) || QDELETED(src) || QDELETED(RG))
		return TRUE
	room = min(room, RG.reagents.get_free_space(), RG.amount_per_transfer_from_this)
	if (room <= 0)
		return TRUE
	RG.reagents.add_reagent("water", room)
	playsound(get_turf(user), 'sound/effects/watersplash.ogg', 50, TRUE)
	to_chat(user, SPAN_NOTICE("You bail water into \the [RG]."))
	// A full bucket is a good part of a shallow tile; a cup is not.
	if (prob(room * 2))
		set_depth(depth - 1)
	return TRUE

// ---------------------------------------------------------------- how it looks

/obj/structure/loose_liquid/update_icon()
	if (!isturf(loc))
		return
	var/joined = 0
	for (var/d in cardinal)
		var/turf/N = get_step(src, d)
		var/obj/structure/loose_liquid/L = liquid_at(N, storey_fitting)
		if ((L && L.kind == kind) || liquid_source_at(N, storey_fitting) == kind)
			joined |= d
	if (kind == LIQUID_LAVA)
		name = "lava"
		desc = "Molten rock on the move."
		icon_state = "lava-[depth >= 4 ? 0 : (depth >= 2 ? 1 : 2)]-[joined]"
		// One tile in nine lights the rest.
		if (!light_range && !(x % 3) && !(y % 3))
			set_light(4, 2, "#ff7a1a")
	else
		icon_state = "water-[depth >= 6 ? 4 : (depth >= 4 ? 3 : (depth >= 2 ? 2 : 1))]-[joined]"
	mouse_opacity = depth >= 2 || kind == LIQUID_LAVA

/// Joins what lies beside T to it, or parts it again.
/obj/structure/loose_liquid/proc/show_around(turf/T)
	for (var/d in cardinal)
		var/obj/structure/loose_liquid/L = liquid_at(get_step(T, d), storey_fitting)
		if (L)
			L.update_icon()

#undef LIQUID_MAX_TILES
#undef LIQUID_LAVA_PACE
#undef LIQUID_LAVA_RUN
#undef LIQUID_PUSH_REACH
#undef LIQUID_WAYS_KEPT
#undef LIQUID_SOAK_CHANCE
#undef LIQUID_FILM_CHANCE
#undef LIQUID_COOL_CHANCE
#undef LIQUID_CATCH_CHANCE
#undef LIQUID_GLASS_CHANCE
#undef LIQUID_QUENCH_GLASS_CHANCE
#undef LIQUID_DOUSE_UNITS

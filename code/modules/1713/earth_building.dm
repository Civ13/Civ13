// Cob and adobe: earthen walls from clay and straw, no kiln needed.
//
// Hit straw with a clay lump (one of each) to make either:
// - cob mix, piled straight onto the wall in lifts. Each lift has to firm up
//   before the next goes on, and cannot be laid in the rain under open sky.
// - wet adobe bricks, which dry by themselves after a few minutes (not while
//   they sit out in the rain). Dry bricks lay course after course with no wait.
//
// Both walls hold warmth well and are heavy, so they even out the heat of the
// day and the cold of the night (building_insulation.dm). Bare earth weathers
// twice as fast; a limewash or paint coat (home_finishes.dm) keeps it at the
// ordinary earth wall rate. They are softer than stone against rams and shot.

/// Clay lumps and straw one batch of cob or adobe takes.
#define EARTH_MIX_CLAY 1
#define EARTH_MIX_STRAW 1
/// How long a fresh cob lift needs before the next goes on.
#define COB_LIFT_DRY (90 SECONDS)
/// How long fresh adobe bricks take to dry.
#define ADOBE_BRICK_DRY (5 MINUTES)
/// Counted seasons a limewashed earth wall lasts; the same as a dirt wall
/// (CONSTRUCTION_EARTH_SEASONS, checked by tests/earth_building/probe.dm).
#define EARTH_WALL_SEASONS 128

/// Whether rain falls straight onto A: a loft or balcony over it keeps it off (storey_covered only answers for things, not turfs).
/proc/earth_building_rained_on(atom/A)
	var/turf/T = get_turf(A)
	return T && !home_turf_inside(T) && !under_canopy(T, A) && !storey_covered(A) && weather_at(T) == WEATHER_WET

/// How long a lift of cob needs before it bears the next.
/proc/cob_lift_dry_time()
	return COB_LIFT_DRY

/// Mixes a clay lump stack with straw into cob or adobe for user. Returns TRUE when it handled the click.
/proc/earth_building_mix(obj/item/stack/material/clay/C, obj/item/stack/material/straw/S, mob/user)
	if (!istype(C) || !istype(S) || !user)
		return FALSE
	var/choice = WWinput(user, "Tread the clay and straw into what?", "Cob and Adobe", "Cob", list("Cob", "Adobe Bricks", "Cancel"))
	if (choice == "Cancel" || QDELETED(C) || QDELETED(S))
		return TRUE
	if (C.amount < EARTH_MIX_CLAY || S.amount < EARTH_MIX_STRAW)
		to_chat(user, SPAN_WARNING("You need [EARTH_MIX_CLAY] clay and [EARTH_MIX_STRAW] straw."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] treads straw into the clay."), SPAN_NOTICE("You tread the straw into the clay."))
	if (!do_after(user, 30, C) || QDELETED(C) || QDELETED(S) || C.amount < EARTH_MIX_CLAY || S.amount < EARTH_MIX_STRAW)
		return TRUE
	var/turf/T = get_turf(C)
	C.use(EARTH_MIX_CLAY)
	S.use(EARTH_MIX_STRAW)
	if (choice == "Adobe Bricks")
		var/obj/item/weapon/adobe_bricks/B = new(T)
		B.start_drying()
		to_chat(user, SPAN_NOTICE("You mould a few wet adobe bricks. Leave them to dry before you build with them."))
	else
		new /obj/item/weapon/cob_mix(T)
		to_chat(user, SPAN_NOTICE("You knead a heap of cob, ready to pile onto a wall."))
	return TRUE

/obj/item/stack/material/straw/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/material/clay) && earth_building_mix(W, src, user))
		return
	return ..()

// ---- materials ----------------------------------------------------------

/obj/item/weapon/cob_mix
	name = "cob"
	desc = "Clay trodden together with straw. Pile it onto a wall, a lift at a time. Use it in hand to start a cob wall."
	icon = 'icons/obj/earth_building.dmi'
	icon_state = "cob"
	w_class = ITEM_SIZE_NORMAL
	flammable = FALSE
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK

/obj/item/weapon/cob_mix/on_runtime_spawn()
	..()
	icon_state = pick("cob", "cob2", "cob3")

/obj/item/weapon/cob_mix/attack_self(mob/user)
	if (!wall_foundation_tile_free(user, /obj/covers/cob_wall/incomplete))
		return
	if (earth_building_rained_on(user))
		to_chat(user, SPAN_WARNING("The rain would wash the cob away. Build under a roof or wait for it to stop."))
		return
	to_chat(user, SPAN_NOTICE("You start piling the first lift of a cob wall..."))
	if (do_after(user, 30, src) && wall_foundation_tile_free(user, /obj/covers/cob_wall/incomplete))
		var/obj/foundation = wall_lay_foundation(src, user, /obj/covers/cob_wall/incomplete)
		if (foundation)
			// On an upper floor it is the works of a storey wall (multiz/storey_walls.dm).
			if (istype(foundation, /obj/structure/storey_wall_works))
				var/obj/structure/storey_wall_works/works = foundation
				works.wet_until = world.time + COB_LIFT_DRY
			else
				var/obj/covers/cob_wall/incomplete/W = foundation
				W.wet_until = world.time + COB_LIFT_DRY
			to_chat(user, SPAN_NOTICE("You pile the first lift of the cob wall. Let it firm up before the next."))

/obj/item/weapon/adobe_bricks
	name = "adobe bricks"
	desc = "Sun-dried bricks of clay and straw. Use them in hand to start an adobe wall."
	icon = 'icons/obj/earth_building.dmi'
	icon_state = "adobe_bricks"
	w_class = ITEM_SIZE_NORMAL
	flammable = FALSE
	force = WEAPON_FORCE_WEAK + 2
	throwforce = WEAPON_FORCE_WEAK + 2
	/// When the bricks are dry, or 0 when they already are.
	var/tmp/dry_at = 0

/// Marks the bricks freshly moulded and wet.
/obj/item/weapon/adobe_bricks/proc/start_drying()
	dry_at = world.time + ADOBE_BRICK_DRY
	name = "wet adobe bricks"
	icon_state = "adobe_bricks_wet"

/// Returns TRUE when the bricks are dry, drying them first if their time has come.
/obj/item/weapon/adobe_bricks/proc/adobe_dry()
	if (!dry_at)
		return TRUE
	// Rain on bricks left out under the sky keeps them wet.
	if (isturf(loc) && earth_building_rained_on(src))
		dry_at = max(dry_at, world.time + ADOBE_BRICK_DRY / 2)
		return FALSE
	if (world.time < dry_at)
		return FALSE
	dry_at = 0
	name = initial(name)
	icon_state = initial(icon_state)
	return TRUE

/obj/item/weapon/adobe_bricks/examine(mob/user)
	..()
	if (!adobe_dry())
		to_chat(user, SPAN_NOTICE("They are still wet. They will be dry in about [max(1, round((dry_at - world.time) / 600, 1))] minute\s."))

/obj/item/weapon/adobe_bricks/attack_self(mob/user)
	if (!adobe_dry())
		to_chat(user, SPAN_WARNING("These bricks are still wet; they would slump in a wall. Leave them to dry."))
		return
	if (!wall_foundation_tile_free(user, /obj/covers/adobe_wall/incomplete))
		return
	to_chat(user, SPAN_NOTICE("You start laying an adobe wall..."))
	if (do_after(user, 25, src) && wall_foundation_tile_free(user, /obj/covers/adobe_wall/incomplete) && wall_lay_foundation(src, user, /obj/covers/adobe_wall/incomplete))
		to_chat(user, SPAN_NOTICE("You lay the first course of the adobe wall."))

// ---- walls --------------------------------------------------------------

/obj/covers/cob_wall
	name = "cob wall"
	desc = "A thick wall of clay and straw piled up by hand. It keeps a house warm in winter and cool in summer."
	icon = 'icons/obj/earth_building.dmi'
	icon_state = "cob_wall"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 650
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	explosion_resistance = 5
	material = "cob"
	hardness = 60
	buildstack = /obj/item/weapon/cob_mix

/obj/covers/cob_wall/doorway
	name = "cob doorway"
	desc = "A doorway through a thick cob wall."
	icon_state = "cob_doorway"
	density = FALSE
	opacity = FALSE

/obj/covers/adobe_wall
	name = "adobe wall"
	desc = "A wall of sun-dried clay and straw bricks. Heavy walls like these keep the worst of the day's heat out."
	icon = 'icons/obj/earth_building.dmi'
	icon_state = "adobe_wall"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 600
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	explosion_resistance = 5
	material = "adobe"
	hardness = 60
	buildstack = /obj/item/weapon/adobe_bricks

/obj/covers/adobe_wall/doorway
	name = "adobe doorway"
	desc = "A doorway through an adobe wall."
	icon_state = "adobe_doorway"
	density = FALSE
	opacity = FALSE

// Earth weathers like a dirt wall, twice as fast while bare.
/obj/covers/cob_wall/seasonal_construction_lifetime()
	return wall && !incomplete ? EARTH_WALL_SEASONS : 0

/obj/covers/adobe_wall/seasonal_construction_lifetime()
	return wall && !incomplete ? EARTH_WALL_SEASONS : 0

// Lime plaster (wall_layers.dm) keeps the rain off as well as a coat does.
/obj/covers/cob_wall/seasonal_construction_rate()
	return ..() * (home_finished() || wall_plaster == "lime" ? 1 : 2)

/obj/covers/adobe_wall/seasonal_construction_rate()
	return ..() * (home_finished() || wall_plaster == "lime" ? 1 : 2)

/obj/covers/cob_wall/examine(mob/user)
	..()
	if (!incomplete && !home_finished() && wall_plaster != "lime")
		to_chat(user, SPAN_NOTICE("The bare earth weathers quickly. Limewash or lime plaster would protect it."))

/obj/covers/adobe_wall/examine(mob/user)
	..()
	if (!incomplete && !home_finished() && wall_plaster != "lime")
		to_chat(user, SPAN_NOTICE("The bare earth weathers quickly. Limewash or lime plaster would protect it."))

/// Asks user what the finished earth wall W becomes: a wall, a doorway or a window.
/proc/earth_wall_finish_shape(obj/covers/W, mob/user, doorway_type, window_type)
	var/choice = WWinput(user, "What should this be?", "Earth Wall", "Wall", list("Wall", "Doorway", "Window"))
	if (QDELETED(W) || choice == "Wall")
		return W
	var/turf/T = get_turf(W)
	var/list/materials = W.wall_build_materials
	qdel(W)
	if (choice == "Window")
		new window_type(T)
		return null
	var/obj/covers/D = new doorway_type(T)
	D.wall_build_materials = materials
	T.recalc_atom_opacity()
	T.reconsider_lights()
	los_invalidate(D, TRUE)
	return D

/obj/covers/cob_wall/incomplete
	name = "cob wall"
	desc = "A cob wall being piled up a lift at a time."
	icon_state = "cob_wall_inc1"
	opacity = FALSE
	incomplete = TRUE
	health = 40
	var/stage = 1
	/// When the newest lift has firmed up enough for another.
	var/tmp/wet_until = 0

/obj/covers/cob_wall/incomplete/examine(mob/user)
	..()
	if (world.time < wet_until)
		to_chat(user, SPAN_NOTICE("The top lift is still wet."))

/obj/covers/cob_wall/incomplete/attackby(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/cob_mix))
		return ..()
	if (world.time < wet_until)
		to_chat(user, SPAN_WARNING("The last lift is still wet and would slump under another. Let it firm up first."))
		return
	if (earth_building_rained_on(src))
		to_chat(user, SPAN_WARNING("The rain would wash the cob away. Wait for it to stop."))
		return
	to_chat(user, SPAN_NOTICE("You start piling another lift of cob..."))
	if (!do_after(user, 30, src) || QDELETED(src) || world.time < wet_until || !wall_pay_course(W, user))
		return
	if (stage >= 3)
		to_chat(user, SPAN_NOTICE("You finish the cob wall."))
		var/obj/covers/finished = new /obj/covers/cob_wall(loc)
		finished.wall_build_materials = wall_build_materials
		qdel(src)
		earth_wall_finish_shape(finished, user, /obj/covers/cob_wall/doorway, /obj/structure/window_frame/redearth)
		return
	stage++
	icon_state = "cob_wall_inc[stage]"
	base_icon_state = icon_state
	health = 40 * stage
	wet_until = world.time + COB_LIFT_DRY
	to_chat(user, SPAN_NOTICE("You pile on another lift. Let it firm up before the next."))

/obj/covers/adobe_wall/incomplete
	name = "adobe wall"
	desc = "An adobe wall being laid a course at a time."
	icon_state = "adobe_wall_inc1"
	opacity = FALSE
	incomplete = TRUE
	health = 40
	var/stage = 1

/obj/covers/adobe_wall/incomplete/attackby(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/adobe_bricks))
		return ..()
	var/obj/item/weapon/adobe_bricks/B = W
	if (!B.adobe_dry())
		to_chat(user, SPAN_WARNING("These bricks are still wet; they would slump in the wall."))
		return
	to_chat(user, SPAN_NOTICE("You start laying another course of adobe..."))
	if (!do_after(user, 20, src) || QDELETED(src) || !wall_pay_course(W, user))
		return
	if (stage >= 3)
		to_chat(user, SPAN_NOTICE("You finish the adobe wall."))
		var/obj/covers/finished = new /obj/covers/adobe_wall(loc)
		finished.wall_build_materials = wall_build_materials
		qdel(src)
		earth_wall_finish_shape(finished, user, /obj/covers/adobe_wall/doorway, /obj/structure/window_frame/clay)
		return
	stage++
	icon_state = "adobe_wall_inc[stage]"
	base_icon_state = icon_state
	health = 40 * stage

/obj/covers/cob_wall/incomplete/CanPass(atom/movable/mover, turf/target, height = 0, air_group = 0)
	return earth_wall_incomplete_pass(src, mover)

/obj/covers/adobe_wall/incomplete/CanPass(atom/movable/mover, turf/target, height = 0, air_group = 0)
	return earth_wall_incomplete_pass(src, mover)

/// Half-built walls let flying drones over and some shots through.
/proc/earth_wall_incomplete_pass(obj/covers/W, atom/movable/mover)
	if (istype(mover, /obj/structure/drone))
		var/obj/structure/drone/D = mover
		if (D.flying)
			return TRUE
	if (istype(mover, /obj/item/projectile))
		var/obj/item/projectile/P = mover
		return prob(20 + (P.penetrating * 2))
	return !W.density

#undef EARTH_MIX_CLAY
#undef EARTH_MIX_STRAW
#undef COB_LIFT_DRY
#undef ADOBE_BRICK_DRY
#undef EARTH_WALL_SEASONS

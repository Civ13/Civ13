// What a wizard's spells put into the world: flying fire, seeking stars,
// walls of force, the shape a wizard takes without a body, and short flashes.
// Each one belongs to a storey and never leaves it (wizard_places.dm).

// ---------------------------------------------------------------- flashes

// Drawn on one storey of its tile, and only there.
/obj/effect/wizard_magic
	name = "magic"
	icon = 'icons/effects/wizard_magic.dmi'
	icon_state = "puff"
	anchored = TRUE
	density = FALSE
	mouse_opacity = 0
	should_save = FALSE
	layer = 5
	var/storey = 0

/obj/effect/wizard_magic/New(loc, on_storey = 0)
	..()
	storey = on_storey
	if (!storey)
		return
	storey_fitting = storey
	storey_fitting_show() // storey_fittings.dm
	layer = LOFT_WALKER_LAYER + 0.1

/// Shows state on turf T on storey for time deciseconds.
/proc/wizard_flash(turf/T, storey, state, time = 8)
	if (!istype(T))
		return null
	var/obj/effect/wizard_magic/F = new(T, storey)
	F.icon_state = state
	QDEL_IN(F, time)
	return F

// ---------------------------------------------------------------- fire in the hand

// Held until thrown with a click. It goes out when let go of or left too long.
/obj/item/wizard_fire
	name = "ball of fire"
	desc = "It burns without hurting your hand. Click where to throw it."
	icon = 'icons/obj/wizard.dmi'
	icon_state = "hand_fire"
	item_state = "hand_fire"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_wizard.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_wizard.dmi',
		)
	w_class = ITEM_SIZE_GARGANTUAN
	force = 0
	throwforce = 0
	flags = NOBLUDGEON
	should_save = FALSE
	dropsound = null
	var/datum/wizard_spell/aimed/spell = null

/obj/item/wizard_fire/New(loc, datum/wizard_spell/aimed/S)
	..()
	spell = S
	set_light(3, 1, "#ff9a3c")

/obj/item/wizard_fire/Destroy()
	if (spell?.held == src)
		spell.held = null
	spell = null
	return ..()

/obj/item/wizard_fire/dropped(mob/user)
	QDEL_IN(src, 0)

/obj/item/wizard_fire/resolve_attackby(atom/A, mob/user, icon_x, icon_y)
	return throw_fire(A, user)

/obj/item/wizard_fire/afterattack(atom/target, mob/user, proximity, params)
	throw_fire(target, user)

/obj/item/wizard_fire/attack_self(mob/user)
	to_chat(user, SPAN_NOTICE("You close your hand and the fire goes out."))
	qdel(src)
	return TRUE

/// Throws the fire at A for user. Returns TRUE, so nothing else comes of the click.
/obj/item/wizard_fire/proc/throw_fire(atom/A, mob/living/human/user)
	if (spell && istype(user) && get_turf(A) && A != src)
		spell.throw_at_target(user, get_turf(A))
	return TRUE

// ---------------------------------------------------------------- fireball

#define FIREBALL_RANGE 9
#define FIREBALL_HIT 25 // burn to whoever it bursts on
#define FIREBALL_NEAR 12 // burn to those beside them

/obj/effect/wizard_magic/fireball
	name = "fireball"
	icon_state = "fireball"
	var/tmp/list/path = null
	var/tmp/caster_name = ""

/// Flies to target along a straight line, a cell a tick, and bursts at the first person, wall or window in its way.
/obj/effect/wizard_magic/fireball/proc/fly(turf/target, by = "")
	caster_name = by
	set_light(3, 1, "#ff9a3c")
	path = getline(get_turf(src), target)
	path -= loc
	if (path.len > FIREBALL_RANGE)
		path.Cut(FIREBALL_RANGE + 1)
	if (path.len)
		transform = matrix().Turn(-arctan(target.x - x, target.y - y)) // drawn flying east
	fly_step()

/obj/effect/wizard_magic/fireball/proc/fly_step()
	if (QDELETED(src))
		return
	var/turf/N = length(path) ? path[1] : null
	if (!N || compartment_tile_closed(N, storey))
		burst()
		return
	path.Cut(1, 2)
	loc = N
	if (length(station_living_on(N, storey)))
		burst()
		return
	addtimer(CALLBACK(src, PROC_REF(fly_step)), 1)

/// Bursts where it is: fire over this cell and those beside it that air could reach. It holes no hull. Returns the number burnt.
/obj/effect/wizard_magic/fireball/proc/burst()
	. = 0
	var/turf/here = get_turf(src)
	playsound(here, 'sound/effects/bang.ogg', 60, TRUE)
	var/list/cells = station_cells_reached(here, storey, 1)
	for (var/turf/T in cells)
		wizard_flash(T, storey, "burst", 7)
		for (var/mob/living/M in station_living_on(T, storey))
			var/near = cells[T] > 0
			M.adjustBurnLoss(near ? FIREBALL_NEAR : FIREBALL_HIT)
			M.fire_stacks += 1
			M.IgniteMob()
			if (!near)
				M.Weaken(2)
			to_chat(M, SPAN_DANGER("Fire bursts over you!"))
			log_attack("[key_name(M)] was burnt by a wizard's fireball thrown by [caster_name].")
			.++
	qdel(src)

// ---------------------------------------------------------------- seeking stars

#define STAR_STEPS 24 // cells a star flies before it fades
#define STAR_PACE 2 // deciseconds a cell
#define STAR_BURN 8

/obj/effect/wizard_magic/star
	name = "bright star"
	icon_state = "star"
	var/tmp/datum/weakref/prey = null
	var/tmp/steps = STAR_STEPS
	var/tmp/caster_name = ""

/// Goes after M until it touches them, is shut out, or fades.
/obj/effect/wizard_magic/star/proc/seek(mob/living/M, by = "")
	prey = WEAKREF(M)
	caster_name = by
	set_light(2, 1, "#a9c8ff")
	seek_step()

/obj/effect/wizard_magic/star/proc/seek_step()
	if (QDELETED(src))
		return
	var/mob/living/M = prey?.resolve()
	var/turf/goal = get_turf(M)
	if (!M || M.stat == DEAD || !goal || goal.z != z || storey_of(M) != storey || steps-- <= 0)
		wizard_flash(loc, storey, "sparkle")
		qdel(src)
		return
	if (goal == loc)
		strike(M)
		return
	var/way = get_dir(loc, goal)
	var/turf/N = null
	for (var/d in list(way, way & (NORTH|SOUTH), way & (EAST|WEST)))
		if (d && !compartment_tile_closed(get_step(loc, d), storey))
			N = get_step(loc, d)
			break
	if (!N) // a door shut in its face
		wizard_flash(loc, storey, "sparkle")
		qdel(src)
		return
	loc = N
	if (N == goal)
		strike(M)
		return
	addtimer(CALLBACK(src, PROC_REF(seek_step)), STAR_PACE)

/// Bursts on M: a small burn, and they go down.
/obj/effect/wizard_magic/star/proc/strike(mob/living/M)
	M.adjustBurnLoss(STAR_BURN)
	M.Weaken(3)
	M.visible_message(SPAN_DANGER("A bright star bursts on [M]!"), SPAN_DANGER("A bright star bursts on you and knocks you down!"))
	playsound(M.loc, 'sound/effects/sparks1.ogg', 50, TRUE)
	log_attack("[key_name(M)] was knocked down by a wizard's star sent by [caster_name].")
	wizard_flash(loc, storey, "sparkle")
	qdel(src)

// ---------------------------------------------------------------- wall of force

/obj/structure/wizard_force
	name = "wall of force"
	desc = "The air here is as hard as steel."
	icon = 'icons/effects/wizard_magic.dmi'
	icon_state = "force"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	should_save = FALSE
	layer = 5

/obj/structure/wizard_force/ex_act(severity)
	return

/obj/structure/wizard_force/attackby(obj/item/W, mob/user)
	if (W.force)
		playsound(loc, 'sound/weapons/thudswoosh.ogg', 40, TRUE)
	to_chat(user, SPAN_WARNING("Nothing you do marks \the [src]."))

/obj/structure/wizard_force/attack_hand(mob/user)
	to_chat(user, SPAN_WARNING("It is cold, smooth and will not give."))

// ---------------------------------------------------------------- without a body

#define JAUNT_PACE 1.5 // deciseconds a cell

// Holds a wizard who has left their body behind for a moment. It goes through
// inner walls, doors and people on its own storey, and stops at open space,
// so it never leaves the hull. Hooks: client/Move (mob_movement.dm) hands it
// the movement keys, storey_of_own (loft_storeys.dm) and storey_remote_eye
// (storey_remote_sight.dm) read its storey for the wizard inside.
/obj/structure/wizard_jaunt
	name = "ripple in the air"
	desc = "Something passes here."
	icon = 'icons/effects/wizard_magic.dmi'
	icon_state = "ripple"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	mouse_opacity = 0
	not_movable = TRUE
	not_disassemblable = TRUE
	should_save = FALSE
	layer = 5
	var/tmp/next_step = 0
	var/tmp/had_godmode = FALSE

/obj/structure/wizard_jaunt/ex_act(severity)
	return

/// Takes H out of the world for time deciseconds, on their own tile and storey.
/obj/structure/wizard_jaunt/proc/take(mob/living/human/H, time)
	var/storey = storey_of(H)
	storey_fitting = storey
	if (storey)
		storey_fitting_show()
		layer = LOFT_WALKER_LAYER + 0.1
	had_godmode = H.status_flags & GODMODE
	H.status_flags |= GODMODE
	H.forceMove(src)
	H.reset_view(src)
	addtimer(CALLBACK(src, PROC_REF(give_back)), time)

/obj/structure/wizard_jaunt/relaymove(mob/user, direction)
	if (world.time < next_step || user.loc != src)
		return FALSE
	var/turf/N = get_step(src, direction)
	if (!station_cell_built(N, storey_fitting))
		return FALSE
	next_step = world.time + JAUNT_PACE
	glide_size = 16
	forceMove(N)
	return TRUE

// However they leave - set down, sent off by the den or pulled out - they can be hurt again and see with their own eyes.
/obj/structure/wizard_jaunt/Exited(atom/movable/gone, atom/newloc)
	. = ..()
	var/mob/living/human/H = gone
	if (!istype(H))
		return
	if (!had_godmode)
		H.status_flags &= ~GODMODE
	H.reset_view(null)

/// Puts whoever is inside back in the world on the nearest cell with good air, and goes.
/obj/structure/wizard_jaunt/proc/give_back()
	if (QDELETED(src))
		return
	var/storey = storey_fitting
	for (var/mob/living/human/H in src)
		var/turf/T = landing(H)
		station_put(H, T, storey)
		wizard_flash(T, storey, "puff")
		playsound(T, 'sound/effects/bamf.ogg', 50, TRUE)
	qdel(src)

/// The nearest cell of this storey where H can stand: with good air when there is one.
/obj/structure/wizard_jaunt/proc/landing(mob/living/human/H)
	var/turf/here = get_turf(src)
	var/turf/spare = null
	for (var/ring in 0 to 8)
		for (var/turf/T in ring ? trange(ring, here) - trange(ring - 1, here) : list(here))
			if (station_cell_safe(T, storey_fitting, H))
				return T
			if (!spare && station_cell_free(T, storey_fitting, H))
				spare = T
	return spare || here

/obj/structure/wizard_jaunt/Destroy()
	for (var/mob/living/human/H in src)
		H.forceMove(get_turf(src))
		H.loft_wake_on(storey_fitting)
	return ..()

#undef FIREBALL_RANGE
#undef FIREBALL_HIT
#undef FIREBALL_NEAR
#undef STAR_STEPS
#undef STAR_PACE
#undef STAR_BURN
#undef JAUNT_PACE

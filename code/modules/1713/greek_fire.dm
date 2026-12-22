// Greek fire (Val, 2026-11-30): the Byzantine sea fire of the Medieval age.
//
// - Greek fire is a reagent mixed from pine resin, sulphur and charcoal (or
//   crude petroleum, where there is any). It burns on water, and water
//   thrown on it will not put it out.
// - Fire pot (Fortifications): a clay pot holding 15 units. Light its wick
//   with a flame and throw it: it bursts into a 3x3 sheet of fire where it
//   lands. Held too long, it bursts in the hand.
// - Siphon (Fortifications): a bronze tube on a pump trestle, built on a
//   wall or a ship's deck. It holds 100 units and pumps a jet of fire five
//   tiles the way it faces, 10 units a shot.

#define GREEK_FIRE_POT_UNITS 15
#define GREEK_FIRE_POT_FUSE 80
#define SIPHON_UNITS 100
#define SIPHON_SHOT_UNITS 10
#define SIPHON_RANGE 5
#define SIPHON_COOLDOWN 30

/datum/reagent/greek_fire
	name = "Greek Fire"
	id = "greek_fire"
	description = "A sticky, reeking mixture of resin, sulphur and oil that burns even on water."
	reagent_state = LIQUID
	color = "#5A3A1A"

/datum/chemical_reaction/greek_fire
	name = "Greek fire (resin, sulphur, charcoal)"
	id = "greek_fire"
	result = "greek_fire"
	required_reagents = list("resin" = 2, "sulfur" = 1, "carbon" = 1)
	result_amount = 3

/datum/chemical_reaction/greek_fire/petroleum
	name = "Greek fire (petroleum, resin, sulphur)"
	id = "greek_fire_petroleum"
	required_reagents = list("petroleum" = 2, "resin" = 1, "sulfur" = 1)
	result_amount = 4

// Burning Greek fire: longer lived, and water only spreads it.
/obj/effect/fire/greek
	name = "Greek fire"
	timer = 300

/obj/effect/fire/greek/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/reagent_containers))
		to_chat(user, SPAN_WARNING("The water hisses off \the [src]. Greek fire burns on."))
		return TRUE
	return ..()

// Sets T burning with Greek fire, on land or water.
/// Sets turf T alight with a fire effect, burning mobs standing there for damage. Returns the fire, or null if T cannot burn.
/proc/greek_fire_ignite(turf/T, damage = 25)
	if (!T || T.density || istype(T, /turf/floor/space))
		return null
	for (var/obj/effect/fire/greek/G in T) // any storey: ignite() puts the flames on the thrower's storey
		return G
	// On the storey of whoever threw or pumped it (fire_storeys.dm).
	var/obj/effect/fire/greek/flames = new(T)
	if (QDELETED(flames))
		return null
	for (var/mob/living/L in T) // any storey: fire_reaches() checks the storey
		if (!fire_reaches(L, flames))
			continue
		L.adjustBurnLoss(damage)
		L.fire_stacks += rand(2, 4)
		L.IgniteMob()
	return flames

// ---- fire pot -------------------------------------------------------------

/obj/item/weapon/greek_fire_pot
	name = "fire pot"
	desc = "A round clay pot with a cloth wick, made to hold Greek fire. Fill it, light the wick with a flame and throw it."
	icon = 'icons/obj/greek_fire.dmi'
	icon_state = "fire_pot"
	item_state = "fire_pot"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_greek_fire.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_greek_fire.dmi',
		)
	w_class = ITEM_SIZE_SMALL
	throw_range = 6
	throw_speed = 2
	force = 3
	flammable = FALSE
	var/lit = FALSE
	var/tmp/fuse_timer = null

/obj/item/weapon/greek_fire_pot/New()
	..()
	create_reagents(GREEK_FIRE_POT_UNITS)

/obj/item/weapon/greek_fire_pot/filled/New()
	..()
	reagents.add_reagent("greek_fire", GREEK_FIRE_POT_UNITS)

/obj/item/weapon/greek_fire_pot/persistence_runtime_var(key)
	return key == "lit" || key == "fuse_timer" || ..()

// lit and the fuse timer are not saved, so drop the saved lit look.
/obj/item/weapon/greek_fire_pot/after_load()
	..()
	if (!lit && icon_state == "fire_pot_lit")
		icon_state = initial(icon_state)
		set_light(0)

/obj/item/weapon/greek_fire_pot/examine(mob/user)
	. = ..()
	var/held = round(fire_pot_fuel())
	to_chat(user, held >= GREEK_FIRE_POT_UNITS ? "It is full of liquid fire[lit ? ", and its wick is burning!" : "."]" : "It holds [held] of [GREEK_FIRE_POT_UNITS] units of liquid fire.")

/obj/item/weapon/greek_fire_pot/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		if (lit)
			return TRUE
		var/fuel = W.reagents.has_reagent("greek_fire") ? "greek_fire" : "pitch_fire"
		var/amount = min(W.reagents.get_reagent_amount(fuel), reagents.get_free_space())
		if (amount <= 0)
			to_chat(user, SPAN_WARNING(reagents.get_free_space() <= 0 ? "\The [src] is full." : "Only Greek fire or pitch fire goes in \the [src]."))
			return TRUE
		W.reagents.remove_reagent(fuel, amount)
		reagents.add_reagent(fuel, amount)
		to_chat(user, SPAN_NOTICE("You fill \the [src] with [round(amount)] units of liquid fire."))
		return TRUE
	if (is_hot(W) && !lit)
		if (fire_pot_fuel() < GREEK_FIRE_POT_UNITS)
			to_chat(user, SPAN_WARNING("Fill \the [src] with liquid fire first."))
			return TRUE
		light(user)
		return TRUE
	return ..()

/// Returns the units of Greek fire and pitch fire in the pot.
/obj/item/weapon/greek_fire_pot/proc/fire_pot_fuel()
	return reagents.get_reagent_amount("greek_fire") + reagents.get_reagent_amount("pitch_fire")

/// Lights the pot's wick and starts its fuse for user.
/obj/item/weapon/greek_fire_pot/proc/light(mob/user)
	lit = TRUE
	icon_state = "fire_pot_lit"
	set_light(2, 1, "#FF9900")
	if (user)
		user.visible_message(SPAN_DANGER("[user] lights the wick of \the [src]!"), SPAN_DANGER("You light the wick of \the [src]. Throw it!"))
		log_game("[key_name(user)] lit a Greek fire pot at [x],[y],[z].")
	fuse_timer = addtimer(CALLBACK(src, PROC_REF(burst)), GREEK_FIRE_POT_FUSE, TIMER_STOPPABLE)

/obj/item/weapon/greek_fire_pot/throw_impact(atom/hit_atom)
	. = ..()
	if (lit)
		burst()

// Shatters, spreading a 3x3 sheet of Greek fire where it is.
/// Bursts the pot, spreading fire on nearby turfs. Returns the number of turfs set alight.
/obj/item/weapon/greek_fire_pot/proc/burst()
	if (QDELETED(src))
		return 0
	if (fuse_timer)
		deltimer(fuse_timer)
		fuse_timer = null
	var/turf/T = get_turf(src)
	var/burned = 0
	if (T && fire_pot_fuel() > 0)
		visible_message(SPAN_DANGER("\The [src] bursts into a sheet of fire!"))
		playsound(T, 'sound/effects/glassbr1.ogg', 60, TRUE)
		for (var/turf/F in range(1, T))
			if (greek_fire_ignite(F))
				burned++
	if (ismob(loc))
		var/mob/M = loc
		M.drop_from_inventory(src)
	qdel(src)
	return burned

// ---- siphon ---------------------------------------------------------------

/obj/structure/greek_fire_siphon
	name = "Greek fire siphon"
	desc = "A bronze tube on a pump trestle with a cask of Greek fire behind it. Pour Greek fire into the cask, face it at the enemy and work the pump to spray a jet of fire five tiles. Alt-click turns it."
	icon = 'icons/obj/greek_fire.dmi'
	icon_state = "siphon"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	var/tmp/next_shot = 0

/obj/structure/greek_fire_siphon/New()
	..()
	create_reagents(SIPHON_UNITS)

/obj/structure/greek_fire_siphon/persistence_runtime_var(key)
	return key == "next_shot" || ..()

/obj/structure/greek_fire_siphon/examine(mob/user)
	. = ..()
	to_chat(user, "Its cask holds [round(reagents.get_reagent_amount("greek_fire"))] of [SIPHON_UNITS] units of Greek fire.")

/obj/structure/greek_fire_siphon/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		var/amount = min(W.reagents.get_reagent_amount("greek_fire"), reagents.get_free_space())
		if (amount <= 0)
			to_chat(user, SPAN_WARNING(reagents.get_free_space() <= 0 ? "\The [src]'s cask is full." : "Only Greek fire goes in \the [src]'s cask."))
			return TRUE
		W.reagents.remove_reagent("greek_fire", amount)
		reagents.add_reagent("greek_fire", amount)
		to_chat(user, SPAN_NOTICE("You pour [round(amount)] units of Greek fire into \the [src]'s cask."))
		return TRUE
	return ..()

/obj/structure/greek_fire_siphon/AltClick(mob/user)
	if (!ishuman(user) || !Adjacent(user) || user.incapacitated())
		return ..()
	set_dir(turn(dir, -90))
	user.visible_message(SPAN_NOTICE("[user] swings \the [src] round."), SPAN_NOTICE("You swing \the [src] to face [dir2text(dir)]."))

/obj/structure/greek_fire_siphon/attack_hand(mob/user)
	if (!ishuman(user) || !Adjacent(user) || user.incapacitated())
		return
	pump(user)

// Pumps one jet down its facing; returns the tiles set burning.
/// Pumps a jet of fire from the siphon for user when it has fuel and has cooled down. Returns the number of turfs burned.
/obj/structure/greek_fire_siphon/proc/pump(mob/user)
	if (world.time < next_shot)
		to_chat(user, SPAN_WARNING("The pump is still drawing up the next charge."))
		return 0
	if (reagents.get_reagent_amount("greek_fire") < SIPHON_SHOT_UNITS)
		to_chat(user, SPAN_WARNING("\The [src]'s cask needs [SIPHON_SHOT_UNITS] units of Greek fire for a jet."))
		return 0
	reagents.remove_reagent("greek_fire", SIPHON_SHOT_UNITS)
	next_shot = world.time + SIPHON_COOLDOWN
	. = siphon_jet()
	if (user)
		user.visible_message(SPAN_DANGER("[user] works the pump of \the [src] and a jet of fire roars out!"), SPAN_DANGER("You work the pump and a jet of fire roars out!"))
		log_game("[key_name(user)] fired a Greek fire siphon [dir2text(dir)] from [x],[y],[z].")
	flick("siphon_firing", src)
	playsound(loc, 'sound/weapons/flamethrower.ogg', 80, TRUE)

// The tiles ahead of the nozzle the jet reaches, stopping at the first wall.
/// Sends a jet of fire along the siphon's facing direction. Returns the number of turfs burned.
/obj/structure/greek_fire_siphon/proc/siphon_jet()
	var/burned = 0
	var/turf/T = get_turf(src)
	for (var/i = 1 to SIPHON_RANGE)
		T = get_step(T, dir)
		if (!T || T.density)
			break
		var/blocked = FALSE
		for (var/obj/O in storey_contents(T, src))
			if (O.density && (istype(O, /obj/covers) || istype(O, /obj/structure/window)))
				blocked = TRUE
		if (blocked)
			break
		if (greek_fire_ignite(T, 30))
			burned++
	return burned

#undef GREEK_FIRE_POT_UNITS
#undef GREEK_FIRE_POT_FUSE
#undef SIPHON_UNITS
#undef SIPHON_SHOT_UNITS
#undef SIPHON_RANGE
#undef SIPHON_COOLDOWN
